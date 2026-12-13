import 'package:flutter/material.dart';

import '../widgets/css_glass.dart';
import '../widgets/glass.dart';
import 'theme_controller.dart';

/// 末影box · 视觉基座（运行时随 背景基调 × 界面风格 × 色彩主题 动态派生）
/// 表面颜色全部由 [EndTheme] 组合状态计算，页面代码无需感知具体模式
class EndColors {
  EndColors._();

  static bool get _light => EndTheme.instance.isLightSurface;
  static bool get _minimal => EndTheme.instance.isMinimal;

  /// 深空基底（黑夜已提亮，避免过黑；白昼/极简为浅色；IP/炫酷黑用自定义基底）
  static Color? get _surfaceBase => EndTheme.instance.spec.surfaceBase;
  /// 末影紫 v1.6.6 精确配色：面板/输入区/浮层按用户参考图锁定
  static bool get _isPurple => EndTheme.instance.spec.id == EndThemeId.purple;
  static Color get bgDeep => _surfaceBase ??
      (_light ? const Color(0xFFF4F5F8) : const Color(0xFF0F121C));
  static Color get bgMid => _surfaceBase != null
      ? Color.lerp(_surfaceBase!, Colors.white, 0.05)!
      : _light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF171B28);

  // 玻璃层级：末影紫=梦幻紫半透明磨砂面板（v1.7.2 梦幻紫提亮版）
  static Color get glassSide => _minimal
      ? const Color(0xFFFFFFFF)
      : _light
          ? const Color(0xE6F4F2F9)
          : _isPurple
              ? const Color(0x88382D68) // 左/右梦幻紫工作框
              : _surfaceBase != null
                  ? const Color(0x8A1B2430)
                  : const Color(0x6A3A3168);
  static Color get glassMid => _minimal
      ? const Color(0xFFFFFFFF)
      : _light
          ? const Color(0xEFF6F4FA)
          : _isPurple
              ? const Color(0x9033285E) // 中间梦幻紫工作框
              : _surfaceBase != null
                  ? const Color(0x99404A58)
                  : const Color(0x7D423A78);

  // 内部细线
  static Color get borderInner => _minimal
      ? const Color(0xFFD8DDE6)
      : _isPurple
          ? const Color(0x555A5090) // 梦幻紫细线
          : const Color(0x21B39DFF);
  static Color get borderInnerHover => _minimal
      ? const Color(0xFFB9C0CC)
      : _isPurple
          ? const Color(0x777C72B0)
          : const Color(0x42B39DFF);

  /// 可读加权的强调色：浅色表面上自动压暗，避免「浅蓝字压浅蓝底」看不清
  static Color get accentStrong {
    final a = EndTheme.instance.spec.accentA;
    if (!_light) return a;
    return Color.lerp(a, const Color(0xFF0A0A14), 0.45)!;
  }

  /// 可读加权的次强调色
  static Color get accentStrongB {
    final b = EndTheme.instance.spec.accentB;
    if (!_light) return b;
    return Color.lerp(b, const Color(0xFF0A0A14), 0.50)!;
  }

  /// 文字三级灰阶（随主题反转：深色主题用浅字，浅色表面用深字）
  static Color get textPrimary => EndTheme.instance.spec.textPrimary;
  static Color get textSecondary => EndTheme.instance.spec.textSecondary;
  static Color get textTertiary => EndTheme.instance.spec.textTertiary;

  /// 玻璃卡片底色：末影紫=梦幻紫工作框
  static Color get glassCard => _minimal
      ? const Color(0xFFFFFFFF)
      : _light
          ? const Color(0xD9F4F2FA)
          : _isPurple
              ? const Color(0x88382D68)
              : const Color(0x9A463D72);
  static Color get glassInput => _minimal
      ? const Color(0xFFEFF1F4)
      : _light
          ? const Color(0xCCE9E7F2)
          : _isPurple
              ? const Color(0xB8403570) // 输入框/下拉/气泡梦幻紫底
              : const Color(0x99141128);

  // 代码配色
  static Color get codeBg => _minimal
      ? const Color(0xFFF5F6F8)
      : _light
          ? const Color(0xE6FFFFFF)
          : _isPurple
              ? const Color(0xB8251E48) // 代码区梦幻紫底
              : const Color(0xA6080612);
  // 代码配色（浅色表面用深色版本，保证白底可读）
  static Color get codeKeyword => _light ? const Color(0xFF7A4FBF) : const Color(0xFFC9A6FF);
  static Color get codeString => _light ? const Color(0xFF1D6FB8) : const Color(0xFF8ED4FF);
  static Color get codeComment => _light
      ? const Color(0xFF5B5F73)
      : _isPurple
          ? const Color(0xFF8A93B8) // v1.7.1 深紫底注释提亮
          : const Color(0xFF6B7899);
  static Color get codeText => _minimal
      ? const Color(0xFF1F2430)
      : _light
          ? const Color(0xFF26223A)
          : const Color(0xFFD0CDE8);

  // 语义色
  static const Color success = Color(0xFF7FD4A3);
  static const Color error = Color(0xFFCF6679);
  static const Color warn = Color(0xFFD9A441);

  /// 主题驱动的主强调色
  static Color accentA(BuildContext context) => EndTheme.of(context).accentA;
  static Color accentB(BuildContext context) => EndTheme.of(context).accentB;

  /// 用户消息气泡文字：末影紫深紫底上用银色保证可读（v1.7.2 修复黑字看不清）
  static Color get userBubbleText => _light
      ? const Color(0xFF1B1724)
      : _isPurple
          ? const Color(0xFFEFEBFF) // 银色文字
          : const Color(0xFF0C2230);

  /// AI 回复正文：末影紫深紫工作框上用浅色文字（v1.7.1 提亮）
  static Color get aiBodyText => _minimal
      ? const Color(0xFF22262E)
      : _light
          ? const Color(0xFF26223A)
          : _isPurple
              ? const Color(0xFFF0EBFF)
              : const Color(0xFFE9F0FA);

  /// 输入框内文字：末影紫输入框是深紫黑底，需浅色文字（v1.7.1 提亮）
  static Color get inputText => _minimal
      ? const Color(0xFF1F2430)
      : _light
          ? const Color(0xFF26223A)
          : _isPurple
              ? const Color(0xFFEAE3FF)
              : const Color(0xFFE9F0FA);

  /// 浮层（对话框/菜单/底部面板）基底：末影紫梦幻紫
  static Color get overlayBase => _minimal
      ? const Color(0xFFFFFFFF)
      : _light
          ? const Color(0xF2F5F2FC)
          : _isPurple
              ? const Color(0xF2382D68)
              : const Color(0xF2211A38);
}

