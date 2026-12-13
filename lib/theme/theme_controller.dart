import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 主题标识（色彩基调）
enum EndThemeId { purple, blue, green, prism, black }

/// 界面风格（一级主题菜单）：玻璃拟态 / 轻拟态极简 / 三套 IP 主题
enum UiStyle { glass, minimal, luotianyi, roco, endfield }

/// 背景基调：黑夜 / 白昼
enum BgMode { dark, light }

/// 主题颜色规格（运行时合成，随 色彩主题 × 界面风格 × 背景基调 组合）
class EndThemeSpec {
  const EndThemeSpec({
    required this.id,
    required this.label,
    required this.accentA,
    required this.accentB,
    required this.btnText,
    required this.glowColor,
    required this.bgGlowA,
    required this.bgGlowB,
    required this.brightness,
    required this.textMain,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.gradientColors,
    this.surfaceBase,
  });

  final EndThemeId id;
  final String label;
  final Color accentA;
  final Color accentB;
  final Color btnText;
  final Color glowColor;
  final Color bgGlowA;
  final Color bgGlowB;
  final Brightness brightness;
  final Color textMain;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final List<Color> gradientColors;

  /// 自定义深空基底（IP 主题专用；null 走 EndColors 默认深空）
  final Color? surfaceBase;

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientColors,
      );
}

/// 主题控制器：一级菜单（风格） × 色彩主题 × 背景基调 + 动画/粒子开关
/// 切换统一 300ms 平滑过渡；相同目标幂等、短时重复调用被防抖忽略，杜绝卡顿硬闪。
/// [spec] 为运行时合成结果：深色玻璃用原四色；白昼玻璃反转文字；
/// 轻拟态极简固定白底黑字细黑框，主题色仅作点缀（滑块/选中态）；
/// IP 主题（洛天依/洛克王国/终末地）自带配色体系，素材路径占位、内建配色直接可用。
class EndTheme extends ChangeNotifier {
  EndTheme._();
  static final EndTheme instance = EndTheme._();

  static const _kTheme = 'endforge.themeId';
  static const _kAnimations = 'endforge.animations';
  static const _kUiStyle = 'endforge.uiStyle';
  static const _kBgMode = 'endforge.bgMode';
  static const _kDayParticles = 'endforge.dayParticles';

  /// 切换防抖冷却（与 AnimatedTheme 动画时长一致）
  static const _switchCooldown = Duration(milliseconds: 300);

