import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 液态玻璃效果：只有「开 / 关」两档（v1.7.5 精简）
///
/// 开：主界面三大框 + 子页面卡片呈现高斯模糊磨砂玻璃质感，并启用触摸水纹动效
/// 关：省电纯色面板，关闭全部水纹/拖尾特效（动画帧开销最低）
class GlassIntensity extends ChangeNotifier {
  GlassIntensity._();
  static final GlassIntensity instance = GlassIntensity._();

  bool _enabled = true;

  /// 玻璃是否开启
  bool get enabled => _enabled;

  /// 兼容旧代码语义：关闭档
  bool get isOff => !_enabled;

  /// 兼容旧代码：0=关 / 1=开
  int get level => _enabled ? 1 : 0;

  /// 背景高斯模糊 sigma（关闭时为 0，完全不产生模糊开销）
  double get blur => _enabled ? 12.0 : 0.0;

  /// 触摸水纹 / 拖尾是否启用（跟随玻璃总开关）
  bool get touchRipple => _enabled;

  static const List<String> levelNames = ['关闭', '开启'];

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // 兼容旧版 0~4 档：>0 一律视为开启
      final legacy = prefs.getInt('endforge.glassIntensity');
      if (legacy != null) {
        _enabled = legacy > 0;
      } else {
        _enabled = prefs.getBool('endforge.glassEnabled') ?? true;
      }
    } catch (_) {
      _enabled = true;
    }
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('endforge.glassEnabled', value);
      // 清掉旧档位键，避免下次迁移覆盖
      await prefs.remove('endforge.glassIntensity');
    } catch (_) {}
  }

  /// 兼容旧调用（0=关，其它=开）
  Future<void> set(int level) => setEnabled(level > 0);
}
