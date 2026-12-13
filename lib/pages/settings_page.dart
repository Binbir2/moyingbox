import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/api_config.dart';
import '../services/deepseek_service.dart';
import '../services/local_model_service.dart';
import '../services/profile_service.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import '../theme/glass_intensity.dart';
import '../theme/theme_controller.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/starfield_background.dart';
import 'onboarding_page.dart';

/// 当前应用版本（与 pubspec 保持一致）
const String appVersion = '1.7.5';

/// 设置内容（API 管理 + 主题选择 + 动画开关 + 液态玻璃强度 + 用量统计 + 版本/教程）
/// 可被 SettingsPage 全页复用，也可被工作台 SettingsDialog 复用
class SettingsBody extends StatefulWidget {
  const SettingsBody({super.key});

  @override
  State<SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<SettingsBody> {
  final _storage = StorageService.instance;
  final _theme = EndTheme.instance;
  final Map<String, String> _testResults = {};

  /// 可见色彩主题：白昼单模式下仅四色可选（炫酷黑已随黑夜模式一并取消）
  List<EndThemeSpec> get _visibleSpecs =>
      EndTheme.specs.where((s) => s.id != EndThemeId.black).toList();

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final spec = _theme.spec;
    final configs = List<ApiConfig>.from(_storage.apiConfigs);

    return AnimatedBuilder(
      animation: _theme,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ===== 主题选择（毛玻璃四色调）=====
            GradientTitle('界面主题', size: 16),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final s in _visibleSpecs) ...[
                  Expanded(child: _themeTile(s)),
                  if (s != _visibleSpecs.last) const SizedBox(width: 10),
                ],
              ],
            ),
            const SizedBox(height: 16),
            // ===== 显示效果 =====
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: EndColors.glassInput,
                border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
              ),
              child: Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  value: _theme.dayParticles,
                  onChanged: (v) => _theme.setDayParticles(v),
                  activeTrackColor: spec.accentA,
                  dense: true,
                  title: Text('显示背景粒子',
                      style: TextStyle(fontSize: 13, color: EndColors.textPrimary)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // ===== 动画开关 =====
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: EndColors.glassInput,
                border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
              ),
              child: Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  value: _theme.animations,
                  onChanged: (v) => _theme.setAnimations(v),
                  activeTrackColor: spec.accentA,
                  title: Text('界面动画效果', style: TextStyle(fontSize: 14, color: EndColors.textPrimary)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // ===== 液态玻璃效果（开 / 关）=====
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: EndColors.glassInput,
                border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Icon(Icons.water_drop_outlined, size: 16, color: spec.accentB),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('液态玻璃效果',
                            style: TextStyle(
                                fontSize: 14,
                                color: EndColors.textPrimary,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          GlassIntensity.instance.enabled
                              ? '已开启：高斯模糊磨砂 + 滑动水滴拖尾 + 按钮水波'
                              : '已关闭：纯色面板，最省电，动画开销最低',
                          style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: GlassIntensity.instance.enabled,
                    activeTrackColor: spec.accentA,
                    onChanged: (v) => setState(() => GlassIntensity.instance.setEnabled(v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ===== API 管理 =====
            Row(
              children: [
                GradientTitle('API 管理', size: 16),
                const SizedBox(width: 6),
                const Spacer(),
                Flexible(
                  child: GestureDetector(
                  onTap: _openPlatform,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: spec.gradient,
                      boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 10)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.open_in_new_rounded, size: 13, color: spec.btnText),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text('前往 DeepSeek 平台查余额/充值',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: spec.btnText, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('密钥仅保存在本机；账户余额请到 DeepSeek 开放平台查询',
                style: TextStyle(fontSize: 12, color: EndColors.textTertiary)),
            const SizedBox(height: 10),
            // API 列表
            ...configs.map((c) => _apiTile(c, spec)),
            const SizedBox(height: 12),
            GlowButton(
              label: '添加 API',
              icon: Icons.add_rounded,
              height: 40,
              onPressed: _addApi,
            ),
            const SizedBox(height: 22),
            // ===== 本地模型管理 =====
            const _LocalModelSection(),
            const SizedBox(height: 22),
            // ===== 用量与费用 =====
            GradientTitle('用量与费用', size: 16),
            const SizedBox(height: 4),
            Text('以下为本机累计用量（按实际 API 响应计费统计）；账户真实余额请到对应平台查询',
                style: TextStyle(fontSize: 12, color: EndColors.textTertiary)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                StatBadge(
                  icon: Icons.data_usage_rounded,
                  label: '累计Token',
                  value: '${_storage.globalPromptTokens + _storage.globalCompletionTokens}',
                ),
                StatBadge(
                  icon: Icons.paid_rounded,
                  label: '累计花费',
                  value: '¥${_storage.globalCost.toStringAsFixed(4)}',
                ),
              ],
            ),
            const SizedBox(height: 12),
            _priceCard(spec),
            const SizedBox(height: 14),
            // ===== 账户备份（.ebox 导出/导入）=====
            GradientTitle('账户备份', size: 16),
            const SizedBox(height: 10),
            Text('导出后可在其他设备导入，迁移 API 密钥、全部对话与自定义模板；不含 GGUF 模型文件',
                style: TextStyle(fontSize: 11, color: EndColors.textTertiary, height: 1.5)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: GlowButton(
                    label: '导出备份',
                    icon: Icons.backup_rounded,
                    height: 40,
                    primary: false,
                    onPressed: _exportProfile,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GlowButton(
                    label: '导入备份',
                    icon: Icons.restore_rounded,
                    height: 40,
                    primary: false,
                    onPressed: _importProfile,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // ===== 教程与版本 =====
            Row(
              children: [
                Expanded(
                  child: GlowButton(
                    label: '教程指引',
                    icon: Icons.school_rounded,
                    height: 40,
                    primary: false,
                    onPressed: () => Navigator.push(context, fadeRoute(const OnboardingPage())),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GlowButton(
                    label: '前往平台查余额',
                    icon: Icons.open_in_new_rounded,
                    height: 40,
                    primary: false,
                    onPressed: _openPlatform,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Center(
              child: Text(
                '末影box v$appVersion',
                style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary),
              ),
            ),
          ],
        );
      },
    );
  }

  // ===== 官方定价说明卡 =====
  Widget _priceCard(EndThemeSpec spec) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: EndColors.glassInput,
        border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('模型官方定价（元 / 百万 token，随平台调整，可在编辑 API 时修改）',
              style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
          const SizedBox(height: 8),
          for (final p in modelPresets)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 7, height: 7, margin: const EdgeInsets.only(top: 5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.provider == 'qwen'
                          ? const Color(0xFF47D6CC)
                          : (p.provider == 'zhipu' ? const Color(0xFF4B8BFF) : const Color(0xFF9D8FFF)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${p.displayName}：输入 ¥${_fmtPrice(p.inPrice)} / 输出 ¥${_fmtPrice(p.outPrice)}${p.note.contains('免费') ? '（新用户含免费额度）' : ''}',
                      style: TextStyle(fontSize: 11.5, color: EndColors.textSecondary, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _fmtPrice(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  // ===== 主题色块（图1样式：渐变卡片 + 选中描边）=====
  Widget _themeTile(EndThemeSpec s) {
    final active = _theme.spec.id == s.id;
    return GestureDetector(
      onTap: () => _theme.setTheme(s.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: s.gradient,
          border: Border.all(
            color: active
                ? (EndTheme.instance.isLightSurface
                    ? Color.lerp(s.accentA, Colors.black, 0.35)!
                    : Colors.white)
                : Colors.white.withValues(alpha: 0.18),
            width: active ? 2.5 : 1,
          ),
          boxShadow: active ? [BoxShadow(color: s.glowColor, blurRadius: 18, spreadRadius: 1)] : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: s.btnText,
                fontWeight: FontWeight.w700,
                shadows: const [Shadow(color: Colors.black26, blurRadius: 4)],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? s.btnText : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===== API 卡片 =====
  Widget _apiTile(ApiConfig c, EndThemeSpec spec) {
    final selected = c.id == _storage.selectedApiId;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: selected ? spec.accentA.withValues(alpha: 0.1) : EndColors.glassInput,
        border: Border.all(
          color: selected ? spec.accentA : EndColors.borderInner,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _storage.selectApi(c.id).then((_) => setState(() {})),
            child: Container(
              width: 18, height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? spec.accentA : EndColors.textTertiary, width: 1.6),
                color: selected ? spec.accentA.withValues(alpha: 0.35) : Colors.transparent,
              ),
              child: selected ? const Icon(Icons.check, size: 12, color: Colors.white) : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: TextStyle(fontSize: 14, color: EndColors.textPrimary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  '${switch (c.provider) { 'qwen' => '千问', 'zhipu' => '智谱', _ => 'DeepSeek' }} · ${c.model} · ${c.apiKey.isEmpty ? '未填 Key' : '已填 Key'}',
                  style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary),
                ),
                if (_testResults[c.id] != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _testResults[c.id]!,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: _testResults[c.id]!.startsWith('连接成功') ? EndColors.success : EndColors.error,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: () => _testApi(c),
            icon: Icon(Icons.bolt_rounded, size: 17, color: EndColors.textSecondary),
            tooltip: '测试连接',
          ),
          IconButton(
            onPressed: () => _editApi(c),
            icon: Icon(Icons.edit_rounded, size: 17, color: EndColors.textSecondary),
            tooltip: '编辑',
          ),
          if (_storage.apiConfigs.length > 1)
            IconButton(
              onPressed: () => _deleteApi(c),
              icon: const Icon(Icons.delete_outline_rounded, size: 17, color: EndColors.error),
              tooltip: '删除',
            ),
        ],
      ),
    );
  }

  // ===== 操作 =====
  Future<void> _testApi(ApiConfig c) async {
    if (c.apiKey.isEmpty) {
      setState(() => _testResults[c.id] = '未填写 Key，无法测试');
      return;
    }
    setState(() => _testResults[c.id] = '测试中…');
    final msg = await DeepSeekService.instance.testConnection(c);
    if (mounted) setState(() => _testResults[c.id] = msg);
  }

  /// 导出账户备份为 .ebox 文件
  Future<void> _exportProfile() async {
    try {
      // v1.7.2：导出前弹对话框——可选密码 + 是否包含所有对话
      final result = await showDialog<({String password, bool includeConv})>(
        context: context,
        builder: (_) => const _ExportDialog(),
      );
      if (result == null) return;
      final path = await ProfileService.instance.exportProfile(
        password: result.password.isEmpty ? null : result.password,
        includeConversations: result.includeConv,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('备份已生成：${path.split('/').last}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
      }
    }
  }

  /// 从 .ebox 文件导入账户（按 id 去重合并）；加密备份需输入密码
  Future<void> _importProfile() async {
    try {
      // 第一次调用：选文件，如果加密会抛密码异常
      try {
        final result = await ProfileService.instance.importProfile();
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('导入完成：新增 ${result.apis} 个 API、${result.conversations} 条对话、${result.templates} 个模板')),
          );
        }
      } catch (e) {
        // 加密文件需要密码——弹密码框重试
        if (e.toString().contains('密码') || e.toString().contains('encrypted')) {
          if (!mounted) return;
          final pwd = await showDialog<String>(
            context: context,
            builder: (_) => const _PasswordDialog(),
          );
          if (pwd == null) return;
          final result = await ProfileService.instance.importProfile(password: pwd);
          if (mounted) {
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('导入完成：新增 ${result.apis} 个 API、${result.conversations} 条对话、${result.templates} 个模板')),
            );
          }
        } else {
          rethrow;
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入失败：$e')));
      }
    }
  }

  void _openPlatform() {
    // 按当前选中的 API 提供商跳转对应平台
    final api = _storage.selectedApi;
    final url = switch (api?.provider) {
      'qwen' => 'https://bailian.console.aliyun.com/',
      'zhipu' => 'https://open.bigmodel.cn/',
      _ => 'https://platform.deepseek.com/api_keys',
    };
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _addApi() async {
    final created = await showDialog<ApiConfig>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ApiEditDialog(),
    );
    if (created != null) {
      await _storage.addApi(created);
      if (mounted) setState(() {});
    }
  }

  Future<void> _editApi(ApiConfig c) async {
    final updated = await showDialog<ApiConfig>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ApiEditDialog(initial: c),
    );
    if (updated != null) {
      await _storage.updateApi(updated);
      if (mounted) setState(() {});
    }
  }

  Future<void> _deleteApi(ApiConfig c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('删除该 API？'),
        content: Text('将删除「${c.name}」的本地配置。', style: EndText.bodySecondary),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('删除', style: TextStyle(color: EndColors.error)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _storage.removeApi(c.id);
      if (mounted) setState(() {});
    }
  }
}

/// 本地模型管理区（方案B：按需下载，不打包进 APK）
/// 支持：下载（断点续传）/ 加载 / 卸载 / 删除 / 上下文窗口调节 / 内存检测提示
class _LocalModelSection extends StatefulWidget {
  const _LocalModelSection();

  @override
  State<_LocalModelSection> createState() => _LocalModelSectionState();
}

class _LocalModelSectionState extends State<_LocalModelSection> {
  final _local = LocalModelService.instance;
  bool _loading = false;
  bool _importing = false;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GradientTitle('本地模型（离线）', size: 16),
            const Spacer(),
            ValueListenableBuilder<bool>(
              valueListenable: _local.enabled,
              builder: (context, en, _) => Row(
                children: [
                  Text(en ? '已启用' : '已关闭',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: en ? EndColors.accentStrong : EndColors.textTertiary)),
                  const SizedBox(width: 6),
                  Switch(
                    value: en,
                    activeThumbColor: spec.accentA,
                    onChanged: (v) async {
                      await _local.setEnabled(v);
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('下载后完全离线推理，不消耗 Token、无扣费；也支持导入本地 .gguf 模型文件',
            style: TextStyle(fontSize: 12, color: EndColors.textTertiary)),
        const SizedBox(height: 10),
        ValueListenableBuilder<bool>(
          valueListenable: _local.enabled,
          builder: (context, en, _) {
            if (!en) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: EndColors.glassInput,
                  border: Border.all(color: EndColors.borderInner),
                ),
                child: Text('本地模型已关闭：可稍后在上方重新启用；未加载的模型不会占用内存',
                    style: TextStyle(fontSize: 12, color: EndColors.textSecondary)),
              );
            }
            return ValueListenableBuilder<Map<String, LocalModelStatus>>(
              valueListenable: _local.status,
              builder: (context, statusMap, _) {
                final models = _local.allModels;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final info in models)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _modelTile(context, spec, info, statusMap[info.id] ?? LocalModelStatus.notDownloaded),
                      ),
                  ],
                );
              },
            );
          },
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: GlowButton(
                label: '导入 .gguf 模型文件',
                icon: Icons.file_open_rounded,
                height: 38,
                primary: false,
                loading: _importing,
                onPressed: _importing ? null : _import,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlowButton(
                label: '刷新状态',
                icon: Icons.refresh_rounded,
                height: 38,
                primary: false,
                onPressed: () async {
                  await _local.refreshStatus();
                  if (mounted) setState(() {});
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _contextSlider(spec),
        const SizedBox(height: 8),
        _memoryHint(spec),
      ],
    );
  }

  Widget _modelTile(BuildContext context, EndThemeSpec spec, LocalModelInfo info, LocalModelStatus st) {
    final progress = _local.downloadProgress[info.id] ?? 0.0;
    final downloading = st == LocalModelStatus.downloading;
    final loaded = st == LocalModelStatus.loaded;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: EndColors.glassInput,
        border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.smartphone_rounded, size: 18, color: spec.accentB),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${info.name}（${info.quant}）',
                        style: TextStyle(fontSize: 13.5, color: EndColors.textPrimary, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        info.sourceLabel,
                        info.paramsLabel.isNotEmpty ? '参数量 ${info.paramsLabel}' : null,
                        '约 ${(info.sizeMB / 1024).toStringAsFixed(1)}GB',
                        _statusLabel(st),
                      ].whereType<String>().join(' · '),
                      style: TextStyle(fontSize: 11, color: EndColors.textTertiary),
                    ),
                  ],
                ),
              ),
              _statusDot(st, spec),
            ],
          ),
          if (downloading) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: EndColors.glassCard,
                valueColor: AlwaysStoppedAnimation<Color>(spec.accentA),
              ),
            ),
            const SizedBox(height: 4),
            Text('下载中 ${(progress * 100).toStringAsFixed(1)}% · 可暂停后从断点续传',
                style: TextStyle(fontSize: 10.5, color: EndColors.textSecondary)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: GlowButton(
                    label: '暂停',
                    icon: Icons.pause_rounded,
                    height: 34,
                    primary: false,
                    onPressed: () => _local.cancelDownload(info.id, removePartial: false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GlowButton(
                    label: '取消并删除',
                    icon: Icons.close_rounded,
                    height: 34,
                    primary: false,
                    onPressed: () => _local.cancelDownload(info.id, removePartial: true),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (st == LocalModelStatus.notDownloaded)
                Expanded(child: GlowButton(label: '下载模型（约 ${(info.sizeMB / 1024).toStringAsFixed(1)}GB）', height: 36, loading: downloading, onPressed: downloading ? null : () => _download(info))),
              if (st == LocalModelStatus.downloaded || st == LocalModelStatus.error)
                Expanded(child: GlowButton(label: st == LocalModelStatus.error ? '重试加载' : '加载模型', height: 36, loading: _loading, onPressed: _loading ? null : () => _load(info))),
              if (loaded) ...[
                Expanded(child: GlowButton(label: '卸载', height: 36, primary: false, onPressed: () => _unload(info))),
                const SizedBox(width: 8),
                Expanded(child: GlowButton(label: '删除模型', height: 36, primary: false, onPressed: () => _delete(info))),
              ],
              if ((st == LocalModelStatus.downloaded && !loaded) || st == LocalModelStatus.error) ...[
                const SizedBox(width: 8),
                Expanded(child: GlowButton(label: '删除', height: 36, primary: false, onPressed: () => _delete(info))),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _contextSlider(EndThemeSpec spec) {
    const options = [512, 1024, 2048, 4096];
    const desc = {512: '低内存更稳', 1024: '推荐', 2048: '长对话', 4096: '大内存'};
    return ValueListenableBuilder<int>(
      valueListenable: _local.contextSize,
      builder: (context, ctx, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('上下文窗口：$ctx token（${desc[ctx] ?? ''}）',
                style: TextStyle(fontSize: 11, color: EndColors.textSecondary)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final opt in options) ...[
                  if (opt != options.first) const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _local.setContextSize(opt),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: ctx == opt ? spec.accentA.withValues(alpha: 0.16) : EndColors.glassInput,
                          border: Border.all(
                            color: ctx == opt ? EndColors.accentStrong : EndColors.borderInner,
                            width: ctx == opt ? 1.3 : 1,
                          ),
                        ),
                        child: Text('$opt',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: ctx == opt ? FontWeight.w700 : FontWeight.w500,
                              color: ctx == opt ? EndColors.accentStrong : EndColors.textSecondary,
                            )),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (ctx >= 2048)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('2048 以上窗口占用更多内存，8GB 以下设备若卡顿请调回 1024',
                    style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary, height: 1.4)),
              ),
          ],
        );
      },
    );
  }

  String _statusLabel(LocalModelStatus st) => switch (st) {
        LocalModelStatus.downloading => '下载中',
        LocalModelStatus.downloaded => '已下载，未加载',
        LocalModelStatus.loading => '加载中…',
        LocalModelStatus.loaded => '已加载 · 离线可用',
        LocalModelStatus.error => '出错',
        LocalModelStatus.notDownloaded => '未下载',
      };

  Widget _statusDot(LocalModelStatus st, EndThemeSpec spec) {
    final color = switch (st) {
      LocalModelStatus.loaded => EndColors.success,
      LocalModelStatus.downloading || LocalModelStatus.loading => spec.accentB,
      LocalModelStatus.error => EndColors.error,
      _ => EndColors.textTertiary,
    };
    return Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: color));
  }

  Widget _memoryHint(EndThemeSpec spec) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: EndColors.warn.withValues(alpha: 0.08),
        border: Border.all(color: EndColors.warn.withValues(alpha: 0.3)),
      ),
      child: Text(
        ' 内存提示：Qwen2.5-Coder-3B 推荐 12GB 以上内存。8GB 设备可尝试加载，请先清空后台应用，长对话可能闪退。',
        style: TextStyle(fontSize: 10.5, color: EndColors.warn, height: 1.5),
      ),
    );
  }

  Future<void> _import() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.first.path;
      if (path == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法读取所选文件')));
        return;
      }
      if (!path.toLowerCase().endsWith('.gguf')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仅支持 .gguf 格式的模型文件')));
        }
        return;
      }
      setState(() => _importing = true);
      // 复制到模型目录由服务完成；显示名用文件名（去扩展名）
      final name = path.split('/').last.replaceAll('.gguf', '');
      await _local.importModel(srcPath: path, displayName: name);
      await _local.refreshStatus();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('模型导入成功，可加载离线使用')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导入失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _download(LocalModelInfo info) async {
    setState(() {});
    try {
      await _local.download(info);
      await _local.refreshStatus();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('下载失败：$e')));
        setState(() {});
      }
    }
  }

  Future<void> _load(LocalModelInfo info) async {
    setState(() => _loading = true);
    try {
      await _local.load(info);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('本地模型已加载，可离线使用')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('加载失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unload(LocalModelInfo info) async {
    await _local.unload(info);
    if (mounted) setState(() {});
  }

  Future<void> _delete(LocalModelInfo info) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('删除本地模型？'),
        content: Text('将彻底删除该模型文件（约 ${(info.sizeMB / 1024).toStringAsFixed(1)}GB），删除后需重新下载/导入才能使用。',
            style: EndText.bodySecondary),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('删除', style: TextStyle(color: EndColors.error)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _local.deleteModel(info);
      if (mounted) setState(() {});
    }
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('设置')),
      body: Stack(
        children: [
          // 渐变底色（非 IP 风格时由它铺底；IP 风格时被动态背景覆盖）
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: endBackgroundGradient(EndTheme.of(context))),
            ),
          ),
          StarfieldBackground(
            child: SizedBox.expand(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: GlassBorder.wrap(
                  context: context,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: const SettingsBody(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 工作台内弹出的设置对话框
class SettingsDialog extends StatelessWidget {
  const SettingsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: const SettingsBody(),
        ),
      ),
    );
  }
}