  /// 四个常规色彩基调（深色玻璃基底）+ 炫酷黑（仅黑夜显示）
  static const specs = <EndThemeSpec>[
    // 末影紫（v1.7.2 梦幻紫加深版 + 高级银文字）
    EndThemeSpec(
      id: EndThemeId.purple,
      label: '末地紫',
      accentA: Color(0xFFA088FF),
      accentB: Color(0xFFC088FF),
      btnText: Colors.white,
      glowColor: Color(0x778B7CE0),
      bgGlowA: Color(0x666A5AB0),
      bgGlowB: Color(0x554A3F80),
      brightness: Brightness.dark,
      textMain: Color(0xFFD8DCE8),
      textPrimary: Color(0xFFE0E4F0),
      textSecondary: Color(0xFFB8BED4),
      textTertiary: Color(0xFF989EBC),
      gradientColors: [Color(0xFF554890), Color(0xFF453878), Color(0xFF352860)],
      surfaceBase: Color(0xFF221C50),
    ),
    // 蓝色
    EndThemeSpec(
      id: EndThemeId.blue,
      label: '天依蓝',
      accentA: Color(0xFF5B9BFF),
      accentB: Color(0xFF8FD0FF),
      btnText: Colors.white,
      glowColor: Color(0x595B9BFF),
      bgGlowA: Color(0x1A5B9BFF),
      bgGlowB: Color(0x128FD0FF),
      brightness: Brightness.dark,
      textMain: Color(0xFFE8EBF5),
      textPrimary: Color(0xFFF1F4FB),
      textSecondary: Color(0xFFC6D3ED),
      textTertiary: Color(0xFFA3B7DA),
      gradientColors: [Color(0xFF5B9BFF), Color(0xFF8FD0FF)],
      surfaceBase: Color(0xFF0A1424),
    ),
    // 绿色（初音未来绿渐变）
    EndThemeSpec(
      id: EndThemeId.green,
      label: '初音绿',
      accentA: Color(0xFF39C5BB),
      accentB: Color(0xFF5FD8CE),
      btnText: Color(0xFF06281A),
      glowColor: Color(0x5239C5BB),
      bgGlowA: Color(0x1639C5BB),
      bgGlowB: Color(0x105FD8CE),
      brightness: Brightness.dark,
      textMain: Color(0xFFE9F3ED),
      textPrimary: Color(0xFFF1F7F2),
      textSecondary: Color(0xFFC8E6D8),
      textTertiary: Color(0xFFA6CFC3),
      gradientColors: [Color(0xFF2FB8AF), Color(0xFF39C5BB), Color(0xFF47D6CC)],
      surfaceBase: Color(0xFF081812),
    ),
    // 炫彩白（明亮玻璃基：深色文字）
    EndThemeSpec(
      id: EndThemeId.prism,
      label: '炫彩白',
      accentA: Color(0xFF6E5FBF),
      accentB: Color(0xFF3E8FD8),
      btnText: Colors.white,
      glowColor: Color(0x426E5FBF),
      bgGlowA: Color(0x14B4A0FF),
      bgGlowB: Color(0x1078C8FF),
      brightness: Brightness.light,
      textMain: Color(0xFF2B2735),
      textPrimary: Color(0xFF1B1724),
      textSecondary: Color(0xFF4A4560),
      textTertiary: Color(0xFF7A768F),
      gradientColors: [Color(0xFFF2F0FF), Color(0xFFB4A0FF), Color(0xFF78C8FF)],
    ),
    // 炫酷黑（VS Code 深色编辑器风格；仅黑夜模式显示）
    EndThemeSpec(
      id: EndThemeId.black,
      label: '炫酷黑',
      accentA: Color(0xFF569CD6),
      accentB: Color(0xFF4EC9B0),
      btnText: Colors.white,
      glowColor: Color(0x4A569CD6),
      bgGlowA: Color(0x14569CD6),
      bgGlowB: Color(0x104EC9B0),
      brightness: Brightness.dark,
      textMain: Color(0xFFDCE6F0),
      textPrimary: Color(0xFFF0F4F9),
      textSecondary: Color(0xFFB6C4D6),
      textTertiary: Color(0xFF93A3B8),
      gradientColors: [Color(0xFF3E6C9E), Color(0xFF569CD6), Color(0xFF4EC9B0)],
      surfaceBase: Color(0xFF14181F),
    ),
  ];

  /// 三套 IP 主题规格（一级菜单项；深色基底，文字高对比；素材路径占位）
  static const ipStyleSpecs = <UiStyle, EndThemeSpec>{
    UiStyle.luotianyi: EndThemeSpec(
      id: EndThemeId.purple,
      label: '洛天依 · 歌行四方',
      accentA: Color(0xFF66CCFF),
      accentB: Color(0xFFF5D98A),
      btnText: Color(0xFF06283C),
      glowColor: Color(0x4A66CCFF),
      bgGlowA: Color(0x1866CCFF),
      bgGlowB: Color(0x10F5D98A),
      brightness: Brightness.dark,
      textMain: Color(0xFFEAF6FF),
      textPrimary: Color(0xFFF4FBFF),
      textSecondary: Color(0xFFC4E2F5),
      textTertiary: Color(0xFFA0C6DE),
      gradientColors: [Color(0xFF66CCFF), Color(0xFF9FE0FF), Color(0xFFF5D98A)],
      surfaceBase: Color(0xFF0E1A26),
    ),
    UiStyle.roco: EndThemeSpec(
      id: EndThemeId.blue,
      label: '洛克王国 · 王国城堡',
      accentA: Color(0xFF5A7BFF),
      accentB: Color(0xFFF0C75A),
      btnText: Colors.white,
      glowColor: Color(0x4A5A7BFF),
      bgGlowA: Color(0x185A7BFF),
      bgGlowB: Color(0x10F0C75A),
      brightness: Brightness.dark,
      textMain: Color(0xFFEAF0FF),
      textPrimary: Color(0xFFF4F7FF),
      textSecondary: Color(0xFFC6D2F0),
      textTertiary: Color(0xFFA3B3D8),
      gradientColors: [Color(0xFF5A7BFF), Color(0xFF8FA8FF), Color(0xFFF0C75A)],
      surfaceBase: Color(0xFF12162A),
    ),
    UiStyle.endfield: EndThemeSpec(
      id: EndThemeId.black,
      label: '终末地 · 废墟终端',
      accentA: Color(0xFF4FC3F7),
      accentB: Color(0xFFFFB74D),
      btnText: Colors.white,
      glowColor: Color(0x4A4FC3F7),
      bgGlowA: Color(0x164FC3F7),
      bgGlowB: Color(0x10FFB74D),
      brightness: Brightness.dark,
      textMain: Color(0xFFDCEAF4),
      textPrimary: Color(0xFFF0F7FC),
      textSecondary: Color(0xFFB4CCDA),
      textTertiary: Color(0xFF90AABC),
      gradientColors: [Color(0xFF2E5F7A), Color(0xFF4FC3F7), Color(0xFFFFB74D)],
      surfaceBase: Color(0xFF0E1418),
    ),
  };

