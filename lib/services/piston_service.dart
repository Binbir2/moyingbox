import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// 免费在线代码执行服务（Piston API，https://emkc.org）
/// 无需 API key，支持 C++ / Java / Python。
/// 对用户表现为「内置编译器」：点击运行即编译并输出结果。
class PistonService {
  PistonService._();
  static final PistonService instance = PistonService._();

  static const _endpoint = 'https://emkc.org/api/v2/piston/execute';

  /// 语言 -> Piston 语言标识与默认文件名
  static const Map<String, Map<String, String>> _langs = {
    'C++': {'piston': 'c++', 'file': 'main.cpp'},
    'Java': {'piston': 'java', 'file': 'Main.java'},
    'Python': {'piston': 'python', 'file': 'main.py'},
  };

  bool supports(String lang) => _langs.containsKey(lang);
  List<String> get supportedLanguages => _langs.keys.toList();
  String fileNameFor(String lang) => _langs[lang]?['file'] ?? 'main.txt';

  /// 执行代码，返回合并后的终端输出（stdout + stderr）与退出码。
  Future<RunResult> run({
    required String language,
    required String code,
    String stdin = '',
  }) async {
    final meta = _langs[language];
    if (meta == null) return RunResult(error: '暂不支持语言：$language');

    final body = jsonEncode({
      'language': meta['piston'],
      'version': '*',
      'files': [
        {'name': meta['file'], 'content': code}
      ],
      'stdin': stdin,
      'args': <String>[],
    });

    try {
      final resp = await http.post(
        Uri.parse(_endpoint),
        headers: {'Content-Type': 'application/json'},
        body: body,
      ).timeout(const Duration(seconds: 30));

      if (resp.statusCode != 200) {
        return RunResult(error: '执行服务返回 ${resp.statusCode}：${resp.body}');
      }
      final map = jsonDecode(resp.body) as Map<String, dynamic>;
      final run = map['run'] as Map<String, dynamic>?;
      final compile = map['compile'] as Map<String, dynamic>?;

      final out = StringBuffer();
      if (compile != null) {
        final cOut = (compile['output'] ?? '').toString().trim();
        final cCode = compile['code'] as int?;
        if (cCode != null && cCode != 0) {
          out.writeln(' 编译错误（exit=$cCode）');
          if (cOut.isNotEmpty) out.writeln(cOut);
          return RunResult(exitCode: cCode, output: out.toString());
        }
      }
      final stdout = (run?['stdout'] ?? '').toString();
      final stderr = (run?['stderr'] ?? '').toString();
      final exitCode = run?['code'] as int? ?? 0;
      if (stdout.trim().isNotEmpty) out.write(stdout);
      if (stderr.trim().isNotEmpty) {
        if (out.isNotEmpty) out.writeln();
        out.write(stderr);
      }
      if (out.isEmpty && exitCode == 0) out.writeln('（程序执行完毕，无输出）');
      return RunResult(exitCode: exitCode, output: out.toString());
    } on SocketException {
      return RunResult(error: '网络不可达：请检查网络连接后重试');
    } on HttpException catch (e) {
      return RunResult(error: '执行失败：$e');
    } catch (e) {
      return RunResult(error: '执行异常：$e');
    }
  }
}

class RunResult {
  RunResult({this.output = '', this.error, this.exitCode = 0});
  final String output;
  final String? error;
  final int exitCode;
  bool get ok => error == null;
}
