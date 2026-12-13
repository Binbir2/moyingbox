import 'package:flutter/material.dart';

import '../models/ai_template.dart';
import '../models/api_config.dart';
import '../models/conversation.dart';
import '../services/local_model_service.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import 'glass.dart';
import 'thinking_bar.dart';
import '../theme/theme_controller.dart';
import 'glow_widgets.dart';
import '../pages/template_page.dart';

/// 模型大类
enum ModelSourceKind { cloud, local }

/// 对话级「模型大类 + 模型 + 工作模式 + 模板 + 思考强度」选择面板
/// 每个会话独立绑定；点击展开底部抽屉（液态玻璃风格）
class ModelModePanel extends StatelessWidget {
  const ModelModePanel({
    super.key,
    required this.conv,
    required this.enabled,
    required this.onChanged,
  });

  final Conversation conv;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final storage = StorageService.instance;
    final source = conv.modelSource == 'local' ? ModelSourceKind.local : ModelSourceKind.cloud;
    final local = localModels.firstOrNull;
    final api = storage.apiOf(conv.provider.isEmpty ? '' : conv.provider) ?? storage.selectedApi;
    final mode = WorkModeX.fromId(conv.workMode);
    final template = templateById(conv.templateId, storage.customTemplates, fallbackMode: mode);
    final modelName = source == ModelSourceKind.local
        ? (conv.modelName.isNotEmpty ? conv.modelName : (local?.name ?? '本地模型'))
        : (conv.modelName.isNotEmpty ? conv.modelName : (api?.model ?? ''));

    return GestureDetector(
      onTap: enabled ? () => _openSheet(context) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: spec.accentA.withValues(alpha: 0.08),
          border: Border.all(color: spec.accentA.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(
              source == ModelSourceKind.local ? Icons.phone_android_rounded : Icons.cloud_rounded,
              size: 14,
              color: spec.accentB,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                source == ModelSourceKind.local
                    ? '本地模型 · $modelName'
                    : '${switch (api?.provider) { 'qwen' => '千问', 'zhipu' => '智谱', _ => 'DeepSeek' }} · $modelName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: EndColors.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 6),
            _miniTag(context, mode.label, spec),
            const SizedBox(width: 5),
            _miniTag(context, template.id == kNoTemplate ? '无模板' : template.name, spec),
            const SizedBox(width: 5),
            Icon(Icons.unfold_more_rounded, size: 14, color: EndColors.textTertiary),
          ],
        ),
      ),
    );
  }

  Widget _miniTag(BuildContext context, String label, EndThemeSpec spec) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: spec.accentA.withValues(alpha: 0.14),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, color: EndColors.accentStrong, fontWeight: FontWeight.w600),
      ),
    );
  }

  Future<void> _openSheet(BuildContext context) async {
    final result = await showModalBottomSheet<ModelModeSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 280),
        reverseDuration: Duration(milliseconds: 220),
      ),
      builder: (_) => ModelModeSheet(conv: conv),
    );
    if (result == null) return;
    final storage = StorageService.instance;
    // 支持云端模型与本地模型（本地模型离线推理）
    conv.modelSource = result.source == ModelSourceKind.local ? 'local' : 'cloud';
    conv.provider = result.provider;
    conv.apiId = result.apiId;
    conv.modelName = result.modelName;
    conv.workMode = result.mode.id;
    conv.templateId = result.template.id;
    conv.temperature = result.temperature;
    conv.systemPrompt = result.template.prompt;
    final system = conv.messages.where((m) => m.role == 'system').toList();
    if (result.template.id == kNoTemplate) {
      conv.messages.removeWhere((m) => m.role == 'system');
    } else if (system.isEmpty) {
      conv.messages.insert(0, ChatMessage(role: 'system', content: result.template.prompt, time: DateTime.now()));
    } else {
      system.first.content = result.template.prompt;
    }
    await storage.saveConversation(conv);
    onChanged();
  }
}

/// 选择结果
class ModelModeSelection {
  const ModelModeSelection({
    required this.source,
    required this.provider,
    required this.apiId,
    required this.modelName,
    required this.mode,
    required this.template,
    required this.temperature,
  });

  final ModelSourceKind source;
  final String provider;
  final String apiId;
  final String modelName;
  final WorkMode mode;
  final AiTemplate template;
  final double temperature;
}

