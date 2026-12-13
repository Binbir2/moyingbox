import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/glass_intensity.dart';

/// ============================================================
/// v1.7.5 水纹系统
///
/// 关键改动（解决「动画跑到一半定住 3~4 秒再突然消失」）：
/// 1. 不再用 Ticker/AnimationController —— 它们会被 TickerMode 静音，
///    弹窗出现时动画被冻结、关闭时时间跳变导致特效瞬间消失；
/// 2. 改用 Timer.periodic 推进时钟 + ValueNotifier 触发重绘；
/// 3. 只重绘 CustomPaint（repaint 直接监听时钟），不重建任何 Widget；
/// 4. 无特效时定时器自动停掉，静止状态 0 开销。
/// ============================================================

/// 全局特效入口：任何按钮都可以调用，水波从按钮中心扩散
class LiquidFx {
  LiquidFx._();
  static _RippleOverlayState? _state;

  /// 交互按钮点击：层层水波
  static void wave(Offset globalCenter, {int rings = 3}) {
    _state?.pulse(globalCenter, rings: rings);
  }

  /// 以某个 BuildContext 的控件中心为圆心荡开水波
  static void waveAt(BuildContext context, {int rings = 3}) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    wave(center, rings: rings);
  }
}

enum _Kind { trail, wave }

class _Fx {
  final Offset center;
  final int born;
  final _Kind kind;
  final int layer;
  final double angle; // 拖尾朝向
  _Fx(this.center, this.born, this.kind, this.layer, this.angle);
}

const int _trailLifeMs = 620;
const int _waveLifeMs = 820;

class RippleOverlay extends StatefulWidget {
  const RippleOverlay({super.key, required this.child});

  final Widget child;

  @override
  State<RippleOverlay> createState() => _RippleOverlayState();
}

class _RippleOverlayState extends State<RippleOverlay> {
  final List<_Fx> _fx = [];
  final ValueNotifier<int> _clock = ValueNotifier<int>(0);
  Timer? _timer;

  Offset? _lastPos;
  int _lastTrailAt = 0;
  double _lastAngle = 0;
  int? _lastDownAt;
  Offset? _lastDownPos;

  @override
  void initState() {
    super.initState();
    LiquidFx._state = this;
  }

  @override
  void dispose() {
    if (identical(LiquidFx._state, this)) LiquidFx._state = null;
    _timer?.cancel();
    _clock.dispose();
    super.dispose();
  }

  int get _now => DateTime.now().millisecondsSinceEpoch;

  void _ensureTimer() {
    _timer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      final now = _now;
      final before = _fx.length;
      _fx.removeWhere((f) {
        final life = f.kind == _Kind.trail ? _trailLifeMs : _waveLifeMs;
        return now - f.born > life;
      });
      // 有变化才重绘，避免空转
      if (_fx.isNotEmpty || before != _fx.length) {
        _clock.value = now;
      }
      if (_fx.isEmpty) {
        _timer?.cancel();
        _timer = null;
        _clock.value = now; // 最后一帧清空画面
      }
    });
  }

  /// 交互按钮：层层水波
  void pulse(Offset center, {int rings = 3}) {
    if (!GlassIntensity.instance.touchRipple) return;
    final now = _now;
    for (var i = 0; i < rings; i++) {
      _push(_Fx(center, now + i * 90, _Kind.wave, i, 0));
    }
    _invalidate();
  }

  void _push(_Fx f) {
    if (_fx.length >= 12) _fx.removeAt(0);
    _fx.add(f);
  }

  void _invalidate() {
    _ensureTimer();
    _clock.value = _now;
  }

  /// 滑动：水滴形拖尾
  void _onMove(PointerMoveEvent e) {
    if (!GlassIntensity.instance.touchRipple) return;
    final p = e.position;
    final now = _now;
    final last = _lastPos;
    if (last != null) {
      final d = p - last;
      final dist = d.distance;
      if (dist > 18 && now - _lastTrailAt > 42) {
        if (dist > 0.5) _lastAngle = math.atan2(d.dy, d.dx);
        _push(_Fx(p, now, _Kind.trail, 0, _lastAngle));
        _lastTrailAt = now;
        _invalidate();
      }
    }
    _lastPos = p;
  }

  /// 双击（全局）：三层水波；单击不产生任何特效
  void _onDown(PointerDownEvent e) {
    if (!GlassIntensity.instance.touchRipple) return;
    final now = _now;
    final lastAt = _lastDownAt;
    final lastPos = _lastDownPos;
    if (lastAt != null &&
        now - lastAt < 320 &&
        lastPos != null &&
        (e.position - lastPos).distance < 96) {
      pulse(e.position, rings: 3);
      _lastDownAt = null; // 一次双击只触发一轮
      _lastDownPos = null;
    } else {
      _lastDownAt = now;
      _lastDownPos = e.position;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      // 只观察指针，不参与手势竞争，绝不吞掉子控件的点击
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _FxPainter(_fx, _clock),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FxPainter extends CustomPainter {
  _FxPainter(this.fx, this.clock) : super(repaint: clock);

  final List<_Fx> fx;
  final ValueNotifier<int> clock;

  static final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  static final Paint _fill = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (fx.isEmpty) return;
    final now = clock.value;
    for (final f in fx) {
      final age = now - f.born;
      if (age < 0) continue;
      if (f.kind == _Kind.trail) {
        _drawTrail(canvas, f, age);
      } else {
        _drawWave(canvas, f, age);
      }
    }
  }

  /// 半透明灰色水滴：沿滑动方向拉长，快速淡出
  void _drawTrail(Canvas canvas, _Fx f, int age) {
    final t = age / _trailLifeMs;
    if (t >= 1) return;
    final fade = 1 - t;
    final len = 15.0 * (1 - t * 0.45);
    final wid = 7.0 * (1 - t * 0.35);
    final alpha = 0.30 * fade * fade;

    _fill.color = const Color(0xFFB9B9CC).withValues(alpha: alpha);

    canvas.save();
    canvas.translate(f.center.dx, f.center.dy);
    canvas.rotate(f.angle);
    // 水滴：前圆后尖
    final body = Rect.fromCenter(center: Offset.zero, width: len, height: wid);
    canvas.drawOval(body, _fill);
    canvas.drawCircle(Offset(len * 0.28, 0), wid * 0.52, _fill);
    canvas.restore();
  }

  /// 层层水波：同心圆环由内向外扩散，透明度递减
  void _drawWave(Canvas canvas, _Fx f, int age) {
    final t = age / _waveLifeMs;
    if (t >= 1) return;
    final eased = Curves.easeOutCubic.transform(t);
    final r = 26.0 + eased * (58.0 + f.layer * 22.0);
    final alpha = (1 - t) * (0.30 - f.layer * 0.06);
    if (alpha <= 0.01) return;

    _stroke
      ..strokeWidth = 2.0 * (1 - t * 0.5)
      ..color = Colors.white.withValues(alpha: alpha);
    canvas.drawCircle(f.center, r, _stroke);

    // 内侧细环，增强水波层次
    _stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: alpha * 0.45);
    canvas.drawCircle(f.center, r * 0.72, _stroke);
  }

  @override
  bool shouldRepaint(covariant _FxPainter oldDelegate) => true;
}
