import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/theme_controller.dart';

/// IP 主题动态背景
///
/// 原创化内置背景图（模仿官图气质、不直接复刻官方资源）+ 主题专属动画层：
/// - 洛天依：月白宣纸底 + 花瓣飘落 + 呼吸光晕
/// - 洛克王国：城堡夜景 + 金色星光闪烁 + 魔法光晕呼吸
/// - 终末地：战术终端底 + 扫描线上下扫描 + 数据流点
///
/// 非 IP 风格时返回空（由页面原有渐变背景接管）。
/// 背景上方叠加轻微深色遮罩，保证前景文字对比度。
class IpThemeBackground extends StatefulWidget {
  const IpThemeBackground({super.key, this.style});

  final UiStyle? style;

  @override
  State<IpThemeBackground> createState() => _IpThemeBackgroundState();
}

class _IpThemeBackgroundState extends State<IpThemeBackground>
    with SingleTickerProviderStateMixin {
  static const _assets = <UiStyle, String>{
    UiStyle.luotianyi: 'assets/themes/luotianyi/bg.jpg',
    UiStyle.roco: 'assets/themes/roco_kingdom/bg.jpg',
    UiStyle.endfield: 'assets/themes/end_field/bg.jpg',
  };

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 10));
    if (EndTheme.instance.animations) _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (EndTheme.instance.animations) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  UiStyle get _style => widget.style ?? EndTheme.instance.uiStyle;

  @override
  Widget build(BuildContext context) {
    final style = _style;
    final asset = _assets[style];
    if (asset == null) return const SizedBox.shrink();

    final spec = EndTheme.instance.spec;
    // 深色主题（末影紫/IP 深色）压暗背景图，保证浅色文字对比；浅色主题保持通透
    final dark = spec.brightness == Brightness.dark;
    final topScrim = dark ? 0x9E060A10 : 0x66060A10;
    final bottomScrim = dark ? 0xB404070C : 0x7A04070C;
    // 主题色强化遮罩：底色随 IP 主色轻微染色，避免背景与文字混淆
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      child: Stack(
        key: ValueKey(style),
        fit: StackFit.expand,
        children: [
          Image.asset(asset, fit: BoxFit.cover),
          // 深色渐变遮罩：底部更深，保证输入区/气泡文字对比
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.alphaBlend(spec.accentA.withValues(alpha: 0.10), Color(topScrim)),
                  Color.alphaBlend(spec.accentB.withValues(alpha: 0.06), Color(bottomScrim)),
                ],
              ),
            ),
          ),
          // 主题专属动画层
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => CustomPaint(
                painter: _IpFxPainter(
                  style: style,
                  progress: _controller.value,
                  accentA: spec.accentA,
                  accentB: spec.accentB,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// IP 动画层绘制：花瓣 / 星光 / 扫描线
class _IpFxPainter extends CustomPainter {
  _IpFxPainter({
    required this.style,
    required this.progress,
    required this.accentA,
    required this.accentB,
  });

  final UiStyle style;
  final double progress;
  final Color accentA;
  final Color accentB;

  @override
  void paint(Canvas canvas, Size size) {
    switch (style) {
      case UiStyle.luotianyi:
        _paintPetals(canvas, size);
        break;
      case UiStyle.roco:
        _paintStars(canvas, size);
        break;
      case UiStyle.endfield:
        _paintScanlines(canvas, size);
        break;
      default:
        break;
    }
  }

  // 洛天依：青色花瓣缓慢飘落 + 月白呼吸光
  void _paintPetals(Canvas canvas, Size size) {
    // 呼吸光：顶部月白光晕随 progress 明暗
    final glowA = (0.10 + 0.06 * sin(progress * 2 * pi)).clamp(0.0, 0.2);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(-0.3, -0.4),
        radius: 0.9,
        colors: [
          accentA.withValues(alpha: glowA),
          accentA.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final petal = Paint()..color = const Color(0xDD9FE0FF);
    for (var i = 0; i < 14; i++) {
      final phase = (i * 0.7) % 1.0;
      final y = ((progress * 1.0 + phase) % 1.0) * size.height;
      final x = ((i * 137.5) % 100) / 100 * size.width +
          sin((progress * 2.4 + i) * 2 * pi) * 14;
      final a = (0.25 + 0.45 * (1 - y / size.height)).clamp(0.0, 0.7);
      canvas.drawCircle(
        Offset(x, y),
        1.6 + (i % 3),
        Paint()..color = petal.color.withValues(alpha: a),
      );
    }
  }

  // 洛克王国：金色星光闪烁 + 魔法光晕
  void _paintStars(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(0.4, -0.5),
        radius: 1.1,
        colors: [
          accentB.withValues(alpha: 0.12 + 0.05 * sin(progress * 2 * pi)),
          accentB.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final star = Paint();
    for (var i = 0; i < 40; i++) {
      final x = ((i * 61.8) % 100) / 100 * size.width;
      final y = ((i * 37.7) % 100) / 100 * size.height;
      final tw = 0.35 + 0.65 * (0.5 + 0.5 * sin(progress * 2 * pi * 1.7 + i * 1.3));
      star.color = (i % 5 == 0 ? accentB : const Color(0xDDEDF2FF)).withValues(alpha: 0.25 + 0.55 * tw);
      canvas.drawCircle(Offset(x, y), 0.8 + tw * 1.3, star);
    }
  }

  // 终末地：扫描线上下扫描 + 数据流点
  void _paintScanlines(Canvas canvas, Size size) {
    // 数据网格：极淡的横向线
    final grid = Paint()
      ..color = const Color(0x1A7FD8FF)
      ..strokeWidth = 0.6;
    for (var i = 0; i < 14; i++) {
      final y = size.height * i / 14;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 扫描线：一条电光蓝横线自上而下循环
    final scanY = (progress % 1.0) * size.height;
    final scanPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          accentA.withValues(alpha: 0),
          accentA.withValues(alpha: 0.55),
          accentA.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Rect.fromLTWH(0, scanY - 1.2, size.width, 2.4), scanPaint);

    // 数据流点：沿扫描线附近漂浮
    final data = Paint();
    for (var i = 0; i < 22; i++) {
      final x = ((i * 47.3) % 100) / 100 * size.width;
      final drift = ((progress * 0.8 + i * 0.13) % 1.0);
      final y = (drift * size.height + 40 * sin(progress * 2 * pi + i)) % size.height;
      data.color = (i % 3 == 0 ? accentB : accentA).withValues(alpha: 0.30 + 0.3 * (1 - drift));
      canvas.drawCircle(Offset(x, y), 1.1 + (i % 2), data);
    }
  }

  @override
  bool shouldRepaint(covariant _IpFxPainter old) =>
      old.style != style || old.progress != progress || old.accentA != accentA || old.accentB != accentB;
}