/// 模型 + 模式 + 模板 + 思考强度 选择底部抽屉
class ModelModeSheet extends StatefulWidget {
  const ModelModeSheet({super.key, required this.conv});

  final Conversation conv;

  @override
  State<ModelModeSheet> createState() => _ModelModeSheetState();
}

class _ModelModeSheetState extends State<ModelModeSheet> {
  late ModelSourceKind _source;
  late String _provider;
  late String _model;
  late WorkMode _mode;
  late AiTemplate _template;
  late double _temperature;
  late String _apiId; // 当前绑定到会话的已保存 API 凭证
  bool _customOpen = false;
  final TextEditingController _modelInput = TextEditingController();

  @override
  void initState() {
    super.initState();
    final c = widget.conv;
    final storage = StorageService.instance;
    // 会话绑定优先级：apiId → provider 匹配 → 全局选中
    final api = c.apiId.isNotEmpty
        ? (storage.apiById(c.apiId) ?? storage.apiOf(c.provider.isEmpty ? '' : c.provider) ?? storage.selectedApi)
        : (storage.apiOf(c.provider.isEmpty ? '' : c.provider) ?? storage.selectedApi);
    _source = c.modelSource == 'local' ? ModelSourceKind.local : ModelSourceKind.cloud;
    _provider = api?.provider ?? (c.provider.isNotEmpty ? c.provider : 'deepseek');
    _model = c.modelName.isNotEmpty ? c.modelName : (api?.model ?? presetsOf(_provider).first.model);
    _apiId = _matchApiId(c, storage, api);
    _modelInput.text = _model;
    _mode = WorkModeX.fromId(c.workMode);
    _template = templateById(c.templateId, storage.customTemplates, fallbackMode: _mode);
    _temperature = c.temperature;
  }

  /// 找到与当前会话匹配的已保存凭证 id（apiId 优先 → provider 一致 → 全局选中）
  String _matchApiId(Conversation c, StorageService storage, ApiConfig? preferred) {
    if (storage.apiConfigs.isEmpty) return '';
    if (c.apiId.isNotEmpty) {
      for (final a in storage.apiConfigs) {
        if (a.id == c.apiId) return a.id;
      }
    }
    if (preferred != null) return preferred.id;
    if (c.provider.isNotEmpty) {
      for (final a in storage.apiConfigs) {
        if (a.provider == c.provider) return a.id;
      }
    }
    return storage.selectedApi?.id ?? storage.apiConfigs.first.id;
  }

  /// 提供商显示名
  String _providerLabel(String p) =>
      switch (p) { 'qwen' => '通义千问', 'zhipu' => '智谱 GLM', _ => 'DeepSeek' };

  /// 提供商字母徽标
  String _providerBadge(String p) =>
      switch (p) { 'qwen' => 'Q', 'zhipu' => 'G', _ => 'D' };

  /// 提供商徽标颜色
  Color _providerColor(String p, EndThemeSpec spec) => switch (p) {
        'qwen' => const Color(0xFF4FB0FF),
        'zhipu' => const Color(0xFF7FD4A3),
        _ => spec.accentA,
      };

