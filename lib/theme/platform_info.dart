import 'package:flutter/foundation.dart';

/// 桌面端平台判断（Windows / macOS / Linux）
///
/// 仅用于界面形态与交互方式判断（侧栏、快捷键、右键菜单等），
/// 不影响 Android 手机端的既有行为。测试中可用 `debugDefaultTargetPlatformOverride` 模拟。
bool get isDesktopPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

/// 是否 Windows 平台（用于窗口/系统监控等平台专属能力）
bool get isWindowsPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;