/// 添加/编辑 API 对话框（提供商 + 模型预设选择）
class ApiEditDialog extends StatefulWidget {
  const ApiEditDialog({super.key, this.initial});

  final ApiConfig? initial;

  @override
  State<ApiEditDialog> createState() => _ApiEditDialogState();
}

class _ApiEditDialogState extends State<ApiEditDialog> {
  late final TextEditingController _name;
  late final TextEditingController _key;
  late final TextEditingController _base;
  late final TextEditingController _model;
  late final TextEditingController _inPrice;
  late final TextEditingController _outPrice;

  String _provider = 'deepseek';
  ModelPreset? _preset;

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _provider = i?.provider ?? 'deepseek';
    // 尝试匹配现有配置对应的预设
    if (i != null) {
      for (final p in modelPresets) {
        if (p.provider == i.provider &&
            p.model == i.model &&
            p.baseUrl == i.baseUrl.replaceAll(RegExp(r'/+$'), '')) {
          _preset = p;
          break;
        }
      }
    }
    _name = TextEditingController(text: i?.name ?? _preset?.name ?? 'DeepSeek');
    _key = TextEditingController(text: i?.apiKey ?? '');
    _base = TextEditingController(text: i?.baseUrl ?? _preset?.baseUrl ?? 'https://api.deepseek.com');
    _model = TextEditingController(text: i?.model ?? _preset?.model ?? 'deepseek-chat');
    _inPrice = TextEditingController(text: (i?.inPrice ?? _preset?.inPrice ?? 2.0).toString());
    _outPrice = TextEditingController(text: (i?.outPrice ?? _preset?.outPrice ?? 8.0).toString());
  }

  @override
  void dispose() {
    for (final c in [_name, _key, _base, _model, _inPrice, _outPrice]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pasteKey() async {
    final data = await Clipboard.getData('text/plain');
    if (data != null && data.text != null && data.text!.trim().isNotEmpty) {
      setState(() => _key.text = data.text!.trim());
    }
  }

  /// 选择模型预设：自动填充名称 / 地址 / 模型 / 单价
  void _applyPreset(ModelPreset p) {
    setState(() {
      _preset = p;
      _name.text = p.name;
      _base.text = p.baseUrl;
      _model.text = p.model;
      _inPrice.text = p.inPrice.toString();
      _outPrice.text = p.outPrice.toString();
    });
  }

  void _openPlatform() {
    final url = _preset?.platformUrl ??
        switch (_provider) {
          'qwen' => 'https://bailian.console.aliyun.com/',
          'zhipu' => 'https://open.bigmodel.cn/',
          _ => 'https://platform.deepseek.com/api_keys',
        };
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  /// 用当前表单值发起一次轻量测试请求
  Future<void> _testNow() async {
    final key = _key.text.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先填写 API Key')));
      return;
    }
    final probe = ApiConfig(
      id: 'probe',
      name: '测试',
      apiKey: key,
      baseUrl: _base.text.trim().isEmpty ? (_preset?.baseUrl ?? 'https://api.deepseek.com') : _base.text.trim(),
      model: _model.text.trim().isEmpty ? (_preset?.model ?? 'deepseek-chat') : _model.text.trim(),
      inPrice: 0,
      outPrice: 0,
      provider: _provider,
    );
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('正在测试连接…')));
    final msg = await DeepSeekService.instance.testConnection(probe);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _submit() {    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写名称')));
      return;
    }
    if (_key.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写 API Key')));
      return;
    }
    final base = _base.text.trim().isEmpty
        ? (_preset?.baseUrl ?? 'https://api.deepseek.com')
        : _base.text.trim();
    final model = _model.text.trim().isEmpty ? (_preset?.model ?? 'deepseek-chat') : _model.text.trim();
    final inP = double.tryParse(_inPrice.text.trim()) ?? (_preset?.inPrice ?? 2.0);
    final outP = double.tryParse(_outPrice.text.trim()) ?? (_preset?.outPrice ?? 8.0);

    Navigator.pop(context, ApiConfig(
      id: widget.initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      apiKey: _key.text.trim(),
      baseUrl: base,
      model: model,
      inPrice: inP,
      outPrice: outP,
      provider: _provider,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final presets = presetsOf(_provider);
    return AlertDialog(
      title: Text(_isEdit ? '编辑 API' : '添加 API'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('选择模型', style: EndText.section),
            const SizedBox(height: 8),
            // 提供商
            DropdownButtonFormField<String>(
              initialValue: _provider,
              decoration: const InputDecoration(labelText: '提供商'),
              dropdownColor: EndColors.overlayBase,
              items: const [
                DropdownMenuItem(value: 'deepseek', child: Text('DeepSeek')),
                DropdownMenuItem(value: 'qwen', child: Text('通义千问（阿里云百炼）')),
                DropdownMenuItem(value: 'zhipu', child: Text('智谱 GLM')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _provider = v;
                  _preset = null;
                  final first = presetsOf(v).first;
                  _name.text = first.name;
                  _base.text = first.baseUrl;
                  _model.text = first.model;
                  _inPrice.text = first.inPrice.toString();
                  _outPrice.text = first.outPrice.toString();
                });
              },
            ),
            const SizedBox(height: 10),
            // 模型预设
            DropdownButtonFormField<String>(
              initialValue: _preset?.model ?? presets.first.model,
              decoration: const InputDecoration(labelText: '模型'),
              dropdownColor: EndColors.overlayBase,
              items: [
                for (final p in presets)
                  DropdownMenuItem(value: p.model, child: Text(p.displayName)),
              ],
              onChanged: (v) {
                if (v == null) return;
                final p = presets.firstWhere((x) => x.model == v);
                _applyPreset(p);
              },
            ),
            if (_preset != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: EndColors.glassInput,
                  border: Border.all(color: EndColors.borderInner),
                ),
                child: Text(
                  _preset!.note,
                  style: TextStyle(fontSize: 11.5, color: EndColors.textSecondary, height: 1.5),
                ),
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: _openPlatform,
                child: Text(
                  '前往 ${switch (_provider) { 'qwen' => '阿里云百炼', 'zhipu' => '智谱开放平台', _ => 'DeepSeek 开放平台' }} 获取 API Key →',
                  style: TextStyle(fontSize: 12, color: EndTheme.of(context).accentA, fontWeight: FontWeight.w600),
                ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(controller: _name, decoration: const InputDecoration(labelText: '名称')),
            const SizedBox(height: 10),
            TextField(
              controller: _key,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'API Key',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.content_paste_rounded, size: 18),
                  onPressed: _pasteKey,
                  tooltip: '粘贴',
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(controller: _base, decoration: const InputDecoration(labelText: 'Base URL（已按模型自动填充，可改）')),
            const SizedBox(height: 10),
            TextField(controller: _model, decoration: const InputDecoration(labelText: '模型 ID（已自动填充）')),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inPrice,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '输入价（元/百万token）'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _outPrice,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '输出价（元/百万token）'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('取消')),
        TextButton(onPressed: _testNow, child: Text('测试连接', style: TextStyle(fontSize: 13))),
        GlowButton(label: '保存', height: 38, width: 86, onPressed: _submit),
      ],
    );
  }
}