  // ---------- 状态 ----------
  EndThemeId _themeId = EndThemeId.blue;
  UiStyle _uiStyle = UiStyle.glass;

  /// 全局只保留白昼模式（黑夜模式已按产品要求取消）
  BgMode _bgMode = BgMode.light;
  bool _animations = true;
  bool _dayParticles = true;

  // 防抖时间戳（各维度独立）
  DateTime _lastThemeSet = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastStyleSet = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastBgSet = DateTime.fromMillisecondsSinceEpoch(0);

  EndThemeSpec? _composed;

  // ---------- 派生读取 ----------

  /// 是否浅色表面（白昼玻璃 或 轻拟态极简）
  /// 末影紫固定为深色主题（替代原深色主题，背景+三工作框深紫），不走白昼反转
  bool get isLightSurface {
    if (_uiStyle == UiStyle.minimal) return true;
    if (ipStyleSpecs.containsKey(_uiStyle)) return false;
    if (_themeId == EndThemeId.purple) return false;
    return _bgMode == BgMode.light;
  }

  /// 是否轻拟态极简
  bool get isMinimal => _uiStyle == UiStyle.minimal;

  /// 是否末影紫主题（深色末地天空）
  bool get isPurple => !isIpStyle && _themeId == EndThemeId.purple;

  /// 是否 IP 主题风格
  bool get isIpStyle => ipStyleSpecs.containsKey(_uiStyle);

  EndThemeSpec get baseSpec {
    if (isIpStyle) return ipStyleSpecs[_uiStyle]!;
    return specs.firstWhere((s) => s.id == _themeId);
  }

  /// 运行时合成规格（组合后唯一事实来源）
  EndThemeSpec get spec {
    if (_composed != null) return _composed!;
    _composed = _compose();
    return _composed!;
  }

  EndThemeSpec _compose() {
    final b = baseSpec;
    // IP 主题：固定深色基底 + 自身配色，白昼切换仅轻微提亮背景
    if (isIpStyle) {
      if (_bgMode == BgMode.light) {
        return EndThemeSpec(
          id: b.id,
          label: b.label,
          accentA: b.accentA,
          accentB: b.accentB,
          btnText: b.btnText,
          glowColor: b.accentA.withValues(alpha: 0.30),
          bgGlowA: b.accentA.withValues(alpha: 0.10),
          bgGlowB: b.accentB.withValues(alpha: 0.10),
          brightness: b.brightness,
          textMain: b.textMain,
          textPrimary: b.textPrimary,
          textSecondary: b.textSecondary,
          textTertiary: b.textTertiary,
          gradientColors: b.gradientColors,
          surfaceBase: Color.lerp(b.surfaceBase, const Color(0xFF30343C), 0.25),
        );
      }
      return b;
    }
    if (_uiStyle == UiStyle.minimal) {
      // 轻拟态极简：白底黑字细黑框，主题色点缀
      return EndThemeSpec(
        id: _themeId,
        label: '${b.label} · 极简',
        accentA: b.accentA,
        accentB: b.accentB,
        btnText: const Color(0xFF17181D),
        glowColor: b.accentA.withValues(alpha: 0.22),
        bgGlowA: b.accentA.withValues(alpha: 0.05),
        bgGlowB: b.accentB.withValues(alpha: 0.05),
        brightness: Brightness.light,
        textMain: const Color(0xFF17181D),
        textPrimary: const Color(0xFF1F2430),
        textSecondary: const Color(0xFF4A5160),
        textTertiary: const Color(0xFF6B7280),
        // 极简按钮：浅灰渐变底 + 黑色文字（避免黑底黑字看不清）
        gradientColors: [const Color(0xFFF4F5F7), const Color(0xFFE3E6EC)],
      );
    }
    // 末影紫固定深色：不参与白昼反转（替代原深色主题，深紫工作框+浅色文字）
    if (_themeId == EndThemeId.purple) return b;
    if (_bgMode == BgMode.light) {
      // 白昼玻璃：保留主题渐变，文字反转深色保证可读
      return EndThemeSpec(
        id: _themeId,
        label: '${b.label} · 白昼',
        accentA: b.accentA,
        accentB: b.accentB,
        btnText: const Color(0xFF1B1724),
        glowColor: b.accentA.withValues(alpha: 0.30),
        bgGlowA: b.accentA.withValues(alpha: 0.08),
        bgGlowB: b.accentB.withValues(alpha: 0.08),
        brightness: Brightness.light,
        textMain: const Color(0xFF23212E),
        textPrimary: const Color(0xFF1B1724),
        textSecondary: const Color(0xFF4A4560),
        textTertiary: const Color(0xFF7A768F),
        gradientColors: b.gradientColors,
      );
    }
    return b;
  }

