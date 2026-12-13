import 'package:flutter/material.dart';

import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';
import '../theme/motion.dart';
import 'ripple_overlay.dart';

/// 思考强度（对应 temperature 0~2.0）
/// 6 段磁吸：0.0 / 0.5 / 0.7 / 1.0 / 1.5 / 2.0
/// 纯 Flutter 自绘，不依赖 Material Slider，安卓 12 稳定显示
class ThinkingBar extends StatefulWidget {
  const ThinkingBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.compact = false,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final bool enabled;

  /// 紧凑模式（对话页底部用）：无档位文字，只有轨道
  final bool compact;

  @override
  State<ThinkingBar> createState() => ThinkingBarState();
}

class ThinkingBarState extends State<ThinkingBar> {
  static const List<double> stops = [0.0, 0.5, 0.7, 1.0, 1.5, 2.0];
  static const List<String> stopLabels = ['0.0', '0.5', '0.7', '1.0', '1.5', '2.0'];

  double? _drag;
  bool _dragging = false;

  double get _shown => _drag ?? widget.value;

  int get _index {
    var best = 0;
    var dist = double.infinity;
    for (var i = 0; i < stops.length; i++) {
      final d = (stops[i] - _shown).abs();
      if (d < dist) {
        dist = d;
        best = i;
      }
    }
    return best;
  }

  String get _label {
    switch (_index) {
      case 0:
        return '零思考';
      case 1:
        return '浅思考';
      case 2:
        return '均衡';
      case 3:
        return '深思考';
      case 4:
        return '深度推理';
      default:
        return '极限推理';
    }
  }

  void _commit(double v) {
    if (!widget.enabled) return;
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final hot = EndColors.accentStrong;      // 填充起点（浅色表面自动压暗）
    final hot2 = EndColors.accentStrongB;    // 填充终点
    final idx = _index;
    final fillRatio = idx / (stops.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.compact)
          Row(
            children: [
              Icon(Icons.psychology_alt_outlined, size: 14, color: spec.accentB),
              const SizedBox(width: 5),
              Flexible(
                child: Text('思考强度',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12, color: EndColors.textSecondary, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: AnimatedSwitcher(
                duration: EndMotion.fast,
                child: Text(
                  '${stopLabels[idx]} · $_label',
                  key: ValueKey(idx),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11.5, color: hot, fontWeight: FontWeight.w700),
                ),
              ),
              ),
            ],
          ),
        if (!widget.compact) const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            const knob = 22.0;
            final width = box.maxWidth;
            final trackW = (width - knob).clamp(0.0, double.infinity);
            final x = fillRatio.clamp(0.0, 1.0) * trackW;

            double valueAt(double dx) {
              if (trackW <= 0) return stops.first;
              final r = ((dx - knob / 2) / trackW).clamp(0.0, 1.0);
              final i = (r * (stops.length - 1)).round().clamp(0, stops.length - 1);
              return stops[i];
            }

            return SizedBox(
              height: widget.compact ? 30 : 34,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: widget.enabled
                    ? (d) {
                        LiquidFx.waveAt(context, rings: 2);
                        _commit(valueAt(d.localPosition.dx));
                      }
                    : null,
                onHorizontalDragStart: widget.enabled
                    ? (_) => setState(() {
                          _dragging = true;
                          _drag = widget.value;
                        })
                    : null,
                onHorizontalDragUpdate: widget.enabled
                    ? (d) => setState(() => _drag = valueAt(d.localPosition.dx))
                    : null,
                onHorizontalDragEnd: widget.enabled
                    ? (_) {
                        final v = _drag ?? widget.value;
                        setState(() {
                          _dragging = false;
                          _drag = null;
                        });
                        _commit(v);
                      }
                    : null,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    // 底槽
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: knob / 2),
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: hot.withValues(alpha: 0.13),
                          border: Border.all(color: hot.withValues(alpha: 0.22)),
                        ),
                      ),
                    ),
                    // 进度填充
                    Positioned(
                      left: knob / 2,
                      child: AnimatedContainer(
                        duration: _dragging ? Duration.zero : EndMotion.fast,
                        curve: Curves.easeOutCubic,
                        width: x.clamp(0.0, trackW),
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: LinearGradient(colors: [hot, hot2]),
                          boxShadow: [
                            BoxShadow(color: hot.withValues(alpha: 0.55), blurRadius: 8),
                          ],
                        ),
                      ),
                    ),
                    // 档位刻度
                    for (var i = 0; i < stops.length; i++)
                      Positioned(
                        left: knob / 2 + (i / (stops.length - 1)) * trackW - 1.5,
                        child: Container(
                          width: 3,
                          height: 12,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(1.5),
                            color: i <= idx
                                ? Colors.white.withValues(alpha: 0.9)
                                : hot.withValues(alpha: 0.30),
                          ),
                        ),
                      ),
                    // 圆钮
                    AnimatedPositioned(
                      duration: _dragging ? Duration.zero : EndMotion.fast,
                      curve: Curves.easeOutCubic,
                      left: x,
                      top: (widget.compact ? 30 : 34) / 2 - knob / 2,
                      child: Container(
                        width: knob,
                        height: knob,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                                color: hot.withValues(alpha: 0.55),
                                blurRadius: 10,
                                spreadRadius: 1),
                          ],
                        ),
                        child: Center(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: [hot, hot2])),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (widget.compact)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Text('思考 ${stopLabels[idx]}',
                    style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary)),
                const Spacer(),
                Text(_label,
                    style: TextStyle(
                        fontSize: 10.5, color: hot, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
      ],
    );
  }
}