/// 渐变标题文字渐变：浅色表面（白昼/极简）使用深色渐变保证可读
LinearGradient titleGradient(EndThemeSpec spec) {
  if (EndTheme.instance.isLightSurface) {
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        spec.textPrimary,
        Color.lerp(spec.accentA, Colors.black, 0.30)!,
      ],
    );
  }
  return spec.gradient;
}

/// 背景渐变（末影紫梦幻紫提亮版）
LinearGradient endBackgroundGradient(EndThemeSpec spec) {
  if (EndTheme.instance.isPurple && !EndTheme.instance.isLightSurface) {
    return const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF221C50), Color(0xFF302868), Color(0xFF3D3078)],
      stops: [0.0, 0.55, 1.0],
    );
  }
  if (EndTheme.instance.isLightSurface) {
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        const Color(0xFFF4F5F8),
        spec.bgGlowA,
        spec.bgGlowB,
        const Color(0xFFFBFBFC),
      ],
      stops: const [0.0, 0.35, 0.7, 1.0],
    );
  }
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      const Color(0xFF0F121C),
      spec.bgGlowA.withValues(alpha: 0.6),
      spec.bgGlowB.withValues(alpha: 0.4),
      const Color(0xFF171B28),
    ],
    stops: const [0.0, 0.35, 0.7, 1.0],
  );
}

/// 柔和外发光
List<BoxShadow> softGlow(BuildContext context, {double blur = 30}) {
  final spec = EndTheme.of(context);
  // v1.7.2：边缘发光更明显（提高 blur 与 spread）
  return [
    BoxShadow(color: spec.glowColor, blurRadius: blur, spreadRadius: 4),
    BoxShadow(
      color: EndTheme.instance.isLightSurface
          ? const Color(0x1F000000)
          : const Color(0x59000000),
      blurRadius: 36,
      offset: const Offset(0, 10),
    ),
  ];
}

