import 'package:flutter/material.dart';

import '../models/ai_template.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/starfield_background.dart';

/// 模板管理页：按模式分类展示内置 + 自定义模板
/// 支持：新增自定义、编辑、删除、复制内置为自定义
class TemplatePage extends StatefulWidget {
  const TemplatePage({super.key});

  @override
  State<TemplatePage> createState() => _TemplatePageState();
}

class _TemplatePageState extends State<TemplatePage> {
  final _storage = StorageService.instance;
  final _theme = EndTheme.instance;
  WorkMode _mode = WorkMode.normal;

  @override
  Widget build(BuildContext context) {
    final spec = _theme.spec;
    final all = [...builtinTemplates, ..._storage.customTemplates];
    final visible = all.where((t) => t.mode == _mode).toList();

    return Scaffold(
      appBar: AppBar(title: Text('模板管理')),
      body: AnimatedBuilder(
        animation: _theme,
        builder: (context, _) {
          return StarfieldBackground(
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        for (final m in WorkMode.values) ...[
                          EndChip(
                            label: m.label,
                            selected: _mode == m,
                            onTap: () => setState(() => _mode = m),
                          ),
                          const SizedBox(width: 8),
                        ],
                        const Spacer(),
                        GlowButton(
                          label: '新建模板',
                          icon: Icons.add_rounded,
                          height: 36,
                          width: 100,
                          onPressed: _createTemplate,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: visible.isEmpty
                        ? Center(
                            child: Text('该模式暂无模板，点击右上角新建',
                                style: TextStyle(color: EndColors.textTertiary, fontSize: 12.5)),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: visible.length,
                            itemBuilder: (context, i) {
                              final t = visible[i];
                              return _templateTile(t, spec);
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _templateTile(AiTemplate t, EndThemeSpec spec) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: t.isCustom ? spec.accentA.withValues(alpha: 0.09) : EndColors.glassInput,
        border: Border.all(
          color: t.isCustom ? spec.accentA.withValues(alpha: 0.4) : EndColors.borderInner,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        t.name,
                        style: TextStyle(fontSize: 14, color: EndColors.textPrimary, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          color: t.isCustom ? spec.accentB.withValues(alpha: 0.25) : Colors.transparent,
                          border: Border.all(
                            color: t.isCustom ? spec.accentB.withValues(alpha: 0.5) : EndColors.borderInner,
                          ),
                        ),
                        child: Text(
                          t.isCustom ? '自定义' : '内置',
                          style: TextStyle(fontSize: 9.5, color: t.isCustom ? spec.accentB : EndColors.textTertiary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.prompt,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: EndColors.textSecondary, height: 1.5),
                  ),
                ],
              ),
            ),
            Column(
              children: [
                IconButton(
                  onPressed: t.isCustom ? () => _editTemplate(t) : () => _duplicate(t),
                  icon: Icon(
                    t.isCustom ? Icons.edit_rounded : Icons.copy_rounded,
                    size: 17,
                    color: EndColors.textSecondary,
                  ),
                  tooltip: t.isCustom ? '编辑' : '复制为自定义',
                ),
                if (t.isCustom)
                  IconButton(
                    onPressed: () => _deleteTemplate(t),
                    icon: const Icon(Icons.delete_outline_rounded, size: 17, color: EndColors.error),
                    tooltip: '删除',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createTemplate() async {
    final created = await showDialog<AiTemplate>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TemplateEditDialog(mode: _mode),
    );
    if (created != null) {
      await _storage.addTemplate(created);
      if (mounted) setState(() {});
    }
  }

  Future<void> _editTemplate(AiTemplate t) async {
    final updated = await showDialog<AiTemplate>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TemplateEditDialog(initial: t),
    );
    if (updated != null) {
      await _storage.updateTemplate(updated);
      if (mounted) setState(() {});
    }
  }

  Future<void> _duplicate(AiTemplate t) async {
    final copy = AiTemplate(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: '${t.name}（副本）',
      mode: t.mode,
      prompt: t.prompt,
      isCustom: true,
    );
    await _storage.addTemplate(copy);
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已复制为自定义模板：${copy.name}')));
    }
  }

  Future<void> _deleteTemplate(AiTemplate t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('删除模板？'),
        content: Text('将删除自定义模板「${t.name}」。', style: EndText.bodySecondary),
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
      await _storage.removeTemplate(t.id);
      if (mounted) setState(() {});
    }
  }
}

/// 新建/编辑模板对话框
class _TemplateEditDialog extends StatefulWidget {
  const _TemplateEditDialog({this.initial, this.mode = WorkMode.normal});

  final AiTemplate? initial;
  final WorkMode mode;

  @override
  State<_TemplateEditDialog> createState() => _TemplateEditDialogState();
}

class _TemplateEditDialogState extends State<_TemplateEditDialog> {
  late final TextEditingController _name;
  late final TextEditingController _prompt;
  late WorkMode _mode;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _name = TextEditingController(text: i?.name ?? '');
    _prompt = TextEditingController(text: i?.prompt ?? '');
    _mode = i?.mode ?? widget.mode;
  }

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final prompt = _prompt.text.trim();
    if (name.isEmpty || prompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请填写名称与提示词内容')));
      return;
    }
    Navigator.pop(context, AiTemplate(
      id: widget.initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      mode: _mode,
      prompt: prompt,
      isCustom: true,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? '新建模板' : '编辑模板'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('所属模式', style: EndText.section),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final m in WorkMode.values)
                  EndChip(label: m.label, selected: _mode == m, onTap: () => setState(() => _mode = m)),
              ],
            ),
            const SizedBox(height: 14),
            TextField(controller: _name, decoration: const InputDecoration(labelText: '模板名称')),
            const SizedBox(height: 10),
            TextField(
              controller: _prompt,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(labelText: '系统提示词（System Prompt）', alignLabelWithHint: true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('取消')),
        GlowButton(label: '保存', height: 38, width: 86, onPressed: _submit),
      ],
    );
  }
}