/// 导出备份对话框：可选密码 + 是否包含所有对话（v1.7.2）
class _ExportDialog extends StatefulWidget {
  const _ExportDialog();

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final _pwd = TextEditingController();
  bool _includeConv = true;
  bool _obscure = true;

  @override
  void dispose() {
    _pwd.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('导出备份'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _pwd,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: '密码（可选，留空不加密）',
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility, size: 18),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Checkbox(
                value: _includeConv,
                onChanged: (v) => setState(() => _includeConv = v ?? true),
              ),
              const Expanded(child: Text('包含所有对话历史', style: TextStyle(fontSize: 13))),
            ],
          ),
          const SizedBox(height: 4),
          Text('设密码后导入时需输入密码；不含对话的备份仅迁移 API 密钥与模板。',
              style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        GlowButton(
          label: '导出',
          height: 38,
          width: 80,
          onPressed: () => Navigator.pop(context, (password: _pwd.text, includeConv: _includeConv)),
        ),
      ],
    );
  }
}

/// 加密备份密码输入对话框（v1.7.2）
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _pwd = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _pwd.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('输入备份密码'),
      content: TextField(
        controller: _pwd,
        obscureText: _obscure,
        autofocus: true,
        decoration: InputDecoration(
          labelText: '密码',
          suffixIcon: IconButton(
            icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility, size: 18),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
        onSubmitted: (_) => Navigator.pop(context, _pwd.text),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        GlowButton(
          label: '确定',
          height: 38,
          width: 80,
          onPressed: () => Navigator.pop(context, _pwd.text),
        ),
      ],
    );
  }
}