/// 液态玻璃渐变描边容器（HTML 效果对应：gradient border + backdrop blur）
/// 最外层使用 AnimatedContainer，主题切换时边框渐变平滑过渡（300ms）
class GlassBorder {
  GlassBorder._();

  /// IP 主题面板描边色（洛天依=天依蓝，洛克王国=鎏金，终末地=电光蓝）
  static Color ipBorderColor(EndThemeSpec spec) {
    return switch (EndTheme.instance.uiStyle) {
      UiStyle.roco => const Color(0xFFE8C56A),
      UiStyle.endfield => const Color(0xFF57C8F5),
      _ => spec.accentA,
    };
  }

  /// IP 主题磨砂玻璃底色（较高清晰度磨砂：较高透明度 + 与背景协调的暖/冷调）
  static Color ipGlassColor(EndThemeSpec spec) {
    return switch (EndTheme.instance.uiStyle) {
      // 洛克王国：暖白磨砂，与黄昏森林金调协调
      UiStyle.roco => const Color(0xC4F6F1E4),
      // 终末地：冷暗蓝磨砂，工业终端
      UiStyle.endfield => const Color(0x991B2A36),
      // 洛天依：月白磨砂，舞台光束暖调
      _ => const Color(0xB8F2F6FC),
    };
  }

  /// IP 主题对话框圆角（完整风味：洛天依=卷轴上圆下直，洛克=魔法圆弧，终末地=终端小圆角）
  static BorderRadius ipBubbleRadius(EndThemeSpec spec, {required bool isUser}) {
    return switch (EndTheme.instance.uiStyle) {
      // 洛天依·歌行四方：卷轴感，顶部大圆角、底部小圆角
      UiStyle.luotianyi => isUser
          ? const BorderRadius.only(
              topLeft: Radius.circular(18), topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18), bottomRight: Radius.circular(5))
          : const BorderRadius.only(
              topLeft: Radius.circular(18), topRight: Radius.circular(18),
              bottomLeft: Radius.circular(5), bottomRight: Radius.circular(18)),
      // 洛克王国·王国城堡：魔法手册大圆弧
      UiStyle.roco => BorderRadius.circular(20),
      // 终末地·废墟终端：硬核小圆角
      UiStyle.endfield => BorderRadius.circular(8),
      _ => BorderRadius.circular(isUser ? 16 : 16),
    };
  }

  /// v1.7.2 CSS版：纯 Flutter 伪液态玻璃（BackdropFilter + 多层内阴影 + 渐变高光）
  /// 默认路径用 GlassCard（GPU 着色器加速，性能优于自实现）；IP 主题/自定义色保留 legacy
  static Widget wrap({
    required BuildContext context,
    required Widget child,
    double borderWidth = 2,
    double radius = 18,
    Color? glassColor,
    double blur = 18,
    bool glow = true,
  }) {
    final ip = EndTheme.instance.isIpStyle;
    final minimal = EndTheme.instance.isMinimal;
    final effectiveWidth = ip ? 2.0 : (borderWidth + 0.4);

    // 轻拟态极简：白底细框，不做玻璃效果
    if (minimal) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD8DDE6), width: 1.2),
          boxShadow: const [
            BoxShadow(color: Color(0x0D000000), blurRadius: 10, offset: Offset(0, 3)),
          ],
        ),
        child: child,
      );
    }

    // 自定义玻璃色或 IP 主题：用传统实现（IP 有专属配色）
    if (glassColor != null || ip) {
      return _legacyWrap(
        context: context,
        child: child,
        borderWidth: borderWidth,
        radius: radius,
        glassColor: glassColor,
        blur: blur,
        glow: glow,
      );
    }

    // v1.7.2 CSS版：纯 Flutter 伪液态玻璃（BackdropFilter + 多层内阴影 + 渐变高光）
    final s = EndTheme.of(context);
    return CssGlassPanel(
      radius: radius,
      borderWidth: effectiveWidth,
      borderGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [s.accentA, s.accentB, s.accentA],
      ),
      outerShadow: glow ? softGlow(context) : null,
      child: child,
    );
  }

  /// 轻量玻璃：IP 主题与自定义玻璃色走同一套静态磨砂面板（无 BackdropFilter）
  static Widget _legacyWrap({
    required BuildContext context,
    required Widget child,
    double borderWidth = 2,
    double radius = 18,
    Color? glassColor,
    double blur = 18,
    bool glow = true,
  }) {
    final spec = EndTheme.of(context);
    final ip = EndTheme.instance.isIpStyle;
    final effectiveWidth = ip ? 2.0 : (borderWidth + 0.4);
    final effectiveGlass =
        ip ? (glassColor ?? GlassBorder.ipGlassColor(spec)) : glassColor;
    final borderGrad = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: ip
          ? [
              GlassBorder.ipBorderColor(spec),
              GlassBorder.ipBorderColor(spec).withValues(alpha: 0.5),
            ]
          : [spec.accentA, spec.accentB, spec.accentA],
    );

    // 末影紫：面板固定深紫基底，保证银白文字对比（不受外部 glassColor 亮度影响）
    final purpleDark = !ip && spec.id == EndThemeId.purple;
    return GlassPanel(
      radius: radius,
      borderWidth: effectiveWidth,
      borderGradient: borderGrad,
      outerShadow: glow ? softGlow(context) : null,
      tint: purpleDark ? const Color(0xFF2C2459) : effectiveGlass,
      fillAlpha: purpleDark ? 0.42 : (effectiveGlass != null && effectiveGlass.a > 0.5 ? 0.16 : 0.10),
      child: child,
    );
  }
}

