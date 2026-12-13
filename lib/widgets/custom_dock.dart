import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/conversation.dart';
import '../services/system_monitor.dart';
import '../theme/end_theme.dart';
import '../theme/motion.dart';
import '../theme/theme_controller.dart';

/// 控件类型：none 不显示 / device 设备运行情况 / ai AI运行情况（单选）
enum DockMode { none, device, ai }

DockMode _modeFromString(String? s) {
  switch (s) {
    case 'device':
      return DockMode.device;
    case 'ai':
      return DockMode.ai;
    default:
      return DockMode.none;
  }
}

/// ===== 共享设置存储 =====
class DockSettings {
  DockMode mode;
  bool floating;
  Offset pos;

  DockSettings({
    this.mode = DockMode.none,
    this.floating = false,
    this.pos = const Offset(24, 120),
  });

  bool get hasContent => mode != DockMode.none;
}

class DockShared {
  static final ValueNotifier<bool> floating = ValueNotifier<bool>(false);
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static Future<DockSettings> load() async {
    final p = await SharedPreferences.getInstance();
    var mode = _modeFromString(p.getString('dock_mode'));
    // 兼容旧版本：旧版用 dock_perf / dock_status 多选
    if (mode == DockMode.none) {
      if (p.getBool('dock_perf') == true) {
        mode = DockMode.device;
      } else if (p.getBool('dock_status') == true) {
        mode = DockMode.ai;
      }
    }
    return DockSettings(
      mode: mode,
      floating: p.getBool('dock_floating') ?? false,
      pos: Offset(p.getDouble('dock_fx') ?? 24, p.getDouble('dock_fy') ?? 120),
    );
  }

  static Future<void> save(DockSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
        'dock_mode', s.mode == DockMode.device ? 'device' : (s.mode == DockMode.ai ? 'ai' : 'none'));
    await p.setBool('dock_floating', s.floating);
    await p.setDouble('dock_fx', s.pos.dx);
    await p.setDouble('dock_fy', s.pos.dy);
    // 清理旧版图片/组合相关键
    await p.remove('dock_perf');
    await p.remove('dock_status');
    await p.remove('dock_image');
    await p.remove('dock_image_path');
    await p.remove('dock_opacity');
    floating.value = s.floating;
    version.value++;
  }
}

/// ===== 三点菜单 =====
Future<void> showDockMenu(BuildContext context, DockSettings s) async {
  final spec = EndTheme.of(context);
  Widget tile(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: EndColors.glassInput,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: spec.accentA),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(fontSize: 13.5, color: EndColors.textPrimary)),
          ],
        ),
      ),
    );
  }

  await showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 280),
      reverseDuration: Duration(milliseconds: 220),
    ),
    builder: (ctx) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: EndColors.glassCard,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            tile(Icons.tune_rounded, '编辑自定义控件', () {
              Navigator.pop(ctx);
              showDockEditor(context, s);
            }),
            tile(s.floating ? Icons.push_pin_outlined : Icons.open_with_rounded,
                s.floating ? '切换为固定右上角' : '切换为自由悬浮', () {
              Navigator.pop(ctx);
              s.floating = !s.floating;
              DockShared.save(s);
            }),
            tile(Icons.restart_alt_rounded, '重置控件设置', () {
              Navigator.pop(ctx);
              DockShared.save(DockSettings());
            }),
          ],
        ),
      );
    },
  );
}

/// 编辑弹窗：单选（设备运行情况 / AI运行情况 / 关闭）
Future<void> showDockEditor(BuildContext context, DockSettings s) async {
  final spec = EndTheme.of(context);
  Widget option(IconData icon, String label, String hint, DockMode value,
      DockMode group, ValueChanged<DockMode> onPick) {
    final selected = value == group;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onPick(selected ? DockMode.none : value),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: selected ? spec.accentA.withValues(alpha: 0.14) : EndColors.glassInput,
          border: Border.all(color: selected ? spec.accentA : EndColors.borderInner, width: selected ? 1.3 : 1),
        ),
        child: Row(
          children: [
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                size: 18, color: selected ? spec.accentA : EndColors.textTertiary),
            const SizedBox(width: 10),
            Icon(icon, size: 18, color: spec.accentB),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: EndColors.textPrimary)),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(hint, style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  var editing = s.mode;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDlg) {
          return AlertDialog(
            backgroundColor: EndColors.overlayBase,
            title: Text('编辑自定义控件', style: TextStyle(color: EndColors.textPrimary)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  option(Icons.speed_rounded, '设备运行情况', '内存占用、设备温度、CPU/GPU 占用率',
                      DockMode.device, editing, (m) => setDlg(() => editing = m)),
                  option(Icons.psychology_rounded, 'AI运行情况', 'Token 消耗、上下文容量占用、缓存命中率',
                      DockMode.ai, editing, (m) => setDlg(() => editing = m)),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  s.mode = editing;
                  DockShared.save(s);
                  Navigator.pop(ctx);
                },
                child: Text('完成', style: TextStyle(color: spec.accentA, fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      );
    },
  );
}

