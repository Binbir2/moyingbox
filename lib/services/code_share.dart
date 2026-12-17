import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 语言归一化：返回展示语言
String normalizeLanguage(String? raw) {
  final s = (raw ?? '').toLowerCase().trim();
  if (s.contains('python') || s == 'py') return 'Python';
  if (s.contains('java')) return 'Java';
  return 'C++';
}

/// 语言对应扩展名
String extForLang(String lang) {
  final l = normalizeLanguage(lang);
  return l == 'Python' ? 'py' : (l == 'Java' ? 'java' : 'cpp');
}

/// 通过 SAF 系统文件选择器导出代码文件（用户选择保存位置，无需存储权限）。
/// 返回保存路径；用户取消则返回 null。
Future<String?> exportCodeFile(String code, {required String lang, String? baseName}) async {
  final ext = extForLang(lang);
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final fileName = '${baseName ?? 'endforge_code'}_$stamp.$ext';
  final outPath = await FilePicker.platform.saveFile(
    dialogTitle: '导出代码文件',
    fileName: fileName,
    bytes: Uint8List.fromList(code.codeUnits),
  );
  if (outPath == null) return null;
  final file = File(outPath);
  await file.writeAsString(code);
  return file.path;
}

/// 把代码写入临时文件并唤起系统「使用其他应用打开」选择器。
/// [lang] 决定扩展名；[filename] 仅用于分享标题。
Future<void> openCodeWithOtherApp(
  String code, {
  required String lang,
  required String filename,
}) async {
  final dir = await getTemporaryDirectory();
  final ext = extForLang(lang);
  final file = '${dir.path}/endforge_${DateTime.now().millisecondsSinceEpoch}.$ext';
  final f = File(file);
  await f.writeAsString(code);
  if (Platform.isWindows) {
    // Windows 桌面端不依赖 share_plus：直接在资源管理器中定位到导出的代码文件
    await Process.run('explorer', ['/select,$file']);
    return;
  }
  await Share.shareXFiles(
    [XFile(file, mimeType: 'text/plain')],
    subject: filename,
  );
}