  // ---------- 访问器 ----------
  EndThemeId get themeId => _themeId;
  UiStyle get uiStyle => _uiStyle;
  BgMode get bgMode => _bgMode;
  bool get animations => _animations;
  bool get dayParticles => _dayParticles;

  Color get accentA => spec.accentA;
  Color get accentB => spec.accentB;

  static EndThemeSpec of(BuildContext context) => instance.spec;

  // ---------- 持久化 ----------
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _themeId = _stringToId(prefs.getString(_kTheme) ?? 'blue');
    _uiStyle = _stringToStyle(prefs.getString(_kUiStyle) ?? 'glass');
    // 白昼单模式：忽略历史黑夜设置，炫酷黑（仅黑夜主题）不可再进入
    _bgMode = BgMode.light;
    if (_themeId == EndThemeId.black && !isIpStyle) {
      _themeId = EndThemeId.purple;
    }
    _animations = prefs.getBool(_kAnimations) ?? true;
    _dayParticles = prefs.getBool(_kDayParticles) ?? true;
    _composed = null;
    notifyListeners();
  }

  EndThemeId _stringToId(String s) => switch (s) {
        'blue' => EndThemeId.blue,
        'green' => EndThemeId.green,
        'prism' => EndThemeId.prism,
        'black' => EndThemeId.black,
        _ => EndThemeId.purple,
      };

  UiStyle _stringToStyle(String s) => switch (s) {
        'minimal' => UiStyle.minimal,
        'luotianyi' => UiStyle.luotianyi,
        'roco' => UiStyle.roco,
        'endfield' => UiStyle.endfield,
        _ => UiStyle.glass,
      };

  // ---------- 切换（带防抖 + 幂等）----------

  /// 切换色彩主题；300ms 内重复切换被忽略（防抖）
  Future<void> setTheme(EndThemeId id) async {
    if (id == _themeId) return;
    if (DateTime.now().difference(_lastThemeSet) < _switchCooldown) return;
    _lastThemeSet = DateTime.now();
    _themeId = id;
    _composed = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTheme, id.name);
  }

  /// 切换界面风格（一级主题菜单）；300ms 防抖
  Future<void> setUiStyle(UiStyle style) async {
    if (style == _uiStyle) return;
    if (DateTime.now().difference(_lastStyleSet) < _switchCooldown) return;
    _lastStyleSet = DateTime.now();
    _uiStyle = style;
    _composed = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUiStyle, style.name);
  }

  /// 切换背景基调（白昼单模式：任何调用均保持白昼，保留 API 兼容）
  Future<void> setBgMode(BgMode mode) async {
    if (mode == _bgMode) return;
    if (DateTime.now().difference(_lastBgSet) < _switchCooldown) return;
    _lastBgSet = DateTime.now();
    _bgMode = BgMode.light;
    _composed = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBgMode, BgMode.light.name);
  }

  Future<void> setAnimations(bool enabled) async {
    if (enabled == _animations) return;
    _animations = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAnimations, enabled);
  }

  Future<void> setDayParticles(bool enabled) async {
    if (enabled == _dayParticles) return;
    _dayParticles = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDayParticles, enabled);
  }
}
