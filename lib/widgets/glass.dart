import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/theme_controller.dart';
import '../theme/glass_intensity.dart';

/// ============================================================
/// v1.7.5 玻璃体系（性能优先）
///
/// 设计原则：
/// 1. 模糊只做一次 —— 放在背景层（FrostBackdrop），静态缓存；
/// 2. 面板本身只用「半透明填充 + 内高光 + 内阴影 + 顶部反光」，
///    不含 BackdropFilter，滚动/输入时不会触发重新高斯模糊；
/// 3. 因此滑动列表、打字、动画都不会掉帧。
/// ============================================================

/// 背景磨砂层：把背景（渐变 + 星点）整体做一次高斯模糊
/// 关闭玻璃时为直通，不产生任何模糊开销
class FrostBackdrop extends StatelessWidget {
  const FrostBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sigma = GlassIntensity.instance.blur * 0.85;
    if (sigma <= 0.1) return child;
    return RepaintBoundary(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.clamp,
        ),
        child: child,
      ),
    );
  }
}

/// 磨砂玻璃面板（无 BackdropFilter，极低开销）
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 18,
    this.borderWidth = 1.4,
    this.borderGradient,
    this.outerShadow,
    this.padding,
    this.tint,
    this.fillAlpha = 0.10,
    this.showSheen = true,
  });

  final Widget child;
  final double radius;
  final double borderWidth;
  final Gradient? borderGradient;
  final List<BoxShadow>? outerShadow;
  final EdgeInsetsGeometry? padding;

  /// 主题色染色（默认取当前主题主色）
  final Color? tint;

  /// 玻璃填充强度（0~0.35）：越大越不透明，子页面卡片用 0.18~0.26
  final double fillAlpha;

  /// 顶部反光带
  final bool showSheen;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final on = !GlassIntensity.instance.isOff;
    final t = tint ?? spec.accentA;
    final innerRadius = (radius - borderWidth).clamp(0.0, radius);
    final light = EndTheme.instance.isLightSurface;

    // 深色主题：薄白+主题色微透（保持深紫/深蓝底）；浅色主题：厚白+浅主题色
    final fillTop = light
        ? Colors.white.withValues(alpha: 0.55 + fillAlpha * 0.4)
        : Colors.white.withValues(alpha: fillAlpha * 0.9);
    final fillMid = t.withValues(alpha: light ? fillAlpha * 1.0 : (on ? fillAlpha * 1.5 : fillAlpha * 1.1));
    final fillBottom = light
        ? t.withValues(alpha: fillAlpha * 0.6)
        : Colors.black.withValues(alpha: 0.10 + fillAlpha * 0.3);

    final body = ClipRRect(
      borderRadius: BorderRadius.circular(innerRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(innerRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [fillTop, fillMid, fillBottom],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // 顶部反光（模拟玻璃受光）
            if (showSheen)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: innerRadius * 1.5 + 10,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(innerRadius)),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: light ? 0.34 : 0.16),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // 内描边：左上亮、右下暗，制造厚度
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(innerRadius),
                    border: Border.all(
                      color: light
                          ? Colors.white.withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.18),
                      width: 1,
                    ),
                  ),
                ),
              ),
            ),
            Padding(padding: padding ?? EdgeInsets.zero, child: child),
          ],
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: borderGradient,
        boxShadow: outerShadow,
      ),
      padding: EdgeInsets.all(borderWidth),
      child: body,
    );
  }
}

/// 子页面玻璃卡片（中等透明度 + 平滑展开动画）
/// 用于设置页、模型选择、推理强度等底部抽屉
class GlassSheetCard extends StatelessWidget {
  const GlassSheetCard({
    super.key,
    required this.child,
    this.radius = 20,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 16),
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return GlassPanel(
      radius: radius,
      borderWidth: 1.4,
      fillAlpha: 0.24, // 中等透明度，保证文字可读
      showSheen: true,
      borderGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [spec.accentA, spec.accentB, spec.accentA],
      ),
      outerShadow: [
        BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, -6)),
      ],
      padding: padding,
      child: child,
    );
  }
}

/// 顶部小把手
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return Center(
      child: Container(
        width: 38,
        height: 4,
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          color: spec.accentA.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

/// 统一的底部抽屉：透明背景 + 玻璃卡片 + 平滑上滑淡入
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: dismissible,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    backgroundColor: Colors.transparent,
    elevation: 0,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 280),
      reverseDuration: Duration(milliseconds: 220),
    ),
    builder: (ctx) {
      return GlassSheetCard(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.86,
          ),
          child: builder(ctx),
        ),
      );
    },
  );
}