/// ===== 固定模式卡片（右侧面板顶部） =====
class CustomDockCard extends StatefulWidget {
  const CustomDockCard({super.key, required this.conversation});

  final Conversation? conversation;

  @override
  State<CustomDockCard> createState() => _CustomDockCardState();
}

class _CustomDockCardState extends State<CustomDockCard> {
  DockSettings? _s;
  Timer? _timer;
  ({double cpu, double ram, int usedMb, int totalMb, double gpu, double tempC})? _perf;

  @override
  void initState() {
    super.initState();
    _load();
    DockShared.version.addListener(_onVersion);
  }

  @override
  void dispose() {
    DockShared.version.removeListener(_onVersion);
    _timer?.cancel();
    super.dispose();
  }

  void _onVersion() {
    if (mounted) {
      _load();
      setState(() {});
    }
  }

  Future<void> _load() async {
    final s = await DockShared.load();
    if (!mounted) return;
    _s = s;
    _startSampling(s);
    setState(() {});
  }

  void _startSampling(DockSettings s) {
    _timer?.cancel();
    // 仅设备模式需要采样，且降频到 2s，降低后台占用
    if (s.mode != DockMode.device) return;
    _timer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final v = await SystemMonitor.instance.sample();
      if (mounted) setState(() => _perf = v);
    });
    SystemMonitor.instance.sample().then((v) {
      if (mounted) setState(() => _perf = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null || s.floating) {
      return const SizedBox.shrink();
    }
    final spec = EndTheme.of(context);
    final hasContent = s.mode != DockMode.none;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: EndColors.glassCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.3)),
        boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 12, spreadRadius: -6)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                s.mode == DockMode.device
                    ? Icons.speed_rounded
                    : (s.mode == DockMode.ai ? Icons.psychology_rounded : Icons.dashboard_customize_rounded),
                size: 14,
                color: spec.accentA,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  hasContent ? (s.mode == DockMode.device ? '设备运行情况' : 'AI运行情况') : '自定义控件',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: EndColors.textPrimary),
                ),
              ),
              const Spacer(),
              // 未选择时的引导入口 + 常驻更多菜单
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showDockMenu(context, s),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!hasContent) ...[
                        Text('选择',
                            style: TextStyle(fontSize: 11, color: spec.accentA, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 2),
                      ],
                      Icon(Icons.more_vert_rounded, size: 17, color: EndColors.textSecondary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasContent)
            // 空状态：始终可见，引导用户打开选择抽屉
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showDockEditor(context, s),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: EndColors.glassInput.withValues(alpha: 0.4),
                  border: Border.all(color: EndColors.borderInner),
                ),
                child: Column(
                  children: [
                    Icon(Icons.add_circle_outline_rounded, size: 24, color: spec.accentA),
                    const SizedBox(height: 4),
                    Text('选择监控项：设备运行情况 或 AI运行情况',
                        style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary)),
                  ],
                ),
              ),
            )
          else
            AnimatedSwitcher(
              duration: EndMotion.fast,
              child: s.mode == DockMode.device
                  ? _PerfBox(perf: _perf, spec: spec, key: const ValueKey('dock-device'))
                  : _AiBox(conv: widget.conversation, spec: spec, key: const ValueKey('dock-ai')),
            ),
        ],
      ),
    );
  }
}

/// 设备运行情况：CPU / GPU / 温度 / 内存
class _PerfBox extends StatelessWidget {
  const _PerfBox({super.key, required this.perf, required this.spec});

  final ({double cpu, double ram, int usedMb, int totalMb, double gpu, double tempC})? perf;
  final EndThemeSpec spec;

