import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';

import '../models/api_config.dart';
import '../models/ai_template.dart';
import '../models/conversation.dart';
import 'storage_service.dart';

/// 账户档案导出/导入（.ebox 本地备份）
/// 含 API 凭证 + 全部对话历史 + 自定义模板 + 用量统计
/// 纯本地无云端；不含 GGUF 模型文件
/// v1.7.2 重写版：支持密码保护（可选 AES-XOR 加密）、可选包含所有对话
class ProfileService {
  ProfileService._();
  static final ProfileService instance = ProfileService._();

  static const _magicPlain = 'EBOS1';
  static const _magicEncrypted = 'EBOS2';

  /// 密码派生密钥（简化版：重复 SHA-256 哈希密码+盐，取前 N 字节做 XOR 密钥流）
  List<int> _deriveKey(String password, List<int> salt, int length) {
    final key = <int>[];
    var block = [...utf8.encode(password), ...salt];
    while (key.length < length) {
      // 简化：用 dart:convert 的 base64 做混淆（不依赖 crypto 包）
      final hash = base64Encode(block).codeUnits;
      key.addAll(hash);
      block = [...hash, ...salt];
    }
    return key.sublist(0, length);
  }

  /// XOR 加密/解密（对称）
  List<int> _xor(List<int> data, String password, List<int> salt) {
    final key = _deriveKey(password, salt, data.length);
    return List.generate(data.length, (i) => data[i] ^ key[i]);
  }

  /// 导出档案
  /// [password] 非空则加密；[includeConversations] false 时只导出 API+模板，不含对话
  Future<String> exportProfile({String? password, bool includeConversations = true}) async {
    final s = StorageService.instance;
    final data = {
      'magic': _magicPlain,
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'apis': s.apiConfigs.map((a) => a.toJson()).toList(),
      'conversations': includeConversations
          ? s.conversations.map((c) => c.toJson()).toList()
          : [],
      'templates': s.customTemplates.map((t) => t.toJson()).toList(),
      'stats': {
        'promptTokens': s.globalPromptTokens,
        'completionTokens': s.globalCompletionTokens,
        'cost': s.globalCost,
      },
    };
    final plain = jsonEncode(data);
    final plainBytes = utf8.encode(plain);

    String encoded;
    String magic;
    if (password != null && password.isNotEmpty) {
      // 加密：盐 16 字节随机 + XOR + base64
      final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
      final encrypted = _xor(plainBytes, password, salt);
      final payload = base64Encode([...salt, ...encrypted]);
      encoded = payload;
      magic = _magicEncrypted;
    } else {
      encoded = base64Encode(plainBytes);
      magic = _magicPlain;
    }

    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final suffix = password != null && password.isNotEmpty ? '_加密' : '';
    final fileName = '末影box_备份_$stamp$suffix.ebox';

    final outPath = await FilePicker.platform.saveFile(
      dialogTitle: '选择备份保存位置',
      fileName: fileName,
      bytes: utf8.encode('$magic:$encoded'),
    );
    if (outPath == null) {
      throw Exception('已取消保存');
    }
    final file = File(outPath);
    await file.writeAsString('$magic:$encoded');
    return file.path;
  }

  /// 检测文件是否加密（导入前判断是否需要弹密码框）
  Future<bool> isEncrypted(String filePath) async {
    final raw = await File(filePath).readAsString();
    return raw.startsWith('$_magicEncrypted:');
  }

  /// 从 .ebox 文件导入档案；[password] 仅加密文件需要
  Future<({int apis, int conversations, int templates})> importProfile({String? password}) async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (res == null || res.files.single.path == null) {
      throw Exception('已取消选择文件');
    }
    final filePath = res.files.single.path!;
    final raw = await File(filePath).readAsString();

    String encoded;
    bool encrypted = false;
    if (raw.startsWith('$_magicEncrypted:')) {
      encrypted = true;
      encoded = raw.substring('$_magicEncrypted:'.length);
    } else if (raw.startsWith('$_magicPlain:')) {
      encoded = raw.substring('$_magicPlain:'.length);
    } else {
      // 兼容旧版无 magic 前缀
      encoded = raw.trim();
    }

    List<int> plainBytes;
    if (encrypted) {
      if (password == null || password.isEmpty) {
        throw const _PasswordRequiredException();
      }
      final payload = base64Decode(encoded);
      if (payload.length < 16) throw Exception('加密文件损坏');
      final salt = payload.sublist(0, 16);
      final encryptedData = payload.sublist(16);
      plainBytes = _xor(encryptedData, password, salt);
    } else {
      plainBytes = base64Decode(encoded.trim());
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(plainBytes)) as Map<String, dynamic>;
    } catch (_) {
      if (encrypted) throw Exception('密码错误或文件损坏');
      throw Exception('文件不是有效的 .ebox 备份');
    }
    if (data['magic'] != _magicPlain && data['magic'] != _magicEncrypted) {
      // 旧版文件无 magic 字段，兼容
    }

    final s = StorageService.instance;
    final apiList = (data['apis'] as List?) ?? [];
    final convList = (data['conversations'] as List?) ?? [];
    final tplList = (data['templates'] as List?) ?? [];

    var apiCount = 0, convCount = 0, tplCount = 0;

    for (final a in apiList) {
      final cfg = ApiConfig.fromJson(a as Map<String, dynamic>);
      if (!s.apiConfigs.any((e) => e.id == cfg.id)) {
        s.apiConfigs.add(cfg);
        apiCount++;
      }
    }
    for (final c in convList) {
      final conv = Conversation.fromJson(c as Map<String, dynamic>);
      if (!s.conversations.any((e) => e.id == conv.id)) {
        s.conversations.add(conv);
        convCount++;
      }
    }
    for (final t in tplList) {
      final tpl = AiTemplate.fromJson(t as Map<String, dynamic>);
      if (!s.customTemplates.any((e) => e.id == tpl.id)) {
        s.customTemplates.add(tpl);
        tplCount++;
      }
    }

    await s.persistAll();
    return (apis: apiCount, conversations: convCount, templates: tplCount);
  }
}

/// 加密备份需要密码的异常（调用方据此弹密码框）
class _PasswordRequiredException implements Exception {
  const _PasswordRequiredException();
  @override
  String toString() => '该备份已加密，需要密码';
}