  /// 模型全宽分组列表
  Widget _buildModelGroups(StorageService storage, EndThemeSpec spec) {
    final locals = LocalModelService.instance.imported;
    final apis = storage.apiConfigs.where((a) => a.apiKey.isNotEmpty).toList();

    Widget groupHeader(IconData srcIcon, String badge, Color badgeColor, String label, List<Widget> actions) {
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        child: Row(
          children: [
            Icon(srcIcon, size: 13, color: spec.accentB),
            const SizedBox(width: 6),
            Container(
              width: 20, height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: badgeColor.withValues(alpha: 0.16),
                border: Border.all(color: badgeColor.withValues(alpha: 0.6), width: 1),
              ),
              child: Text(badge, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: badgeColor)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: EndColors.textPrimary)),
            ),
            ...actions,
          ],
        ),
      );
    }

    Widget modelTile({
      required String name,
      required String sub,
      required bool selected,
      required VoidCallback onTap,
      required List<Widget> actions,
    }) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: selected ? spec.accentA.withValues(alpha: 0.14) : Colors.transparent,
            border: Border.all(color: selected ? spec.accentA.withValues(alpha: 0.5) : Colors.transparent),
          ),
          child: Row(
            children: [
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 15, color: selected ? spec.accentA : EndColors.textTertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: EndColors.textPrimary)),
                    if (sub.isNotEmpty)
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, color: EndColors.textTertiary)),
                  ],
                ),
              ),
              ...actions,
            ],
          ),
        ),
      );
    }

    Widget apiSwitchMenu(String currentId) {
      return PopupMenuButton<String>(
        tooltip: '切换 API',
        padding: EdgeInsets.zero,
        icon: Icon(Icons.more_vert_rounded, size: 15, color: EndColors.textSecondary),
        color: EndColors.overlayBase,
        onSelected: (id) {
          final a = storage.apiById(id);
          if (a == null) return;
          setState(() {
            _apiId = id;
            _provider = a.provider;
            _source = ModelSourceKind.cloud;
            final pool = presetsOf(a.provider);
            _model = a.model.isNotEmpty ? a.model : (pool.isNotEmpty ? pool.first.model : '');
            _modelInput.text = _model;
            _customOpen = a.model.isNotEmpty && !pool.any((p) => p.model == a.model);
          });
        },
        itemBuilder: (_) => [
          for (final a in storage.apiConfigs)
            PopupMenuItem(
              value: a.id,
              child: Row(
                children: [
                  Icon(a.id == currentId ? Icons.check_rounded : Icons.cloud_outlined,
                      size: 14, color: a.id == currentId ? spec.accentA : EndColors.textTertiary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('${_providerLabel(a.provider)} · ${a.model.isEmpty ? a.name : a.model}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: EndColors.textPrimary)),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    final children = <Widget>[];

    for (final api in apis) {
      final pool = presetsOf(api.provider);
      final groupSelected = _source == ModelSourceKind.cloud && _apiId == api.id;
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: EndColors.glassInput,
          border: Border.all(
              color: groupSelected ? spec.accentA.withValues(alpha: 0.55) : EndColors.borderInner,
              width: groupSelected ? 1.3 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            groupHeader(Icons.cloud_rounded, _providerBadge(api.provider), _providerColor(api.provider, spec),
                _providerLabel(api.provider), [apiSwitchMenu(api.id)]),
            ...pool.map((p) => modelTile(
                  name: p.displayName,
                  sub: p.note,
                  selected: groupSelected && _model == p.model,
                  onTap: () {
                    setState(() {
                      _apiId = api.id;
                      _provider = api.provider;
                      _source = ModelSourceKind.cloud;
                      _model = p.model;
                      _modelInput.text = p.model;
                      _customOpen = false;
                    });
                  },
                  actions: [if (groupSelected && _model == p.model) Icon(Icons.check_circle_rounded, size: 14, color: spec.accentA)],
                )),
            // 该凭证保存的自定义模型（不在预设池）
            if (api.model.isNotEmpty && !pool.any((p) => p.model == api.model))
              modelTile(
                name: '自定义 · ${api.model}',
                sub: '使用该凭证保存的模型',
                selected: groupSelected && _model == api.model,
                onTap: () {
                  setState(() {
                    _apiId = api.id;
                    _provider = api.provider;
                    _source = ModelSourceKind.cloud;
                    _model = api.model;
                    _modelInput.text = api.model;
                  });
                },
                actions: [if (groupSelected && _model == api.model) Icon(Icons.check_circle_rounded, size: 14, color: spec.accentA)],
              ),
          ],
        ),
      ));
    }

    // 本地模型组
    if (locals.isNotEmpty) {
      final local = locals.first;
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: EndColors.glassInput,
          border: Border.all(
              color: _source == ModelSourceKind.local ? spec.accentA.withValues(alpha: 0.55) : EndColors.borderInner,
              width: _source == ModelSourceKind.local ? 1.3 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            groupHeader(Icons.phone_android_rounded, 'L', const Color(0xFF8FB6FF), '本地模型 · 离线推理', [
              Icon(Icons.offline_bolt_rounded, size: 14, color: spec.accentB),
            ]),
            modelTile(
              name: local.name,
              sub: '${local.paramsLabel.isEmpty ? local.quant : local.paramsLabel} · 离线运行不消耗 Token',
              selected: _source == ModelSourceKind.local,
              onTap: () {
                setState(() {
                  _source = ModelSourceKind.local;
                  _model = local.name;
                  _modelInput.text = local.name;
                  _customOpen = false;
                });
              },
              actions: [if (_source == ModelSourceKind.local) Icon(Icons.check_circle_rounded, size: 14, color: spec.accentA)],
            ),
          ],
        ),
      ));
    }

    if (children.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: EndColors.glassInput,
          border: Border.all(color: EndColors.borderInner),
        ),
        child: Text('暂无可用模型：请先在「设置 → API 管理」添加带 Key 的 API，或在「设置 → 本地模型」导入模型',
            style: TextStyle(fontSize: 12, color: EndColors.textSecondary)),
      );
    }
    return Column(children: children);
  }

  @override
  void dispose() {
    _modelInput.dispose();
    super.dispose();
  }

  /// 切换模式：引导模式强制模板（不可无模板）；普通对话无内置模板
  void _switchMode(WorkMode m, List<AiTemplate> customs) {
    setState(() {
      _mode = m;
      if (m == WorkMode.guide) {
        if (_template.id == kNoTemplate) {
          _template = templateById(null, customs, fallbackMode: m);
        }
      } else {
        _template = templateById(_template.id, customs, fallbackMode: m);
      }
    });
  }

  Future<void> _pickTemplate() async {
    final storage = StorageService.instance;
    final customs = storage.customTemplates;
    final allowNone = _mode != WorkMode.guide;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 280),
        reverseDuration: Duration(milliseconds: 220),
      ),
      builder: (_) => TemplatePickSheet(
        mode: _mode,
        customs: customs,
        currentId: _template.id,
        allowNone: allowNone,
      ),
    );
    if (picked == null) return;
    setState(() {
      _template = templateById(picked, customs, fallbackMode: _mode);
    });
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final storage = StorageService.instance;
    final templates = templatesOf(_mode, storage.customTemplates);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: GlassSheetCard(
        radius: 22,
        padding: EdgeInsets.zero,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 顶部把手
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: EndColors.textTertiary.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('对话设置', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: EndColors.textPrimary)),
                const SizedBox(height: 14),
                Text('模型', style: EndText.section),
                  const SizedBox(height: 8),
                  // 模型全宽分组列表：列出全部已保存 API 的模型 + 本地模型
                  // 每组：来源图标(云/本地) + 提供商图标 + 提供商名 + 三点切换 API
                  _buildModelGroups(storage, spec),
                  const SizedBox(height: 6),
                  // 自定义模型 ID（折叠输入）
                  GestureDetector(
                    onTap: () => setState(() => _customOpen = !_customOpen),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: EndColors.glassInput,
                        border: Border.all(
                          color: _customOpen ? spec.accentA : EndColors.borderInner,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.edit_note_rounded,
                              size: 15, color: _customOpen ? spec.accentA : EndColors.textSecondary),
                          const SizedBox(width: 6),
                          Text('自定义模型 ID',
                              style: TextStyle(
                                fontSize: 12,
                                color: _customOpen ? spec.accentA : EndColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              )),
                          const Spacer(),
                          Icon(_customOpen ? Icons.expand_less : Icons.expand_more,
                              size: 16, color: EndColors.textTertiary),
                        ],
                      ),
                    ),
                  ),
                  if (_customOpen) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _modelInput,
                      style: TextStyle(color: EndColors.textPrimary, fontSize: 13.5),
                      decoration: InputDecoration(
                        labelText: '模型 ID（如 deepseek-r1）',
                        hintText: '使用当前凭证的 Key 与地址调用',
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _model = v.trim()),
                    ),
                  ],
                const SizedBox(height: 14),
                Text('工作模式', style: EndText.section),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    for (final m in WorkMode.values)
                      EndChip(label: m.label, selected: _mode == m, onTap: () => _switchMode(m, storage.customTemplates)),
                  ],
                ),
                if (_mode == WorkMode.guide)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('引导模式必须使用引导模板（不可取消），AI 不会直接给出完整代码',
                        style: TextStyle(fontSize: 11, color: EndColors.textTertiary)),
                  ),
                if (_mode == WorkMode.normal)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('普通对话模式不绑定编程语言；内置模板已精简，仅使用你的自定义模板',
                        style: TextStyle(fontSize: 11, color: EndColors.textTertiary)),
                  ),
                const SizedBox(height: 14),
                Text('模板', style: EndText.section),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _pickTemplate,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: EndColors.glassInput,
                      border: Border.all(
                        color: _template.id == kNoTemplate ? EndColors.borderInner : spec.accentA,
                        width: _template.id == kNoTemplate ? 1 : 1.2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 16,
                            color: _template.id == kNoTemplate ? EndColors.textTertiary : spec.accentB),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _template.id == kNoTemplate
                                ? '不使用模板（自由对话）'
                                : '${_template.name}${_template.isCustom ? ' ✦' : ''}',
                            style: TextStyle(
                              fontSize: 13,
                              color: _template.id == kNoTemplate ? EndColors.textSecondary : EndColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(Icons.unfold_more_rounded, size: 16, color: EndColors.textTertiary),
                      ],
                    ),
                  ),
                ),
                if (_template.id != kNoTemplate)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_template.prompt,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary, height: 1.4)),
                  ),
                const SizedBox(height: 14),
                ThinkingBar(
                  value: _temperature,
                  onChanged: (v) => setState(() => _temperature = v),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: GlowButton(
                        label: '取消', height: 40, primary: false,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GlowButton(
                        label: '应用', height: 40,
                        onPressed: () {
                          Navigator.pop(context, ModelModeSelection(
                            source: _source,
                            provider: _provider,
                            apiId: _apiId,
                            modelName: _model,
                            mode: _mode,
                            template: _template,
                            temperature: _temperature,
                          ));
                        },
                      ),
                    ),
                  ],
                ),
                // 提示：模板分类
                const SizedBox(height: 10),
                Text('切换模式后模板自动过滤为对应分类；当前可用模板 ${templates.length} 个',
                    style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 模板选择底部抽屉（模式过滤 + 不使用模板 + 新建自定义入口）
class TemplatePickSheet extends StatelessWidget {
  const TemplatePickSheet({
    super.key,
    required this.mode,
    required this.customs,
    required this.currentId,
    required this.allowNone,
  });

  final WorkMode mode;
  final List<AiTemplate> customs;
  final String currentId;
  final bool allowNone;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final templates = templatesOf(mode, customs);

    return Container(
      decoration: BoxDecoration(
        color: EndColors.overlayBase,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(
          top: BorderSide(color: spec.accentA.withValues(alpha: 0.4), width: 1.2),
        ),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 44, height: 4,
                margin: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  color: EndColors.textTertiary.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Row(
                children: [
                  Text('选择模板（${mode.label}）',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: EndColors.textPrimary)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const TemplatePage()));
                    },
                    child: Text('新建自定义 →',
                        style: TextStyle(fontSize: 12, color: spec.accentA, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (allowNone)
                    _tplTile(context, kNoTemplateObj, currentId == kNoTemplate),
                  for (final t in templates)
                    _tplTile(context, t, currentId == t.id),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(allowNone
                ? '也可选择「不使用模板」自由对话'
                : '引导模式强制使用模板，AI 将按模板规则引导你完成代码',
                style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary)),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _tplTile(BuildContext context, AiTemplate t, bool selected) {
    final spec = EndTheme.of(context);
    return GestureDetector(
      onTap: () => Navigator.pop(context, t.id),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected ? spec.accentA.withValues(alpha: 0.16) : EndColors.glassInput,
          border: Border.all(color: selected ? spec.accentA : EndColors.borderInner),
        ),
        child: Row(
          children: [
            Icon(t.id == kNoTemplate ? Icons.chat_bubble_outline_rounded : Icons.auto_awesome_rounded,
                size: 16, color: selected ? spec.accentA : EndColors.textTertiary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.id == kNoTemplate ? t.name : '${t.name}${t.isCustom ? ' ✦' : ''}',
                      style: TextStyle(fontSize: 13, color: selected ? spec.accentA : EndColors.textPrimary, fontWeight: FontWeight.w600)),
                  if (t.prompt.isNotEmpty)
                    Text(t.prompt, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary, height: 1.4)),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 16, color: spec.accentA),
          ],
        ),
      ),
    );
  }
}
