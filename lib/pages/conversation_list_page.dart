import 'package:flutter/material.dart';

import '../models/ai_template.dart';
import '../models/api_config.dart';
import '../models/conversation.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import '../theme/motion.dart';
import '../theme/theme_controller.dart';
import '../widgets/glass.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/ripple_overlay.dart';
import '../widgets/starfield_background.dart';
import 'chat_page.dart';
import 'ide_page.dart';
import 'settings_page.dart';

/// 竖屏主页：会话列表 + 新建对话 + 全局统计
class ConversationListPage extends StatefulWidget {
  const ConversationListPage({super.key});

  @override
  State<ConversationListPage> createState() => _ConversationListPageState();
}

class _ConversationListPageState extends State<ConversationListPage> {
  final _storage = StorageService.instance;
  final _theme = EndTheme.instance;

  @override
  Widget build(BuildContext context) {
    final convs = List<Conversation>.from(_storage.conversations);
    final api = _storage.selectedApi;
    final spec = _theme.spec;

    return Scaffold(
      body: AnimatedBuilder(
        animation: _theme,
        builder: (context, _) {
          return StarfieldBackground(
            child: SafeArea(
              child: Column(
                children: [
                  _buildHeader(api, spec),
                  Expanded(
                    child: convs.isEmpty ? _buildEmpty() : _buildList(convs, spec),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: GlowButton(
                            label: '新建对话',
                            icon: Icons.add_comment_rounded,
                            height: 50,
                            onPressed: _createConversation,
                          ),
                        ),
                        const SizedBox(width: 12),
                        GlowButton(
                          label: '设置',
                          icon: Icons.settings_rounded,
                          height: 50,
                          width: 92,
                          primary: false,
                          onPressed: () => Navigator.push(
                            context,
                            fadeRoute(const SettingsPage()),
                          ),
                        ),
                      ],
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

  Widget _buildHeader(ApiConfig? api, EndThemeSpec spec) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: GradientTitle('末影box', size: 19),
          ),
          // IDE 工作台入口：文字标识「<代码编辑器>」
          GestureDetector(
            onTap: () => Navigator.push(context, fadeRoute(const IdePage())),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: EndColors.glassInput,
                border: Border.all(color: spec.accentA.withValues(alpha: 0.35)),
              ),
              child: Text(
                '<代码编辑器>',
                style: TextStyle(
                  fontSize: 12,
                  color: spec.accentA,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (api != null) ...[
            const SizedBox(width: 6),
            // 当前 API 静态展示（限制最大宽度，避免窄屏挤压标题）
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 108),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: spec.accentA.withValues(alpha: 0.12),
                  border: Border.all(color: spec.accentA.withValues(alpha: 0.4)),
                ),
                child: Text(
                  api.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: spec.accentA,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            tooltip: '设置',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: Icon(Icons.settings_rounded, size: 20, color: EndColors.textTertiary),
            onPressed: () => Navigator.push(context, fadeRoute(const SettingsPage())),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.auto_awesome_mosaic_outlined, size: 64, color: Color(0x338E7BB5)),
          const SizedBox(height: 14),
          Text('虚空之中还没有对话', style: TextStyle(color: EndColors.textSecondary, fontSize: 14)),
          const SizedBox(height: 6),
          Text('点击下方「新建对话」开始生成代码', style: TextStyle(color: EndColors.textTertiary, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildList(List<Conversation> convs, EndThemeSpec spec) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: convs.length,
      // 缓存范围适中，滚动重建开销最小
      itemBuilder: (context, i) {
        final c = convs[i];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ConversationTile(
            onTap: () => _openConversation(c),
            onLongPress: () => _deleteConversation(c),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: spec.gradient,
                    boxShadow: [
                      BoxShadow(color: spec.accentA.withValues(alpha: 0.30), blurRadius: 10),
                    ],
                  ),
                  child: Icon(Icons.terminal_rounded, color: spec.btnText, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: EndColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${WorkModeX.fromId(c.workMode).label} · ${c.language} · ${c.messages.length} 条消息',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: EndColors.textSecondary, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: EndColors.textSecondary, size: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openConversation(Conversation c) {
    Navigator.push(context, fadeRoute(ChatPage(conversationId: c.id))).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _deleteConversation(Conversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('删除对话？'),
        content: Text('将删除「${c.title}」及其全部消息与统计。', style: EndText.bodySecondary),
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
      await _storage.deleteConversation(c.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _createConversation() async {
    final created = await showDialog<
            ({String title, String language, WorkMode mode})>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NewConversationDialog(),
    );
    if (created == null || !mounted) return;

    // 新建弹窗不再选模板；引导模式自动套用默认引导模板，其余模式无模板（进入对话后可再设置）
    final template = created.mode == WorkMode.guide
        ? templateById(null, _storage.customTemplates, fallbackMode: created.mode)
        : kNoTemplateObj;
    final conv = Conversation(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: created.title.isEmpty ? '新对话' : created.title,
      language: created.language,
      systemPrompt: template.prompt,
      createdAt: DateTime.now(),
      workMode: created.mode.id,
      templateId: template.id,
      // 模型来源已从新建弹窗移除：默认云端，进入对话后可随时切换
      modelSource: 'cloud',
      modelName: '',
    );
    if (template.id != kNoTemplate) {
      conv.messages.add(ChatMessage(role: 'system', content: template.prompt, time: DateTime.now()));
    }
    await _storage.saveConversation(conv);
    setState(() {});
    _openConversation(conv);
  }
}

class _NewConversationDialog extends StatefulWidget {
  const _NewConversationDialog();

  @override
  State<_NewConversationDialog> createState() => _NewConversationDialogState();
}

class _NewConversationDialogState extends State<_NewConversationDialog> {
  final _title = TextEditingController();
  String _language = languages.first.name;
  WorkMode _mode = WorkMode.normal;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return AlertDialog(
      title: Text('新建对话'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: '对话标题（可选）')),
            const SizedBox(height: 16),
            Text('工作模式', style: EndText.section),
            const SizedBox(height: 8),
            // 工作模式：横向卡片选择器（对标主题选择器样式：渐变填充+圆点标记）
            Row(
              children: [
                for (final m in WorkMode.values) ...[
                  if (m != WorkMode.values.first) const SizedBox(width: 8),
                  Expanded(child: _modeCard(context, spec, m)),
                ],
              ],
            ),
            AnimatedSwitcher(
              duration: EndMotion.fast,
              child: _mode == WorkMode.code
                  ? Column(
                      key: const ValueKey('lang'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 16),
                        Text('编程语言', style: EndText.section),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8, runSpacing: 8,
                          children: [
                            for (final l in languages)
                              EndChip(label: l.name, selected: _language == l.name,
                                  onTap: () => setState(() => _language = l.name)),
                          ],
                        ),
                      ],
                    )
                  : const SizedBox.shrink(key: ValueKey('no-lang')),
            ),
            const SizedBox(height: 14),
            Text('模型与上下文均在本机保存，进入对话后可在设置中随时切换模型，不会清空当前上下文',
                style: TextStyle(fontSize: 11, color: EndColors.textTertiary, height: 1.5)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('取消')),
        GlowButton(label: '创建', height: 38, width: 86, onPressed: () {
          Navigator.pop(context,
              (title: _title.text.trim(), language: _language, mode: _mode));
        }),
      ],
    );
  }

  /// 工作模式卡片（对标主题选择器：选中态渐变填充 + 顶部圆点）
  Widget _modeCard(BuildContext context, EndThemeSpec spec, WorkMode m) {
    final selected = _mode == m;
    final (icon, desc) = switch (m) {
      WorkMode.normal => (Icons.chat_outlined, '自由对话，不绑定编程'),
      WorkMode.code => (Icons.code_rounded, '生成与改进代码'),
      WorkMode.guide => (Icons.school_outlined, '出题引导逐步编写'),
    };
    return GestureDetector(
      onTap: () => setState(() => _mode = m),
      child: AnimatedContainer(
        duration: EndMotion.fast,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: selected ? spec.gradient : null,
          color: selected ? null : EndColors.glassInput,
          border: Border.all(
            color: selected ? spec.accentA : EndColors.borderInner,
            width: selected ? 1.4 : 1,
          ),
          boxShadow: selected
              ? [BoxShadow(color: spec.glowColor, blurRadius: 10, spreadRadius: -3)]
              : null,
        ),
        child: Column(
          children: [
            // 顶部圆点标记（选中态）
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? Colors.white : Colors.transparent,
              ),
            ),
            const SizedBox(height: 8),
            Icon(icon, size: 20, color: selected ? Colors.white : EndColors.textSecondary),
            const SizedBox(height: 6),
            Text(m.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : EndColors.textPrimary,
                )),
            const SizedBox(height: 2),
            Text(desc,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.3,
                  color: selected ? Colors.white.withValues(alpha: 0.85) : EndColors.textTertiary,
                )),
          ],
        ),
      ),
    );
  }
}

/// 会话列表卡片：轻量玻璃（无逐帧模糊），点击/长按带水波反馈
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        LiquidFx.waveAt(context, rings: 2);
        onTap?.call();
      },
      onLongPress: onLongPress,
      child: GlassPanel(
        radius: 16,
        borderWidth: 1.2,
        fillAlpha: 0.12,
        borderGradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            spec.accentA.withValues(alpha: 0.85),
            spec.accentB.withValues(alpha: 0.55),
            spec.accentA.withValues(alpha: 0.85),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: child,
      ),
    );
  }
}
