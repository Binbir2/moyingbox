import 'package:flutter/material.dart';

import '../theme/glass_intensity.dart';
import 'glass.dart';

/// 兼容层：v1.7.5 起改用静态磨砂玻璃面板（GlassPanel），
/// 不再使用 BackdropFilter，避免滚动时逐帧重算高斯模糊。
class CssGlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final double borderWidth;
  final Gradient? borderGradient;
  final List<BoxShadow>? outerShadow;
  final EdgeInsetsGeometry? padding;
  final double fillAlpha;

  const CssGlassPanel({
    super.key,
    required this.child,
    this.radius = 18,
    this.borderWidth = 2,
    this.borderGradient,
    this.outerShadow,
    this.padding,
    this.fillAlpha = 0.10,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: radius,
      borderWidth: borderWidth,
      borderGradient: borderGradient,
      outerShadow: outerShadow,
      padding: padding,
      fillAlpha: fillAlpha,
      child: child,
    );
  }
}

/// 伪液态玻璃按钮（轻量：主题渐变 + 内高光，无模糊）
class CssGlassButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final double radius;
  final Gradient? gradient;
  final EdgeInsetsGeometry? padding;

  const CssGlassButton({
    super.key,
    required this.child,
    this.onPressed,
    this.radius = 12,
    this.gradient,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final gi = GlassIntensity.instance;
    final enabled = onPressed != null;

    return GestureDetector(
      onTap: onPressed,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: enabled || gi.isOff ? 1.0 : 0.5,
        child: Container(
          padding: padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: gradient,
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                    BoxShadow(
                      color: Colors.white.withValues(alpha: gi.isOff ? 0 : 0.25),
                      blurRadius: 1,
                      spreadRadius: -1,
                      offset: const Offset(0, -1),
                    ),
                  ]
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}