/// 主题 Material Theme 基座
ThemeData buildEndTheme(EndThemeSpec spec) {
  final base = ThemeData(useMaterial3: true, brightness: spec.brightness);

  return base.copyWith(
    scaffoldBackgroundColor: EndColors.bgDeep,
    colorScheme: ColorScheme.fromSeed(
      seedColor: spec.accentA,
      brightness: spec.brightness,
    ).copyWith(
      primary: spec.accentA,
      secondary: spec.accentB,
      surface: EndColors.glassCard,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: spec.textMain,
      displayColor: spec.textMain,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        color: spec.accentA,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: 1,
      ),
      iconTheme: IconThemeData(color: spec.accentA),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: EndColors.glassInput,
      hintStyle: TextStyle(color: EndColors.textTertiary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: EndColors.borderInner),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: EndColors.borderInner),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: spec.accentA, width: 1.4),
      ),
    ),
    dividerColor: EndColors.borderInner,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: EndColors.overlayBase,
      contentTextStyle: TextStyle(color: spec.textMain),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: spec.accentA.withValues(alpha: 0.35)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: EndColors.overlayBase,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: spec.accentA.withValues(alpha: 0.4)),
      ),
      titleTextStyle: TextStyle(color: spec.accentA, fontSize: 17, fontWeight: FontWeight.w600),
      contentTextStyle: TextStyle(color: EndColors.textSecondary),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: EndColors.overlayBase,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    // 玻璃拟态下拉弹窗：半透底色 + 主题细发光边框
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(EndColors.overlayBase),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(
          BorderSide(color: spec.accentA.withValues(alpha: 0.45), width: 1.2),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        elevation: const WidgetStatePropertyAll(18),
        shadowColor: WidgetStatePropertyAll(spec.glowColor),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: EndColors.overlayBase,
      textStyle: TextStyle(color: EndColors.textPrimary, fontSize: 13.5),
    ),
    listTileTheme: ListTileThemeData(
      textColor: EndColors.textPrimary,
      iconColor: EndColors.textSecondary,
    ),
  );
}

/// 文案样式
class EndText {
  EndText._();

  static const TextStyle title = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5);
  static const TextStyle section = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.8);
  static const TextStyle body = TextStyle(fontSize: 14.5, height: 1.75);
  static const TextStyle bodySecondary = TextStyle(fontSize: 14, height: 1.75);
  static const TextStyle dim = TextStyle(fontSize: 12);
  static const TextStyle mono = TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.6);
}
