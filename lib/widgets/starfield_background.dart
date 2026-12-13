import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';
import 'glass.dart';
import 'ip_background.dart';

/// 全局粒子强度（0~1）：思考强度联动背景粒子亮度
class ParticleIntensity extends ValueNotifier<double> {
  ParticleIntensity._() : super(0.0);
  static final ParticleIntensity instance = ParticleIntensity._();
}

/// 末影星空背景（v1.7.5 性能版）
///
/// 性能改造点：
/// 1. 每颗星不再使用 MaskFilter.blur（原来每帧 120+ 次高斯，是卡顿主因），
///    改为「柔光核 + 极淡光晕」两次实心圆绘制；
/// 2. 星云不再使用 MaskFilter，改为多段 RadialGradient 自然柔边；
/// 3. 背景以 20fps 时钟推进（ValueNotifier 驱动 CustomPaint 重绘，
///    不重建任何 Widget），静止时视觉与 120fps 无异；
/// 4. 玻璃开启时整块背景只做一次高斯模糊（FrostBackdrop，静态缓存），
//    面板本身不再逐帧糊。
class StarfieldBackground extends StatefulWidget {
  const StarfieldBackground({super.key, this.child});

  final Widget? child;

  @override
  State<StarfieldBackground> createState() => _StarfieldBackgroundState();
}

class _StarfieldBackgroundState extends State<StarfieldBackground> {
  final ValueNotifier<double> _progress = ValueNotifier<double>(0.0);
  Timer? _timer;
  late List<_Star> _stars;
  final List<_Meteor> _meteors = [];
  int _starCount = 90;

  @override
  void initState() {
    super.initState();
    _stars = List.generate(120, (_) => _Star.random(Random(20251213)));
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (!EndTheme.instance.animations) return;
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final t = (_progress.value + 0.00125) % 1.0; // 40s 一轮
      _progress.value = t;
      _tickMeteors(0.05, ParticleIntensity.instance.value);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 屏幕越窄星点越少，控制绘制量
    final w = MediaQuery.sizeOf(context).width;
    final want = w < 480 ? 64 : (w < 760 ? 90 : 120);
    if (want != _starCount) {
      _starCount = want;
      _stars = List.generate(want, (_) => _Star.random(Random(20251213)));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _progress.dispose();
    super.dispose();
  }

  bool get _particlesHidden {
    final t = EndTheme.instance;
    return t.isMinimal && !t.dayParticles;
  }

  bool get _lightMode => EndTheme.instance.isLightSurface;

  void _tickMeteors(double dt, double intensity) {
    final r = Random();
    final boost = 1.0 + intensity * 2.2;
    final rate = (_lightMode ? 0.10 : 0.35) * boost;
    final cap = _lightMode ? 2 : 3 + (intensity * 2).round();
    if (_meteors.length < cap && r.nextDouble() < dt * rate) {
      _meteors.add(_Meteor.random());
    }
    for (final m in _meteors) {
      m.life -= dt;
      m.x += m.vx * dt;
      m.y += m.vy * dt;
    }
    _meteors.removeWhere((m) => m.life <= 0 || m.x < -0.3 || m.y > 1.3);
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final frozen = Stack(
      fit: StackFit.expand,
      children: [
        // 主题渐变底
        AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          decoration: BoxDecoration(gradient: endBackgroundGradient(spec)),
        ),
        // IP 动态背景（非 IP 风格返回空）
        IpThemeBackground(),
        // 星点 / 流星
        RepaintBoundary(
          child: CustomPaint(
            painter: _StarPainter(
              stars: _stars,
              meteors: _meteors,
              progress: _progress,
              intensity: ParticleIntensity.instance,
              lightTheme: _lightMode,
              hidden: _particlesHidden,
              accentA: spec.accentA,
            ),
          ),
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // 一次性高斯模糊（玻璃关闭时为 0 开销）
        FrostBackdrop(child: frozen),
        if (widget.child != null) widget.child!,
      ],
    );
  }
}

class _Star {
  _Star(this.x, this.y, this.radius, this.color, this.speed, this.phase);

  factory _Star.random([Random? seed]) {
    final r = seed ?? Random();
    const colors = [
      Color(0xCCFFFFFF),
      Color(0xCCB388FF),
      Color(0xCC7FE7DC),
      Color(0xCCCE93D8),
    ];
    return _Star(
      r.nextDouble(),
      r.nextDouble(),
      0.6 + r.nextDouble() * 1.5,
      colors[r.nextInt(colors.length)],
      0.15 + r.nextDouble() * 0.5,
      r.nextDouble() * 2 * pi,
    );
  }

  final double x;
  final double y;
  final double radius;
  final Color color;
  final double speed;
  final double phase;
}

class _Meteor {
  _Meteor(this.x, this.y, this.vx, this.vy, this.len, this.life);

