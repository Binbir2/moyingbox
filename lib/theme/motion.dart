import 'package:flutter/material.dart';

/// 全局动画时长与曲线常量：统一节奏，杜绝各页面数值混乱导致的卡顿/突兀
class EndMotion {
  EndMotion._();

  /// 按钮按压缩放反馈（短促）
  static const press = Duration(milliseconds: 120);

  /// 组件级过渡（卡片/开关/抽屉内元素）
  static const fast = Duration(milliseconds: 180);

  /// 标准过渡（主题切换/面板展开收起）
  static const standard = Duration(milliseconds: 220);

  /// 页面级过渡（淡入淡出）
  static const page = Duration(milliseconds: 300);

  /// 页面反向过渡
  static const pageReverse = Duration(milliseconds: 220);

  /// 消息入场
  static const messageIn = Duration(milliseconds: 320);

  /// 统一缓动曲线
  static const curve = Curves.easeOut;

  static const curveCubic = Curves.easeOutCubic;

  /// 点击防抖冷却（杜绝连点风暴）
  static const tapCooldown = Duration(milliseconds: 350);
}

/// 点击防抖工具：返回包装后的回调，350ms 内重复点击被忽略
typedef TapCallback = void Function();

TapCallback? debouncedTap(TapCallback? onTap, {Duration? cooldown}) {
  if (onTap == null) return null;
  final cd = cooldown ?? EndMotion.tapCooldown;
  DateTime? last;
  return () {
    final now = DateTime.now();
    if (last != null && now.difference(last!) < cd) return;
    last = now;
    onTap();
  };
}
