import 'package:flutter/material.dart';

import '../../theme/end_theme.dart';
import '../../theme/motion.dart';
import '../../theme/theme_controller.dart';

/// 桌面端悬停状态容器：统一的 hover / 按下反馈，减少各页面重复样板
///
/// 动画只使用颜色与透明度（150ms easeOut），不做布局动画，避免列表内掉帧。
class Hoverable extends StatefulWidget {
  const Hoverable({
    super.key,
    required this.builder,
    this.onTap,
    this.onSecondaryTapDown,
    this.cursor = SystemMouseCursors.click,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget Function(BuildContext context, bool hovered, bool pressed) builder;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onSecondaryTapDown;
  final MouseCursor cursor;
  final HitTestBehavior behavior;

  @override
  State<Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<Hoverable> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null ? widget.cursor : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: widget.behavior,
        onTap: widget.onTap,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
        onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
        onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
        child: widget.builder(context, _hover, _pressed),
      ),
    );
  }
}

/// 桌面工具栏图标按钮：悬停高亮 + 按压缩放 + 工具提示
class DesktopIconButton extends StatefulWidget {
  const DesktopIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.size = 32,
    this.iconSize = 18,
    this.color,
    this.active = false,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color? color;
  final bool active;
  final bool enabled;

  @override
  State<DesktopIconButton> createState() => _DesktopIconButtonState();
}

class _DesktopIconButtonState extends State<DesktopIconButton> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final enabled = widget.enabled && widget.onPressed != null;
    final fg = !enabled
        ? EndColors.textTertiary.withValues(alpha: 0.5)
        : (widget.color ?? (widget.active ? spec.accentA : EndColors.textSecondary));
    final bg = widget.active
        ? spec.accentA.withValues(alpha: _hover ? 0.22 : 0.16)
        : (_hover && enabled ? Colors.white.withValues(alpha: EndTheme.instance.isLightSurface ? 0.55 : 0.10) : Colors.transparent);

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() {
          _hover = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? widget.onPressed : null,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          child: AnimatedScale(
            scale: _pressed ? 0.94 : 1.0,
            duration: EndMotion.press,
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: EndMotion.fast,
              curve: Curves.easeOut,
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(widget.icon, size: widget.iconSize, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// 列宽拖拽分隔条（悬停高亮 + 拖拽调整 + 双击复位）
class SplitHandle extends StatefulWidget {
  const SplitHandle({
    super.key,
    required this.onDrag,
    required this.onDragEnd,
    this.onDoubleTap,
    this.width = 8,
  });

  /// 水平拖拽增量（逻辑像素）
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;
  final VoidCallback? onDoubleTap;
  final double width;

  @override
  State<SplitHandle> createState() => _SplitHandleState();
}

class _SplitHandleState extends State<SplitHandle> {
  bool _hover = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final active = _hover || _dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
        onHorizontalDragEnd: (_) {
          setState(() => _dragging = false);
          widget.onDragEnd();
        },
        onHorizontalDragCancel: () {
          setState(() => _dragging = false);
          widget.onDragEnd();
        },
        onDoubleTap: widget.onDoubleTap,
        child: SizedBox(
          width: widget.width,
          child: Center(
            child: AnimatedContainer(
              duration: EndMotion.fast,
              curve: Curves.easeOut,
              width: active ? 3 : 2,
              height: active ? 56 : 28,
              decoration: BoxDecoration(
                color: active ? spec.accentA : EndColors.borderInner,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}