  factory _Meteor.random() {
    final r = Random();
    return _Meteor(
      r.nextDouble(),
      r.nextDouble() * 0.35,
      0.35 + r.nextDouble() * 0.35,
      0.18 + r.nextDouble() * 0.18,
      0.12 + r.nextDouble() * 0.14,
      0.9 + r.nextDouble() * 0.6,
    );
  }

  double x;
  double y;
  final double vx;
  final double vy;
  final double len;
  double life;
}

class _Nebula {
  _Nebula(this.x, this.y, this.r, this.phase);
  final double x;
  final double y;
  final double r;
  final double phase;
}

class _StarPainter extends CustomPainter {
  _StarPainter({
    required this.stars,
    required this.meteors,
    required this.progress,
    required this.intensity,
    required this.lightTheme,
    required this.hidden,
    required this.accentA,
  }) : super(repaint: Listenable.merge([progress, intensity]));

  final List<_Star> stars;
  final List<_Meteor> meteors;
  final ValueNotifier<double> progress;
  final ValueNotifier<double> intensity;
  final bool lightTheme;
  final bool hidden;
  final Color accentA;

  static final _nebulas = [
    _Nebula(0.25, 0.30, 0.62, 0.0),
    _Nebula(0.72, 0.62, 0.70, 2.4),
    _Nebula(0.50, 0.82, 0.55, 4.2),
  ];

  final Paint _dot = Paint();
  final Paint _halo = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (hidden) return;
    final t = progress.value;
    final k = intensity.value;

    // 星云（无 MaskFilter：用渐变自然柔化）
    if (!lightTheme) {
      final glow = 0.05 + 0.03 * k;
      for (var i = 0; i < _nebulas.length; i++) {
        final n = _nebulas[i];
        final cx = (n.x + sin(2 * pi * (t * 0.8 + n.phase)) * 0.06) * size.width;
        final cy = (n.y + cos(2 * pi * (t * 0.6 + n.phase)) * 0.05) * size.height;
        final radius = n.r * size.shortestSide * (0.85 + 0.15 * sin(2 * pi * (t * 0.5 + n.phase * 1.7)));
        final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
        final cA = (i % 2 == 0 ? accentA : const Color(0xFF102544)).withValues(alpha: glow);
        final paint = Paint()
          ..shader = RadialGradient(
            colors: [cA, cA.withValues(alpha: glow * 0.55), Colors.transparent],
            stops: const [0.0, 0.42, 1.0],
          ).createShader(rect);
        canvas.drawCircle(Offset(cx, cy), radius, paint);
      }
    }

    // 星点：柔光核 + 光晕，两次实心圆（无逐星模糊）
    final glow = 0.75 + 0.5 * k;
    for (final s in stars) {
      final y = (s.y + t * s.speed) % 1.0;
      final flicker = 0.45 + 0.55 * (0.5 + 0.5 * sin(2 * pi * (t * 2.3 + s.phase)));
      final c = Offset(s.x * size.width, y * size.height);
      final rBase = lightTheme ? s.radius * 0.45 : s.radius * (0.9 + 0.25 * k);

      if (lightTheme) {
        _dot.color = const Color(0xFFC7CCD6).withValues(alpha: 0.14 * flicker);
        canvas.drawCircle(c, rBase, _dot);
      } else {
        // 光晕
        _halo.color = s.color.withValues(alpha: (flicker * glow * 0.16).clamp(0.0, 0.4));
        canvas.drawCircle(c, rBase * 2.4, _halo);
        // 核
        _dot.color = s.color.withValues(alpha: (flicker * glow).clamp(0.0, 1.0));
        canvas.drawCircle(c, rBase, _dot);
      }
    }

    // 流星
    for (final m in meteors) {
      final head = Offset(m.x * size.width, m.y * size.height);
      final dx = -m.vx / (m.vx.abs() + m.vy.abs());
      final dy = -m.vy / (m.vx.abs() + m.vy.abs());
      final tail = head + Offset(dx * m.len * size.width, dy * m.len * size.height);
      final fade = (m.life / 1.0).clamp(0.0, 1.0);
      if (lightTheme) {
        final alpha = (0.12) * fade;
        final paint = Paint()
          ..shader = LinearGradient(
            colors: [const Color(0x009A94B8), const Color(0xFF9A94B8).withValues(alpha: alpha)],
          ).createShader(Rect.fromPoints(tail, head))
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(tail, head, paint);
      } else {
        final paint = Paint()
          ..shader = LinearGradient(
            colors: [
              accentA.withValues(alpha: 0.32 * fade * (0.8 + 0.4 * k)),
              Colors.white.withValues(alpha: 0.8 * fade),
            ],
          ).createShader(Rect.fromPoints(tail, head))
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(tail, head, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StarPainter oldDelegate) =>
      oldDelegate.lightTheme != lightTheme ||
      oldDelegate.hidden != hidden ||
      oldDelegate.accentA != accentA;
}
