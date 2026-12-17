import 'package:flutter/material.dart';

import '../models/ai_template.dart';
import '../models/api_config.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import 'glow_widgets.dart';
import 'model_mode_panel.dart';

/// 新建对话对话框（移动端横屏工作台与 Windows 桌面端共用）
///
/// 返回记录：标题 / 语言 / 模式 / 模板 / 模型来源
class NewConversationDialog extends StatefulWidget {
  const NewConversationDialog({super.key});

  @override
  State<NewConversationDialog> createState() => _NewConversationDialogState();
}

class _NewConversationDialogState extends State<NewConversationDialog> {
  final _title = TextEditingController();
  String _language = languages.first.name;
  WorkMode _mode = WorkMode.normal;
  AiTemplate _template = kNoTemplateObj;
  ModelSourceKind _source = ModelSourceKind.cloud;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = StorageService.instance;
    final templates = templatesOf(_mode, storage.customTemplates);
    return AlertDialog(
      title: const Text('新建对话'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(labelText: '对话标题（可选）'),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 14),
              Text('模型来源', style: EndText.section),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: [
                  EndChip(label: ' 付费云端模型', selected: _source == ModelSourceKind.cloud,
                      onTap: () => setState(() => _source = ModelSourceKind.cloud)),
                  EndChip(label: ' 本地模型（离线）', selected: _source == ModelSourceKind.local,
                      onTap: () => setState(() => _source = ModelSourceKind.local)),
                ],
              ),
              if (_source == ModelSourceKind.local) ...[
                const SizedBox(height: 6),
                Text('本地模型离线推理，不消耗 Token；需先在「设置 → 本地模型」下载并加载',
                    style: TextStyle(fontSize: 11, color: EndColors.textTertiary, height: 1.5)),
              ],
              const SizedBox(height: 14),
              if (_mode != WorkMode.normal) ...[
                Text('编程语言', style: EndText.section),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    for (final l in languages)
                      EndChip(label: l.name, selected: _language == l.name, onTap: () => setState(() => _language = l.name)),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Text('工作模式', style: EndText.section),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: [
                  for (final m in WorkMode.values)
                    EndChip(label: m.label, selected: _mode == m, onTap: () {
                      setState(() {
                        _mode = m;
                        // 引导模式强制模板；普通对话默认不使用模板
                        _template = m == WorkMode.guide
                            ? templateById(null, storage.customTemplates, fallbackMode: m)
                            : kNoTemplateObj;
                      });
                    }),
                ],
              ),
              const SizedBox(height: 14),
              Text('模板（${_mode.label}）', style: EndText.section),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: [
                  if (_mode != WorkMode.guide)
                    EndChip(
                      label: '不使用模板',
                      selected: _template.id == kNoTemplate,
                      onTap: () => setState(() => _template = kNoTemplateObj),
                    ),
                  for (final t in templates)
                    EndChip(
                      label: t.isCustom ? '${t.name} ✦' : t.name,
                      selected: _template.id == t.id,
                      onTap: () => setState(() => _template = t),
                    ),
                ],
              ),
              if (_mode == WorkMode.guide)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('引导模式必须使用引导模板，AI 将按模板规则引导你完成代码',
                      style: TextStyle(fontSize: 11, color: EndColors.textTertiary)),
                ),
              if (_mode == WorkMode.normal)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('普通对话模式不绑定编程语言，可自由对话或使用你的自定义模板',
                      style: TextStyle(fontSize: 11, color: EndColors.textTertiary)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        GlowButton(label: '创建', height: 38, width: 86, onPressed: _submit),
      ],
    );
  }

  void _submit() {
    Navigator.pop(
      context,
      (
        title: _title.text.trim(),
        language: _language,
        mode: _mode,
        template: _template,
        source: _source,
      ),
    );
  }
}