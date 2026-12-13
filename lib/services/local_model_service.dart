import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_engine.dart';
import 'gguf_parser.dart';

/// 模型来源：应用下载 / 用户导入
enum LocalModelSource { builtin, imported }

/// 本地模型信息（方案B：按需下载 / 用户导入 .gguf）
class LocalModelInfo {
  const LocalModelInfo({
    required this.id,
    required this.name,
    required this.file,
    required this.sizeMB,
    required this.minRamGB,
    required this.recommendedRamGB,
    required this.quant,
    required this.source,
    this.url = '',
    this.paramsLabel = '',
  });

  final String id;
  final String name;
  final String file;
  final int sizeMB;
  final String url;
  final int minRamGB;
  final int recommendedRamGB;
  final String quant;
  final LocalModelSource source;

  /// 参数量展示（导入模型由 GGUF 自动识别，如 3.1B）
  final String paramsLabel;

  String get sourceLabel => source == LocalModelSource.builtin ? '应用下载' : '用户导入';
}

/// 内置本地模型目录（当前预置 Qwen2.5-Coder-3B）
/// 下载源默认魔搭（ModelScope，国内可达），设置页可修改下载地址
const List<LocalModelInfo> localModels = [
  LocalModelInfo(
    id: 'qwen2.5-coder-3b',
    name: 'Qwen2.5-Coder-3B',
    file: 'qwen2.5-coder-3b-instruct-q4_k_m.gguf',
    sizeMB: 2220,
    url: 'https://modelscope.cn/models/Qwen/Qwen2.5-Coder-3B-Instruct-GGUF/'
        'resolve/master/qwen2.5-coder-3b-instruct-q4_k_m.gguf',
    minRamGB: 8,
    recommendedRamGB: 12,
    quant: 'Q4_K_M',
    source: LocalModelSource.builtin,
  ),
];

/// 本地模型状态
enum LocalModelStatus { notDownloaded, downloading, downloaded, loading, loaded, error }

/// 本地模型服务：下载（断点续传）+ 导入 + 加载/卸载 + 删除 + 内存预检 + 上下文窗口
class LocalModelService {
  LocalModelService._();
  static final LocalModelService instance = LocalModelService._();

  static const _kContext = 'endforge.localContextSize';
  static const _kImported = 'endforge.importedModels';
  static const _kEnabled = 'endforge.localEnabled';

  /// 下载进度：key=模型 id，value=0.0~1.0
  final Map<String, double> downloadProgress = {};
  final ValueNotifier<int> contextSize = ValueNotifier<int>(1024);
  final ValueNotifier<Map<String, LocalModelStatus>> status =
      ValueNotifier<Map<String, LocalModelStatus>>({});

  /// 本地模型功能总开关（低配机可整体关闭）
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  /// 正在进行的下载句柄（用于取消/暂停）
  final Map<String, http.Client> _activeClients = {};

  /// 用户导入的模型（持久化）
  List<LocalModelInfo> imported = [];

  /// 全部模型（内置 + 导入）
  List<LocalModelInfo> get allModels => [...localModels, ...imported];

  LocalModelInfo? byId(String id) {
    for (final m in allModels) {
      if (m.id == id) return m;
    }
    return allModels.isEmpty ? null : allModels.first;
  }

  /// 推理引擎句柄（由 local_engine.dart 注入，加载成功后非空）
  dynamic engine;

