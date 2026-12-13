import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/ai_template.dart';
import '../models/conversation.dart';
import '../services/deepseek_service.dart';
import '../services/local_model_service.dart';
import '../services/code_share.dart';
import '../services/context_compactor.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/code_view.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/model_mode_panel.dart';
import '../widgets/starfield_background.dart';
import '../widgets/thinking_bar.dart';
import '../widgets/ripple_overlay.dart';
import 'ide_page.dart';
import 'settings_page.dart';
import 'template_page.dart';

/// 竖屏对话页：生成代码、多轮修改、模板、token 统计
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _storage = StorageService.instance;
  final _theme = EndTheme.instance;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  Conversation? _conv;
  bool _sending = false;

  // v1.7.2 重写版：消息批量选择模式
  bool _batchMode = false;
  final Set<int> _selectedMsgIndices = {}; // visible 列表中的索引

  static const _quickPrompts = [
    '优化代码并增加注释',
    '增加异常处理',
    '改用递归写法',
    '指出代码可能的错误',
    '解释这段代码的思路',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _load() {
    for (final c in _storage.conversations) {
      if (c.id == widget.conversationId) {
        _conv = c;
        break;
      }
    }
  }

  Conversation? get conv => _conv;

  @override
  Widget build(BuildContext context) {
    final c = conv;
    if (c == null) {
      return Scaffold(body: Center(child: Text('对话不存在', style: TextStyle(color: EndColors.textSecondary))));
    }

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _rename,
          child: Text(
            WorkModeX.fromId(c.workMode) == WorkMode.normal ? c.title : '${c.title} · ${c.language}',
            style: const TextStyle(fontSize: 15),
          ),
        ),
        actions: [
          IconButton(
            tooltip: '清空上下文',
            icon: const Icon(Icons.delete_sweep_rounded, size: 20),
            onPressed: _sending ? null : _clearContext,
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _theme,
        builder: (context, _) {
          return StarfieldBackground(
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  _buildTopBar(),
                  Expanded(child: _buildMessageList(c)),
                  _buildInputArea(c),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------- 顶部：模型/模式 + 模板管理 ----------
  Widget _buildTopBar() {
    final spec = _theme.spec;
    final c = conv!;
    return GlassBorder.wrap(
      context: context,
      radius: 14,
      borderWidth: 1.2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ModelModePanel(
              conv: c,
              enabled: !_sending,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.forum_outlined, size: 12, color: EndColors.textTertiary),
                const SizedBox(width: 5),
                Text('${c.messages.where((m) => m.role != 'system').length} 条消息',
                    style: TextStyle(fontSize: 11, color: EndColors.textTertiary)),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    LiquidFx.waveAt(context, rings: 2);
                    Navigator.push(context, fadeRoute(const TemplatePage()));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: spec.gradient,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.dashboard_customize_rounded, size: 11, color: spec.btnText),
                        const SizedBox(width: 3),
                        Text('模板管理',
                            style: TextStyle(fontSize: 10.5, color: spec.btnText, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 消息列表 ----------
  Widget _buildMessageList(Conversation c) {
    final spec = _theme.spec;
    final visible = c.messages.where((m) => m.role != 'system').toList();
    if (visible.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.chat_bubble_outline_rounded, size: 56, color: Color(0x338E7BB5)),
            const SizedBox(height: 12),
            Text('在下方描述你的编程需求', style: TextStyle(color: EndColors.textSecondary, fontSize: 14)),
            const SizedBox(height: 4),
            Text('例如：用 Python 写一个猜数字游戏', style: TextStyle(color: EndColors.textTertiary, fontSize: 12)),
          ],
        ),
      );
    }

    return Column(
      children: [
        // 批量选择模式顶栏
        if (_batchMode)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: EndColors.glassInput,
              border: Border(bottom: BorderSide(color: EndColors.borderInner)),
            ),
            child: Row(
              children: [
                Text('已选 ${_selectedMsgIndices.length} 条',
                    style: TextStyle(color: EndColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() {
                    _selectedMsgIndices.clear();
                    for (var i = 0; i < visible.length; i++) {
                      _selectedMsgIndices.add(i);
                    }
                  }),
                  child: Text('全选', style: TextStyle(color: spec.accentA, fontSize: 12)),
                ),
                TextButton(
                  onPressed: _selectedMsgIndices.isEmpty
                      ? null
                      : () => _deleteBatch(visible),
                  child: Text('删除选中',
                      style: TextStyle(
                          color: _selectedMsgIndices.isEmpty ? EndColors.textTertiary : EndColors.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _batchMode = false;
                    _selectedMsgIndices.clear();
                  }),
                  child: Text('取消', style: TextStyle(color: EndColors.textSecondary, fontSize: 12)),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            // 云端请求等待期间显示「思考中」占位，避免看起来像卡住
            itemCount: visible.length +
                ((_sending && (visible.isEmpty || visible.last.role == 'user')) ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= visible.length) {
                return RepaintBoundary(child: _thinkingBubble(spec));
              }
              final m = visible[i];
              final selected = _selectedMsgIndices.contains(i);
              final bubble = m.role == 'user'
                  ? _userBubble(m.content, spec, i)
                  : _assistantBubble(m.content, c.language, spec, i);
              return RepaintBoundary(
                child: MessageFadeIn(
                enabled: _theme.animations && i == visible.length - 1,
                child: _batchMode
                    ? GestureDetector(
                        onTap: () => setState(() {
                          if (selected) {
                            _selectedMsgIndices.remove(i);
                          } else {
                            _selectedMsgIndices.add(i);
                          }
                        }),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected ? spec.accentA : Colors.transparent,
                              width: 2,
                            ),
                            color: selected ? spec.accentA.withValues(alpha: 0.10) : null,
                          ),
                          child: bubble,
                        ),
                      )
                    : bubble,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _userBubble(String text, EndThemeSpec spec, int index) {
    final minimal = EndTheme.instance.isMinimal;
    final ip = EndTheme.instance.isIpStyle;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10, left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16), topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16), bottomRight: Radius.circular(4),
          ),
          gradient: minimal ? null : spec.gradient,
          color: minimal ? EndColors.glassCard : null,
          border: minimal
              ? Border.all(color: spec.accentA.withValues(alpha: 0.55), width: 1.3)
              : (ip ? Border.all(color: GlassBorder.ipBorderColor(spec), width: 1.4) : null),
          boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 10)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SelectableText(text,
                style: TextStyle(fontSize: 14, color: EndColors.userBubbleText, height: 1.5)),
            const SizedBox(height: 4),
            // v1.7.2：右下角三点菜单
            PopupMenuButton<String>(
              tooltip: '消息操作',
              padding: EdgeInsets.zero,
              iconSize: 16,
              icon: Icon(Icons.more_horiz, size: 16, color: EndColors.userBubbleText.withValues(alpha: 0.7)),
              color: EndColors.overlayBase,
              onSelected: (v) => _onMessageAction(v, index, isUser: true),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.edit_outlined, size: 18), title: Text('重新编辑', style: TextStyle(fontSize: 13)))),
                const PopupMenuItem(value: 'quote', child: ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.format_quote_outlined, size: 18), title: Text('引用', style: TextStyle(fontSize: 13)))),
                const PopupMenuItem(value: 'delete', child: ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline, size: 18, color: Color(0xFFCF6679)),
                  title: Text('删除', style: TextStyle(fontSize: 13, color: Color(0xFFCF6679))))),
                const PopupMenuItem(value: 'batch', child: ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.checklist_rtl, size: 18), title: Text('批量删除', style: TextStyle(fontSize: 13)))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 云端生成中的占位气泡（三个呼吸点，只在发送期间存在，开销极低）
  Widget _thinkingBubble(EndThemeSpec spec) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: EndColors.glassCard.withValues(alpha: 0.75),
          border: Border.all(color: spec.accentA.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ThinkingDots(color: EndColors.accentStrong),
            const SizedBox(width: 8),
            Text('正在思考', style: TextStyle(fontSize: 12, color: EndColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _assistantBubble(String text, String language, EndThemeSpec spec, int index) {
    final blocks = extractCodeBlocks(text);
    if (blocks.isEmpty) {
      // 液态玻璃：ClipRRect + BackdropFilter 模糊后方星空背景
      return Align(
        alignment: Alignment.centerLeft,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10, right: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: EndColors.glassCard,
                border: Border.all(
                  color: EndTheme.instance.isIpStyle
                      ? GlassBorder.ipBorderColor(spec).withValues(alpha: 0.55)
                      : spec.accentA.withValues(alpha: 0.18),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(text, style: EndText.bodySecondary.copyWith(color: EndColors.aiBodyText)),
                  const SizedBox(height: 4),
                  _assistantMenu(spec, index),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final children = <Widget>[];
    var cursor = 0;
    for (final b in blocks) {
      final start = text.indexOf('```', cursor);
      if (start > cursor) {
        children.add(Container(
          margin: const EdgeInsets.only(bottom: 10, right: 40),
          child: SelectableText(text.substring(cursor, start), style: EndText.bodySecondary.copyWith(color: EndColors.aiBodyText)),
        ));
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 10, right: 40),
        child: CodeView(
          code: b.code,
          lang: b.lang,
          onEditIde: () => _editInIde(b.code, b.lang),
          onExport: () => _exportCode(b.code, b.lang),
        ),
      ));
      cursor = start + 6 + b.lang.length + 1 + b.code.length;
    }
    if (cursor < text.length) {
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 10, right: 40),
        child: SelectableText(text.substring(cursor), style: EndText.bodySecondary.copyWith(color: EndColors.aiBodyText)),
      ));
    }
    // v1.7.2：AI 消息末尾加三点菜单
    children.add(_assistantMenu(spec, index));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  /// AI 消息三点菜单（重新回答/引用/删除/批量删除）
  Widget _assistantMenu(EndThemeSpec spec, int index) {
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<String>(
        tooltip: '消息操作',
        padding: EdgeInsets.zero,
        iconSize: 16,
        icon: Icon(Icons.more_horiz, size: 16, color: EndColors.textTertiary),
        color: EndColors.overlayBase,
        onSelected: (v) => _onMessageAction(v, index, isUser: false),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'regenerate', child: ListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.refresh_rounded, size: 18), title: Text('重新回答', style: TextStyle(fontSize: 13)))),
          const PopupMenuItem(value: 'quote', child: ListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.format_quote_outlined, size: 18), title: Text('引用', style: TextStyle(fontSize: 13)))),
          const PopupMenuItem(value: 'delete', child: ListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_outline, size: 18, color: Color(0xFFCF6679)),
            title: Text('删除', style: TextStyle(fontSize: 13, color: Color(0xFFCF6679))))),
          const PopupMenuItem(value: 'batch', child: ListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.checklist_rtl, size: 18), title: Text('批量删除', style: TextStyle(fontSize: 13)))),
        ],
      ),
    );
  }

  // ---------- 代码运行引导 ----------
  /// 手机端不内置编译器，点击运行：复制代码并引导到本地/电脑编译
  /// 导出代码文件（SAF）
  Future<void> _exportCode(String code, String lang) async {
    try {
      final path = await exportCodeFile(code, lang: lang, baseName: '末影box_代码');
      if (path == null) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出：$path')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('导出失败：$e')));
      }
    }
  }

  /// 跳转 IDE 工作台继续编辑
  void _editInIde(String code, String lang) {
    Navigator.push(context, fadeRoute(IdePage(initialCode: code, initialLang: lang)));
  }

  // ---------- 底部输入区 ----------
  Widget _buildInputArea(Conversation c) {
    final spec = _theme.spec;
    return GlassBorder.wrap(
      context: context,
      radius: 14,
      borderWidth: 1.6,
      blur: 12,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  if (WorkModeX.fromId(c.workMode) != WorkMode.guide)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: EndChip(
                        label: '不使用模板',
                        selected: c.templateId == kNoTemplate,
                        onTap: _sending ? null : () => _switchTemplate(kNoTemplateObj),
                      ),
                    ),
                  for (final t in templatesOf(WorkModeX.fromId(c.workMode), _storage.customTemplates))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: EndChip(
                        label: t.isCustom ? '${t.name} ✦' : t.name,
                        selected: c.templateId == t.id,
                        onTap: _sending ? null : () => _switchTemplate(t),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PopupMenuButton<String>(
                  enabled: !_sending,
                  tooltip: '快捷补充提示词',
                  color: EndColors.overlayBase,
                  onSelected: (v) {
                    _input.text = v;
                    _input.selection = TextSelection.collapsed(offset: v.length);
                  },
                  itemBuilder: (_) => [
                    for (final p in _quickPrompts)
                      PopupMenuItem(value: p, child: Text(p, style: TextStyle(fontSize: 13.5, color: EndColors.textPrimary))),
                  ],
                  child: Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: spec.accentA.withValues(alpha: 0.4)),
                      color: spec.accentA.withValues(alpha: 0.06),
                    ),
                    child: Icon(Icons.bolt_rounded, color: spec.accentB, size: 20),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _input,
                    enabled: !_sending,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 13.5, color: EndColors.textPrimary),
                    decoration: const InputDecoration(hintText: '描述编程内容，或输入补充要求…'),
                  ),
                ),
                const SizedBox(width: 8),
                GlowButton(
                  label: '',
                  icon: Icons.send_rounded,
                  width: 46,
                  height: 42,
                  loading: _sending,
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
            const SizedBox(height: 6),
            // 思考强度：6 档磁吸拖动条（纯自绘，安卓 12 稳定显示）
            ThinkingBar(
              value: c.temperature,
              enabled: !_sending,
              compact: true,
              onChanged: (v) {
                c.temperature = v;
                _storage.saveConversation(c);
                setState(() {});
              },
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 消息三点菜单操作（v1.7.2 重写版）----------
  /// visible 索引 → c.messages 真实索引
  int _realIndex(int visibleIndex) {
    final c = conv!;
    final visible = c.messages.where((m) => m.role != 'system').toList();
    final target = visible[visibleIndex];
    return c.messages.indexOf(target);
  }

  Future<void> _onMessageAction(String action, int visibleIndex, {required bool isUser}) async {
    final c = conv;
    if (c == null) return;
    final realIdx = _realIndex(visibleIndex);
    final msg = c.messages[realIdx];

    switch (action) {
      case 'delete':
        c.messages.removeAt(realIdx);
        await _storage.saveConversation(c);
        setState(() {});
        break;
      case 'batch':
        setState(() {
          _batchMode = true;
          _selectedMsgIndices.clear();
          _selectedMsgIndices.add(visibleIndex);
        });
        break;
      case 'quote':
        final quoteText = msg.content.length > 200 ? '${msg.content.substring(0, 200)}…' : msg.content;
        _input.text = _input.text.isEmpty ? '> $quoteText\n\n' : '${_input.text}\n> $quoteText\n';
        break;
      case 'edit':
        // 重新编辑：把用户消息填回输入框，删除该消息及之后的所有消息
        _input.text = msg.content;
        c.messages.removeRange(realIdx, c.messages.length);
        await _storage.saveConversation(c);
        setState(() {});
        break;
      case 'regenerate':
        // 重新回答：删除该 AI 消息，找到前面最近的用户消息，重新发送
        if (isUser) return;
        c.messages.removeAt(realIdx);
        // 找删除位置前最近的用户消息
        int? userIdx;
        for (var i = realIdx - 1; i >= 0; i--) {
          if (c.messages[i].role == 'user') { userIdx = i; break; }
        }
        if (userIdx == null) {
          await _storage.saveConversation(c);
          setState(() {});
          return;
        }
        final userText = c.messages[userIdx].content;
        // 删除该用户消息（_send 会重新添加）
        c.messages.removeAt(userIdx);
        await _storage.saveConversation(c);
        setState(() {});
        // 重新发送
        _input.text = userText;
        _send();
        break;
    }
  }

  /// 批量删除
  Future<void> _deleteBatch(List<ChatMessage> visible) async {
    final c = conv;
    if (c == null) return;
    final toRemove = _selectedMsgIndices.map((i) => visible[i]).toSet();
    c.messages.removeWhere((m) => toRemove.contains(m));
    await _storage.saveConversation(c);
    setState(() {
      _batchMode = false;
      _selectedMsgIndices.clear();
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已删除 ${toRemove.length} 条消息')));
    }
  }

  // ---------- 逻辑 ----------
  Future<void> _switchTemplate(AiTemplate t) async {
    final c = conv;
    if (c == null) return;
    c.systemPrompt = t.prompt;
    c.templateId = t.id;
    if (t.id == kNoTemplate) {
      c.messages.removeWhere((m) => m.role == 'system');
    } else {
      final system = c.messages.where((m) => m.role == 'system').toList();
      if (system.isEmpty) {
        c.messages.insert(0, ChatMessage(role: 'system', content: t.prompt, time: DateTime.now()));
      } else {
        system.first.content = t.prompt;
      }
    }
    await _storage.saveConversation(c);
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已切换模板：${t.name}')));
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final c = conv;
    if (c == null) return;

    // 本地模型：走离线推理（不消耗 Token、无扣费）
    if (c.modelSource == 'local') {
      await _sendLocal(c, text);
      return;
    }

    // 会话级模型：优先匹配本会话绑定的已保存 API（apiId → provider），找不到退回全局选中 API
    final cfg = c.apiId.isNotEmpty
        ? (_storage.apiById(c.apiId) ?? _storage.apiOf(c.provider) ?? _storage.selectedApi)
        : (_storage.apiOf(c.provider) ?? _storage.selectedApi);
    if (cfg == null || cfg.apiKey.isEmpty) {
      _showApiWarning();
      return;
    }

    setState(() {
      _sending = true;
      _input.clear();
    });
    _scrollToBottom();

    c.messages.add(ChatMessage(role: 'user', content: text, time: DateTime.now()));
    setState(() {}); // 立即回显，避免等待期间界面像卡住
    _scrollToBottom();

    final temperature = c.temperature.clamp(0.0, 2.0);

    try {
      // 完整上下文 + 接近窗口时自动压缩
      final ctxMessages = await ContextCompactor.build(
        conv: c,
        api: cfg,
        cloud: true,
        windowTokens: 64000,
        keepRecent: 12,
      );
      final result = await DeepSeekService.instance.chatCompletion(
        api: cfg,
        messages: ctxMessages,
        language: c.language,
        temperature: temperature,
      );
      if (!mounted) return;
      c.messages.add(ChatMessage(role: 'assistant', content: result.content, time: DateTime.now()));
      c.addUsage(result.usage);
      await _storage.saveConversation(c);
      await _storage.addGlobalUsage(result.usage);
      setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('生成失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  /// 本地模型离线对话：流式生成、不产生云端用量
  Future<void> _sendLocal(Conversation c, String text) async {
    final local = LocalModelService.instance;
    if (local.engine == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('本地模型未加载，请到「设置 → 本地模型」下载并加载'),
          action: SnackBarAction(label: '去设置', onPressed: _openSettingsFromChat),
        ));
      }
      return;
    }
    setState(() {
      _sending = true;
      _input.clear();
    });
    _scrollToBottom();
    c.messages.add(ChatMessage(role: 'user', content: text, time: DateTime.now()));
    setState(() {});
    _scrollToBottom();

    final sb = StringBuffer();
    final assistant = ChatMessage(role: 'assistant', content: '', time: DateTime.now());
    c.messages.add(assistant);
    final info = LocalModelService.instance.byId(c.modelName) ??
        LocalModelService.instance.allModels.firstOrNull;
    if (info == null) {
      c.messages.remove(assistant);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('未找到本地模型，请到设置页检查')));
      }
      return;
    }
    try {
      final ctxMessages = await ContextCompactor.build(
        conv: c,
        cloud: false,
        windowTokens: 4096,
        reserveTokens: 800,
        keepRecent: 10,
      );
      final reply = await local.complete(
        info: info,
        messages: [
          for (final m in ctxMessages)
            if (m.role != 'system') {'role': m.role, 'content': m.content},
        ],
        systemPrompt: c.usesTemplate ? c.systemPrompt : '',
        temperature: c.temperature.clamp(0.0, 2.0),
        onDelta: (delta) {
          sb.write(delta);
          if (mounted) {
            setState(() {
              assistant.content = sb.toString();
            });
            _scrollToBottom();
          }
        },
      );
      if (mounted) setState(() => assistant.content = reply);
      await _storage.saveConversation(c);
    } catch (e) {
      if (mounted) {
        c.messages.remove(assistant);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('本地推理失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  void _openSettingsFromChat() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );
  }

  Future<void> _clearContext() async {
    final c = conv;
    if (c == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('清空上下文？'),
        content: Text('将删除本对话的全部问答消息与代码，但保留提示词模板。Token 统计也会清零。',
            style: TextStyle(color: EndColors.textSecondary, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('清空', style: TextStyle(color: EndColors.error))),
        ],
      ),
    );
    if (ok == true) {
      c.messages.removeWhere((m) => m.role != 'system');
      c.totalPromptTokens = 0;
      c.totalCompletionTokens = 0;
      c.totalCost = 0.0;
      await _storage.saveConversation(c);
      if (mounted) setState(() {});
    }
  }

  Future<void> _rename() async {
    final c = conv;
    if (c == null) return;
    final controller = TextEditingController(text: c.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('重命名对话'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: '标题')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('取消')),
          GlowButton(label: '保存', height: 36, width: 80, onPressed: () => Navigator.pop(context, controller.text.trim())),
        ],
      ),
    );
    if (newTitle != null && newTitle.isNotEmpty) {
      c.title = newTitle;
      await _storage.saveConversation(c);
      if (mounted) setState(() {});
    }
    controller.dispose();
  }

  void _showApiWarning() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('请先在设置中填写 API Key'),
        action: SnackBarAction(
          label: '去设置',
          textColor: EndColors.textPrimary,
          onPressed: () => Navigator.push(context, fadeRoute(const SettingsPage())),
        ),
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }
}

/// 三个呼吸小点：单一 AnimationController 驱动整组透明度，无常驻开销
class _ThinkingDots extends StatefulWidget {
  const _ThinkingDots({required this.color});
  final Color color;

  @override
  State<_ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<_ThinkingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(
                      alpha: 0.28 + 0.62 * _wave(i),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  double _wave(int i) {
    final t = (_c.value + i * 0.22) % 1.0;
    // 0→1→0 的回弹
    return t < 0.5 ? (t * 2) : (2 - t * 2);
  }
}