  @override
  Widget build(BuildContext context) {
    final v = perf;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: EndColors.glassInput.withValues(alpha: 0.55),
        border: Border.all(color: EndColors.borderInner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bar(spec, 'CPU', v?.cpu ?? -1,
              detail: v == null ? '' : (v.cpu < 0 ? '系统限制' : '${v.cpu.toStringAsFixed(0)}%')),
          const SizedBox(height: 4),
          _bar(spec, 'GPU', v?.gpu ?? -1,
              detail: v == null ? '' : (v.gpu < 0 ? '不支持' : '${v.gpu.toStringAsFixed(0)}%')),
          const SizedBox(height: 4),
          _bar(spec, '内存', v?.ram ?? 0,
              detail: v == null ? '' : '${v.usedMb} / ${v.totalMb} MB'),
          const SizedBox(height: 4),
          Row(
            children: [
              SizedBox(
                  width: 34,
                  child: Text('温度', style: TextStyle(fontSize: 10, color: EndColors.textSecondary))),
              const Spacer(),
              Icon(Icons.thermostat_rounded, size: 11, color: spec.accentB),
              const SizedBox(width: 4),
              Text(
                v == null || v.tempC < 0 ? '不可用' : '${v.tempC.toStringAsFixed(1)}°C',
                style: TextStyle(fontSize: 9.5, color: EndColors.textTertiary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(EndThemeSpec spec, String label, double pct, {String detail = ''}) {
    final available = pct >= 0;
    final color = !available
        ? EndColors.textTertiary
        : pct > 80
            ? EndColors.error
            : pct > 60
                ? spec.accentB
                : spec.accentA;
    return Row(
      children: [
        SizedBox(width: 34, child: Text(label, style: TextStyle(fontSize: 10, color: EndColors.textSecondary))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: available ? (pct / 100).clamp(0.0, 1.0) : 0.0,
              minHeight: 4,
              backgroundColor: EndColors.glassInput,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 64,
          child: Text(detail,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 9.5, color: EndColors.textTertiary)),
        ),
      ],
    );
  }
}

/// AI 运行情况：Token 消耗 / 上下文容量占用 / 缓存命中率
class _AiBox extends StatelessWidget {
  const _AiBox({super.key, required this.conv, required this.spec});

  final Conversation? conv;
  final EndThemeSpec spec;

  /// 云端模型默认上下文窗口（token）；本地模型较小
  int get _contextWindow {
    final src = conv?.modelSource ?? 'cloud';
    return src == 'local' ? 8192 : 64000;
  }

  @override
  Widget build(BuildContext context) {
    final c = conv;
    final tokens = c?.totalTokens ?? 0;
    final ctxTokens = c?.contextTokens ?? 0;
    final usage = c?.contextUsage(_contextWindow) ?? 0;
    final cacheRate = c?.cacheHitRate ?? -1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: EndColors.glassInput.withValues(alpha: 0.55),
        border: Border.all(color: EndColors.borderInner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row('Token 消耗', tokens.toString()),
          const SizedBox(height: 6),
          Text('上下文容量', style: TextStyle(fontSize: 10, color: EndColors.textSecondary)),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (usage / 100).clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: EndColors.glassInput,
              valueColor: AlwaysStoppedAnimation(
                usage > 80 ? EndColors.error : (usage > 60 ? spec.accentB : spec.accentA),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Text('$ctxTokens / 约 $_contextWindow',
                  style: TextStyle(fontSize: 9.5, color: EndColors.textTertiary)),
              const Spacer(),
              Text('${usage.toStringAsFixed(1)}%',
                  style: TextStyle(fontSize: 9.5, color: EndColors.textTertiary)),
            ],
          ),
          const SizedBox(height: 6),
          _row('缓存命中率', cacheRate < 0 ? '接口未返回' : '${cacheRate.toStringAsFixed(1)}%'),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Row(
      children: [
        Text(label, style: TextStyle(fontSize: 10, color: EndColors.textSecondary)),
        const Spacer(),
        Text(value, style: TextStyle(fontSize: 10.5, color: spec.accentB, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// ===== 悬浮模式（Stack 顶层；仅响应自身区域，不拦截下方） =====
class CustomDockFloating extends StatefulWidget {
  const CustomDockFloating({super.key, required this.conversation});

  final Conversation? conversation;

  @override
  State<CustomDockFloating> createState() => _CustomDockFloatingState();
}

class _CustomDockFloatingState extends State<CustomDockFloating> {
  DockSettings? _s;

  @override
  void initState() {
    super.initState();
    _load();
    DockShared.version.addListener(_onVersion);
  }

  @override
  void dispose() {
    DockShared.version.removeListener(_onVersion);
    super.dispose();
  }

  void _onVersion() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final s = await DockShared.load();
    if (!mounted) return;
    setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null || !s.floating || s.mode == DockMode.none) return const SizedBox.shrink();
    final spec = EndTheme.of(context);
    return Positioned(
      right: s.pos.dx,
      top: MediaQuery.of(context).padding.top + s.pos.dy,
      width: 44,
      height: 44,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) {
          setState(() {
            s.pos = Offset(
              (s.pos.dx - d.delta.dx).clamp(0.0, 600.0),
              (s.pos.dy + d.delta.dy).clamp(0.0, 800.0),
            );
          });
          DockShared.save(s);
        },
        onPanEnd: (_) => DockShared.save(s),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showDockMenu(context, s),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: spec.gradient,
              boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 12)],
            ),
            child: Icon(
                s.mode == DockMode.device ? Icons.speed_rounded : Icons.psychology_rounded,
                color: spec.btnText, size: 22),
          ),
        ),
      ),
    );
  }
}