  /// 模型目录：内置下载与用户导入物理隔离，互不干扰
  Future<Directory> _modelsDir(LocalModelSource source) async {
    final base = await getApplicationSupportDirectory();
    final sub = source == LocalModelSource.builtin ? 'models' : 'models/imported';
    final dir = Directory('${base.path}${Platform.pathSeparator}$sub');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<String> _modelPath(LocalModelInfo info) async {
    final dir = await _modelsDir(info.source);
    return '${dir.path}${Platform.pathSeparator}${info.file}';
  }

  /// 已下载（文件完整）？
  Future<bool> isDownloaded(LocalModelInfo info) async {
    final f = File(await _modelPath(info));
    if (!f.existsSync()) return false;
    if (info.source == LocalModelSource.imported) return true;
    final size = f.lengthSync();
    return size > info.sizeMB * 1024 * 1024 * 0.90;
  }

  Future<void> refreshStatus() async {
    final map = <String, LocalModelStatus>{};
    for (final m in allModels) {
      map[m.id] = await isDownloaded(m) ? LocalModelStatus.downloaded : LocalModelStatus.notDownloaded;
    }
    status.value = map;
  }

  /// 内存预检：返回 (允许, 提示文案)
  (bool, String) checkMemory(int totalRamGB) {
    final model = allModels.firstOrNull;
    if (model == null) return (false, '暂无可用本地模型');
    if (totalRamGB < model.minRamGB) {
      return (false, '内存不足：需要 ${model.minRamGB}GB 以上内存（当前约 ${totalRamGB}GB）\n建议 12GB 及以上设备使用本地模型');
    }
    if (totalRamGB < model.recommendedRamGB) {
      return (true, '内存偏紧：${model.minRamGB}GB 可尝试加载，请先清空后台应用\n长对话可能出现闪退，可调低上下文窗口');
    }
    return (true, '内存充足：可以稳定运行本地模型');
  }

  /// 断点续传下载模型（实时进度写入 downloadProgress）。
  /// 支持中途取消/暂停：调用 [cancelDownload] 即可中断；
  /// 取消会删除碎片文件，暂停保留断点文件以便续传。
  Future<void> download(LocalModelInfo info) async {
    final path = await _modelPath(info);
    final file = File(path);
    var start = 0;
    if (file.existsSync()) {
      start = file.lengthSync();
      if (start > info.sizeMB * 1024 * 1024 * 0.90) {
        downloadProgress[info.id] = 1.0;
        status.value = {...status.value, info.id: LocalModelStatus.downloaded};
        return;
      }
    }
    status.value = {...status.value, info.id: LocalModelStatus.downloading};
    final url = Uri.parse(info.url);
    final headers = <String, String>{
      if (start > 0) 'Range': 'bytes=$start-',
      'User-Agent': 'endforge/1.5',
    };
    final client = http.Client();
    _activeClients[info.id] = client;
    try {
      final resp = await client.send(http.Request('GET', url)..headers.addAll(headers));
      if (resp.statusCode != 200 && resp.statusCode != 206) {
        throw Exception('下载失败（HTTP ${resp.statusCode}）：请检查网络或更换下载地址');
      }
      final total = start + (resp.contentLength ?? info.sizeMB * 1024 * 1024);
      var received = start;
      final sink = file.openWrite(mode: start == 0 ? FileMode.write : FileMode.append);
      try {
        await for (final chunk in resp.stream) {
          received += chunk.length;
          if (total > 0) {
            downloadProgress[info.id] = (received / total).clamp(0.0, 1.0);
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      downloadProgress[info.id] = 1.0;
      status.value = {...status.value, info.id: LocalModelStatus.downloaded};
    } catch (e) {
      // 被取消（cancelDownload 已移除句柄）或网络中断
      final cancelled = !_activeClients.containsKey(info.id);
      downloadProgress.remove(info.id);
      if (cancelled) {
        // 取消：清除碎片文件
        if (file.existsSync()) {
          try {
            file.deleteSync();
          } catch (_) {}
        }
        status.value = {...status.value, info.id: LocalModelStatus.notDownloaded};
      } else {
        // 网络中断：保留断点文件供续传
        status.value = {...status.value, info.id: LocalModelStatus.error};
      }
      rethrow;
    } finally {
      _activeClients.remove(info.id);
      try {
        client.close();
      } catch (_) {}
    }
  }

  /// 取消/暂停下载：[removePartial] 为 true 时删除碎片（彻底取消），
  /// 为 false 时保留断点文件（暂停，可再次下载续传）。
  void cancelDownload(String id, {required bool removePartial}) {
    final client = _activeClients.remove(id);
    if (client != null) {
      try {
        client.close();
      } catch (_) {}
    }
    downloadProgress.remove(id);
    if (removePartial) {
      final info = byId(id);
      if (info != null) {
        _modelPath(info).then((p) {
          final f = File(p);
          if (f.existsSync()) {
            try {
              f.deleteSync();
            } catch (_) {}
          }
        });
      }
    }
    status.value = {...status.value, id: LocalModelStatus.notDownloaded};
  }

  /// 导入本地 .gguf 模型文件（复制进模型目录并注册）
  /// [srcPath] 用户选择的原文件路径；[displayName] 显示名称
  /// 导入后自动解析 GGUF 头部：识别模型名称、参数量与量化类型。
  Future<LocalModelInfo> importModel({
    required String srcPath,
    required String displayName,
  }) async {
    final src = File(srcPath);
    if (!src.existsSync()) throw Exception('文件不存在：$srcPath');
    if (!srcPath.toLowerCase().endsWith('.gguf')) {
      throw Exception('仅支持 .gguf 格式的模型文件');
    }
    final dir = await _modelsDir(LocalModelSource.imported);
    final fileName = src.uri.pathSegments.last;
    final dest = File('${dir.path}${Platform.pathSeparator}$fileName');
    if (!dest.existsSync()) {
      await src.copy(dest.path);
    }
    // 解析 GGUF 元数据（失败降级：用用户命名/文件名，不中断导入）
    final meta = parseGgufSafe(
      dest.path,
      displayName.trim().isEmpty ? fileName : displayName.trim(),
    );
    final sizeMB = (dest.lengthSync() / (1024 * 1024)).round().clamp(1, 100000);
    final info = LocalModelInfo(
      id: 'imported-${DateTime.now().millisecondsSinceEpoch}',
      name: meta.name.isNotEmpty ? meta.name : fileName,
      file: fileName,
      sizeMB: sizeMB,
      minRamGB: 8,
      recommendedRamGB: 12,
      quant: meta.quant.isNotEmpty ? meta.quant : '导入',
      paramsLabel: meta.paramsLabel,
      source: LocalModelSource.imported,
    );
    imported.add(info);
    await _saveImported();
    status.value = {...status.value, info.id: LocalModelStatus.downloaded};
    return info;
  }

  /// 删除模型：先卸载释放内存，再删除磁盘文件，最后移除注册
  Future<void> deleteModel(LocalModelInfo info) async {
    if (status.value[info.id] == LocalModelStatus.loaded) {
      await unload(info);
    }
    final f = File(await _modelPath(info));
    if (f.existsSync()) f.deleteSync();
    downloadProgress.remove(info.id);
    if (info.source == LocalModelSource.imported) {
      imported.removeWhere((m) => m.id == info.id);
      await _saveImported();
    }
    status.value = {...status.value, info.id: LocalModelStatus.notDownloaded};
  }

  /// 加载模型（llamadart 引擎）——单选互斥：加载新模型前自动卸载旧实例
  Future<void> load(LocalModelInfo info) async {
    final path = await _modelPath(info);
    if (!File(path).existsSync()) {
      throw Exception('模型文件不存在，请先下载或导入');
    }
    // 单选互斥：清除所有 loaded/loading 状态（引擎层会自动 dispose 旧实例释放内存）
    final newStatus = <String, LocalModelStatus>{};
    status.value.forEach((k, v) {
      newStatus[k] = (v == LocalModelStatus.loaded || v == LocalModelStatus.loading)
          ? LocalModelStatus.downloaded
          : v;
    });
    newStatus[info.id] = LocalModelStatus.loading;
    status.value = newStatus;
    try {
      await LocalModelEngineImpl.load(path, contextSize.value);
      engine = LocalModelEngineImpl.isLoaded;
      final after = <String, LocalModelStatus>{};
      after.addAll(status.value);
      after[info.id] = LocalModelStatus.loaded;
      status.value = after;
    } catch (e) {
      final after = <String, LocalModelStatus>{};
      after.addAll(status.value);
      after[info.id] = LocalModelStatus.error;
      status.value = after;
      rethrow;
    }
  }

  Future<void> unload(LocalModelInfo info) async {
    await LocalModelEngineImpl.unload();
    engine = null;
    status.value = {...status.value, info.id: LocalModelStatus.downloaded};
  }

  /// 本地对话补全（流式回调），引擎未加载则抛错
  Future<String> complete({
    required LocalModelInfo info,
    required List<Map<String, String>> messages,
    required String systemPrompt,
    double temperature = 0.7,
    void Function(String)? onDelta,
  }) {
    return LocalModelEngineImpl.complete(
      messages: messages,
      systemPrompt: systemPrompt,
      temperature: temperature,
      onDelta: onDelta,
    );
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    contextSize.value = prefs.getInt(_kContext) ?? 1024;
    enabled.value = prefs.getBool(_kEnabled) ?? true;
    // 读取导入模型
    final json = prefs.getString(_kImported);
    if (json != null) {
      try {
        final list = jsonDecode(json) as List;
        imported = list.map((e) => _importedFromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        imported = [];
      }
    }
    await refreshStatus();
  }

  Future<void> setEnabled(bool value) async {
    enabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, value);
  }

  Future<void> setContextSize(int value) async {
    contextSize.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kContext, value);
  }

  Future<void> _saveImported() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kImported, jsonEncode(imported.map((m) => _importedToJson(m)).toList()));
  }

  Map<String, dynamic> _importedToJson(LocalModelInfo m) => {
        'id': m.id,
        'name': m.name,
        'file': m.file,
        'sizeMB': m.sizeMB,
        'minRamGB': m.minRamGB,
        'recommendedRamGB': m.recommendedRamGB,
        'quant': m.quant,
        'paramsLabel': m.paramsLabel,
      };

  LocalModelInfo _importedFromJson(Map<String, dynamic> j) => LocalModelInfo(
        id: j['id'] as String? ?? 'imported-0',
        name: j['name'] as String? ?? '导入模型',
        file: j['file'] as String? ?? 'model.gguf',
        sizeMB: (j['sizeMB'] as num?)?.toInt() ?? 0,
        minRamGB: (j['minRamGB'] as num?)?.toInt() ?? 8,
        recommendedRamGB: (j['recommendedRamGB'] as num?)?.toInt() ?? 12,
        quant: j['quant'] as String? ?? '导入',
        paramsLabel: j['paramsLabel'] as String? ?? '',
        source: LocalModelSource.imported,
      );
}
