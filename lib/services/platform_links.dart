import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

/// 打开外部链接：Windows 桌面端直接调用系统协议处理器，避免依赖原生插件；
/// 移动端沿用 url_launcher。
Future<void> openExternalUrl(String url) async {
  if (Platform.isWindows) {
    await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    return;
  }
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}
