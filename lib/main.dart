import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/conversation_list_page.dart';
import 'pages/desktop_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/workspace_page.dart';
import 'services/local_model_service.dart';
import 'services/storage_service.dart';
import 'theme/end_theme.dart';
import 'theme/glass_intensity.dart';
import 'theme/platform_info.dart';
import 'theme/theme_controller.dart';
import 'widgets/ripple_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 48 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 120;
  try { await StorageService.instance.init(); } catch (_) {}
  try { await EndTheme.instance.init(); } catch (_) {}
  try { await GlassIntensity.instance.load(); } catch (_) {}
  LocalModelService.instance.init().catchError((_) {});
  bool firstRun = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    firstRun = !(prefs.getBool('endforge.onboardingDone') ?? false);
  } catch (_) {}
  runApp(EndForgeApp(firstRun: firstRun));
}

class EndForgeApp extends StatefulWidget {
  const EndForgeApp({super.key, required this.firstRun});
  final bool firstRun;

  @override
  State<EndForgeApp> createState() => _EndForgeAppState();
}

class _EndForgeAppState extends State<EndForgeApp> {
  final _navKey = GlobalKey<NavigatorState>();
  EndThemeId? _lastThemeId;
  UiStyle? _lastUiStyle;

  @override
  void initState() {
    super.initState();
    _lastThemeId = EndTheme.instance.themeId;
    _lastUiStyle = EndTheme.instance.uiStyle;
    EndTheme.instance.addListener(_onThemeChanged);
    GlassIntensity.instance.addListener(_onGlassChanged);
  }

  void _onThemeChanged() {
    final id = EndTheme.instance.themeId;
    final style = EndTheme.instance.uiStyle;
    final changed = id != _lastThemeId || style != _lastUiStyle;
    _lastThemeId = id;
    _lastUiStyle = style;
    if (mounted && changed) setState(() {});
  }

  void _onGlassChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    EndTheme.instance.removeListener(_onThemeChanged);
    GlassIntensity.instance.removeListener(_onGlassChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([EndTheme.instance, GlassIntensity.instance]),
      builder: (context, _) {
        final spec = EndTheme.instance.spec;
        return MaterialApp(
          title: '末影box',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navKey,
          theme: buildEndTheme(spec),
          builder: (context, child) {
            ErrorWidget.builder = (details) => Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: Colors.orange),
                      const SizedBox(height: 16),
                      const Text('界面加载异常', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(
                        details.exceptionAsString(),
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                        textAlign: TextAlign.center,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            );
            return AnimatedTheme(
              data: buildEndTheme(spec),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: RippleOverlay(child: child!),
            );
          },
          home: widget.firstRun
              ? const OnboardingPage()
              : isDesktopPlatform
                  // Windows / macOS / Linux：使用桌面端专属布局与交互
                  ? const DesktopPage()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        return constraints.maxWidth >= 720
                            ? WorkspacePage()
                            : ConversationListPage();
                      },
                    ),
        );
      },
    );
  }
}
