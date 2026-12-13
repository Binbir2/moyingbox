import 'package:flutter/material.dart';

import '../theme/end_theme.dart';
import '../theme/motion.dart';
import '../theme/theme_controller.dart';
import 'ripple_overlay.dart';

/// 主题渐变按钮（按压缩放反馈 + 点击防抖）
class GlowButton extends StatefulWidget {
  const GlowButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.width,
    this.height = 46,
    this.loading = false,
    this.primary = true,
    this.borderOnly = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double? width;
  final double height;
  final bool loading;
  final bool primary;
  final bool borderOnly;

  @override
  State<GlowButton> createState() => _GlowButtonState();
}

class _GlowButtonState extends State<GlowButton> {
  bool _pressed = false;
  DateTime? _lastTap;

  void _handleTap() {
    final now = DateTime.now();
    if (_lastTap != null && now.difference(_lastTap!) < EndMotion.tapCooldown) return;
    _lastTap = now;
    LiquidFx.waveAt(context, rings: 2);
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final enabled = widget.onPressed != null && !widget.loading;
    final scale = _pressed ? 0.96 : 1.0;

    Widget inner;
    if (widget.primary) {
      inner = Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          gradient: spec.gradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: enabled
              ? [
                  BoxShadow(color: spec.glowColor, blurRadius: 16, spreadRadius: 1),
                ]
              : null,
        ),
        child: _content(spec),
      );
    } else {
      inner = Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: spec.accentA.withValues(alpha: 0.55), width: widget.borderOnly ? 1.6 : 1),
        ),
        child: _content(spec),
      );
    }

    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: enabled ? _handleTap : null,
      child: AnimatedScale(
        scale: scale,
        duration: EndMotion.press,
        curve: EndMotion.curve,
        child: inner,
      ),
    );
  }

  Widget _content(EndThemeSpec spec) {
    return Center(
      child: widget.loading
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: widget.primary ? spec.btnText : spec.accentA,
              ),
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 17, color: widget.primary ? spec.btnText : spec.accentA),
                    const SizedBox(width: 7),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: widget.primary ? spec.btnText : spec.accentA,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// 主题色标签（点击防抖）
class EndChip extends StatefulWidget {
  const EndChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  State<EndChip> createState() => _EndChipState();
}

class _EndChipState extends State<EndChip> {
  DateTime? _lastTap;

  void _handleTap() {
    final now = DateTime.now();
    if (_lastTap != null && now.difference(_lastTap!) < EndMotion.tapCooldown) return;
    _lastTap = now;
    LiquidFx.waveAt(context, rings: 2);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final selected = widget.selected;
    return GestureDetector(
      onTap: widget.onTap == null ? null : _handleTap,
      child: AnimatedContainer(
        duration: EndMotion.fast,
        curve: EndMotion.curve,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? spec.accentA : EndColors.borderInner,
            width: selected ? 1.4 : 1,
          ),
          color: selected ? spec.accentA.withValues(alpha: 0.18) : Colors.transparent,
          boxShadow: selected ? [BoxShadow(color: spec.glowColor, blurRadius: 10)] : null,
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            // 浅色表面选中文字加深，保证白底可读
            color: selected
                ? (EndTheme.instance.isLightSurface
                    ? Color.lerp(spec.accentA, Colors.black, 0.32)!
                    : spec.accentA)
                : EndColors.textSecondary,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// 统计徽章
class StatBadge extends StatelessWidget {
  const StatBadge({super.key, required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: spec.accentA.withValues(alpha: 0.1),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: spec.accentB),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
          const SizedBox(width: 2),
          Text(
            value,
            style: TextStyle(fontSize: 12, color: spec.accentA, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// 主题渐变文字标题
class GradientTitle extends StatelessWidget {
  const GradientTitle(this.text, {super.key, this.size = 17});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return ShaderMask(
      shaderCallback: (bounds) => titleGradient(spec).createShader(bounds),
      child: Text(
        text,
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, letterSpacing: 0.5),
      ),
    );
  }
}

/// 消息入场动画（淡入 + 上移）
class MessageFadeIn extends StatelessWidget {
  const MessageFadeIn({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: EndMotion.messageIn,
      curve: EndMotion.curve,
      builder: (context, v, child) {
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, (1 - v) * 8), child: child),
        );
      },
      child: child,
    );
  }
}

/// 页面过渡路由（淡入 + 轻微上移）
Route<T> fadeRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: EndMotion.page,
    reverseTransitionDuration: EndMotion.pageReverse,
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: EndMotion.curveCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}
