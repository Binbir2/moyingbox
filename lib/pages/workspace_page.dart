import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/ai_template.dart';
import '../models/api_config.dart';
import '../models/conversation.dart';
import '../services/code_share.dart';
import '../services/context_compactor.dart';
import '../services/deepseek_service.dart';
import '../services/local_engine.dart';
import '../services/local_model_service.dart';
import '../services/storage_service.dart';
import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/code_view.dart';
import '../widgets/custom_dock.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/model_mode_panel.dart';
import '../widgets/starfield_background.dart';
import '../widgets/thinking_bar.dart';
import 'ide_page.dart';
import 'settings_page.dart';

/// 横屏三栏工作台（22% | 48% | 30%）
/// 左：对话列表（重命名/删除/设置）｜中：对话消息流｜右：代码成果 + 输入面板
class WorkspacePage extends StatefulWidget {
  const WorkspacePage({super.key});

  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage> {
  final _storage = StorageService.instance;
  final _theme = EndTheme.instance;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  Conversation? _conv;
  bool _sending = false;
  String _attachedName = '';
  String _attachedContent = '';

  static const _quickPrompts = [
    '优化代码并增加注释',
    '增加异常处理',
    '改用递归写法',
    '指出代码可能的错误',
    '解释这段代码的思路',
  ];

  /// 当前对话是否为普通对话模式（隐藏语言与代码成果面板）
  bool get _isNormalMode {
    final c = _conv;
    return c == null || WorkModeX.fromId(c.workMode) == WorkMode.normal;
  }

  @override
  void initState() {
    super.initState();
    _conv = _storage.currentConversation;
    if (_conv == null && _storage.conversations.isNotEmpty) {
      _conv = _storage.conversations.first;
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // =============== 布局 ===============
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _theme,
        builder: (context, _) {
          return Stack(
            children: [
              // 动态渐变背景
              Positioned.fill(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  decoration: BoxDecoration(gradient: endBackgroundGradient(_theme.spec)),
                ),
              ),
              StarfieldBackground(
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 22, child: _buildSidebar()),
                        const SizedBox(width: 14),
                        // 普通对话模式：右栏只保留输入发送区（不再整体隐藏，修复横屏发送框丢失）
                        Expanded(flex: _isNormalMode ? 60 : 48, child: _buildChatPanel()),
                        const SizedBox(width: 14),
                        Expanded(flex: 30, child: _buildRightPanel()),
                      ],
                    ),
                  ),
                ),
              ),
              // 自定义控件悬浮模式（Stack 顶层，可拖动）
              CustomDockFloating(conversation: _conv),
            ],
          );
        },
      ),
    );
  }

  // =============== 左栏 ===============
  Widget _buildSidebar() {
    final spec = _theme.spec;
    final convs = List<Conversation>.from(_storage.conversations);
    final api = _storage.selectedApi;

    // 矮屏（横屏 360dp）收紧间距，底部按钮不再被挤出
    final short = MediaQuery.sizeOf(context).height < 430;
    final pad = short ? 10.0 : 14.0;
    final gapBig = short ? 8.0 : 14.0;
    final gapSmall = short ? 6.0 : 10.0;

    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassSide,
      child: Padding(
        padding: EdgeInsets.all(pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GradientTitle('末影box', size: 18),
            SizedBox(height: gapSmall),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(context, fadeRoute(const IdePage())),
              icon: const Icon(Icons.code_rounded, size: 16),
              label: const Text('IDE 工作台'),
              style: OutlinedButton.styleFrom(
                foregroundColor: EndColors.textPrimary,
                side: BorderSide(color: EndColors.borderInner),
                minimumSize: Size(double.infinity, short ? 32 : 38),
              ),
            ),
            SizedBox(height: gapBig),
            GlowButton(
              label: '新建对话',
              icon: Icons.add_rounded,
              height: short ? 36 : 42,
              onPressed: _sending ? null : _createConversation,
            ),
            SizedBox(height: gapBig),
            // API 显示
            _apiStrip(spec, api),
            SizedBox(height: gapSmall),
            // 对话列表
            Expanded(
              child: convs.isEmpty
                  ? Center(
                      child: Text('暂无对话，点击上方新建', style: TextStyle(color: EndColors.textTertiary, fontSize: 12.5)),
                    )
                  : ListView.builder(
                      itemCount: convs.length,
                      itemBuilder: (context, i) {
                        final c = convs[i];
                        final active = c.id == _conv?.id;
                        return _chatListItem(c, active, spec);
                      },
                    ),
            ),
            SizedBox(height: gapSmall),
            // 底部操作：v1.7.2 移除「界面主题设置」独立入口，统一并入「设置」
            _footBtn(spec, Icons.settings_outlined, '设置', _openSettings),
            const SizedBox(height: 4),
            _footBtn(spec, Icons.open_in_new_rounded, '前往平台查余额', _openPlatform),
          ],
        ),
      ),
    );
  }

  Widget _apiStrip(EndThemeSpec spec, ApiConfig? api) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: spec.accentA.withValues(alpha: 0.08),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.dns_rounded, size: 15, color: spec.accentB),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              api == null
                  ? '未配置 API'
                  : api.apiKey.isEmpty
                      ? '${api.name}（未填 Key）'
                      : '${api.name} · ${api.model}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: EndColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chatListItem(Conversation c, bool active, EndThemeSpec spec) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        color: active ? spec.accentA.withValues(alpha: 0.16) : Colors.transparent,
        border: Border.all(
          color: active ? spec.accentA : Colors.transparent,
          width: 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _conv = c),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: active ? spec.accentA : EndColors.textSecondary,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${WorkModeX.fromId(c.workMode).label} · ${c.language}',
                      style: TextStyle(fontSize: 11, color: EndColors.textTertiary),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                color: EndColors.overlayBase,
                icon: Icon(Icons.more_vert_rounded, size: 16, color: EndColors.textTertiary),
                onSelected: (v) {
                  if (v == 'rename') _renameConversation(c);
                  if (v == 'delete') _deleteConversation(c);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('重命名')),
                  PopupMenuItem(value: 'delete', child: Text('删除', style: TextStyle(color: EndColors.error))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footBtn(EndThemeSpec spec, IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: spec.accentA.withValues(alpha: 0.35)),
          color: spec.accentA.withValues(alpha: 0.06),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: spec.accentA),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12.5,
                    color: EndColors.textPrimary,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =============== 中栏 ===============
  Widget _buildChatPanel() {
    final c = _conv;
    final spec = _theme.spec;

    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassMid,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: spec.accentA.withValues(alpha: 0.15))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c == null
                            ? '未选择对话'
                            : _isNormalMode
                                ? c.title
                                : '${c.title} · ${c.language}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: spec.textMain,
                        ),
                      ),
                    ),
                  ],
                ),
                if (c != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      // 模型选择器（迁移自右侧面板）：点击展开模型/模式抽屉
                      Flexible(
                        child: GestureDetector(
                        onTap: _sending ? null : () => _pickModelSheet(c),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: spec.accentA.withValues(alpha: 0.10),
                            border: Border.all(color: spec.accentA.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(c.modelSource == 'local' ? Icons.phonelink_rounded : Icons.cloud_rounded,
                                  size: 12, color: spec.accentA),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _modelSummary(c),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: spec.accentA, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Icon(Icons.unfold_more_rounded, size: 12, color: EndColors.textTertiary),
                            ],
                          ),
                        ),
                      ),
                      ),
                      const SizedBox(width: 8),
                      // 对话模式标签
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: EndColors.glassInput,
                          border: Border.all(color: EndColors.borderInner),
                        ),
                        child: Text(
                          _modeLabel(c),
                          style: TextStyle(fontSize: 10.5, color: EndColors.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const Spacer(),
                      // v1.7.2：移除「迭代_xxx」标签（不再在主界面显示迭代名）
                    ],
                  ),
                ],
              ],
            ),
          ),
          // 消息流
          Expanded(
            child: c == null
                ? _emptyState('在左侧新建或选择一个对话')
                : c.messages.where((m) => m.role != 'system').isEmpty
                    ? _emptyState('在右侧输入你的编程需求')
                    : Builder(builder: (_) {
                        final visible = c.messages.where((m) => m.role != 'system').toList();
                        return ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.all(18),
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final m = visible[i];
                            return MessageFadeIn(
                              enabled: _theme.animations,
                              child: m.role == 'user'
                                  ? _userBubble(m.content, spec)
                                  : _assistantBubble(m.content, spec, c.language),
                            );
                          },
                        );
                      }),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(String hint) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.auto_awesome_mosaic_outlined, size: 48, color: Color(0x338E7BB5)),
          const SizedBox(height: 12),
          Text(hint, style: TextStyle(color: EndColors.textTertiary, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _userBubble(String text, EndThemeSpec spec) {
    final minimal = EndTheme.instance.isMinimal;
    final ip = EndTheme.instance.isIpStyle && MediaQuery.sizeOf(context).height >= 470;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, left: 56),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: GlassBorder.ipBubbleRadius(spec, isUser: true),
          // 极简：白底 + 主题细边框 + 深字；玻璃：主题渐变底 + 深字；IP：渐变底 + IP 专属描边
          gradient: minimal ? null : spec.gradient,
          color: minimal ? EndColors.glassCard : null,
          border: minimal
              ? Border.all(color: spec.accentA.withValues(alpha: 0.55), width: 1.3)
              : (ip ? Border.all(color: GlassBorder.ipBorderColor(spec), width: 1.4) : null),
          boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 10)],
        ),
        child: SelectableText(
          text,
          style: TextStyle(fontSize: 14, color: EndColors.userBubbleText, height: 1.5),
        ),
      ),
    );
  }

  Widget _assistantBubble(String text, EndThemeSpec spec, String language) {
    final blocks = extractCodeBlocks(text);
    if (blocks.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, right: 56),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: GlassBorder.ipBubbleRadius(spec, isUser: false),
            color: EndColors.glassCard,
            border: Border.all(
              color: EndTheme.instance.isIpStyle
                  ? GlassBorder.ipBorderColor(spec).withValues(alpha: 0.55)
                  : spec.accentA.withValues(alpha: 0.18),
            ),
          ),
          child: SelectableText(text, style: EndText.bodySecondary),
        ),
      );
    }

    final children = <Widget>[];
    var cursor = 0;
    for (final b in blocks) {
      final start = text.indexOf('```', cursor);
      if (start > cursor) {
        children.add(Container(
          margin: const EdgeInsets.only(bottom: 10, right: 48),
          child: SelectableText(
            text.substring(cursor, start),
            style: EndText.bodySecondary.copyWith(color: EndColors.textSecondary),
          ),
        ));
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 12, right: 8),
        child: CodeView(
          code: b.code,
          lang: b.lang,
          onEditIde: () => _editInIde(b.code, b.lang),
          onExport: () => _saveCode(b.code, b.lang),
        ),
      ));
      cursor = start + 6 + b.lang.length + 1 + b.code.length;
    }
    if (cursor < text.length) {
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 10, right: 48),
        child: SelectableText(
          text.substring(cursor),
          style: EndText.bodySecondary.copyWith(color: EndColors.textSecondary),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  // =============== 右栏 ===============
  Widget _buildRightPanel() {
    final c = _conv;
    final spec = _theme.spec;
    final ip = EndTheme.instance.isIpStyle;

    // 普通对话模式：仅保留自定义控件卡 + 参数卡 + 输入卡（发送框常驻）；IP 主题上方展示立绘
    if (_isNormalMode) {
      return GlassBorder.wrap(
        context: context,
        glassColor: EndColors.glassSide,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 卡片区可滚动：矮屏（横屏 360dp）内容不被裁切，输入框始终常驻底部
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: CustomDockCard(conversation: c),
                    ),
                    if (ip) _buildIpCharacter(spec, expanded: false),
                    // 卡2：参数小框（思考强度铺满一行 + 模板/附带）
                    _buildParamCard(c, spec),
                  ],
                ),
              ),
            ),
            // 卡3：输入小框
            _buildInputCard(c, spec),
          ],
        ),
      );
    }

    final preview = _currentCode(c);

    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassSide,
      child: Builder(builder: (context) {
        // 矮屏（横屏 360dp）：卡片区可滚动 + 代码区固定高，避免纵向裁切
        final short = MediaQuery.sizeOf(context).height < 520;
        final dock = Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: CustomDockCard(conversation: c),
        );
        final charActor = ip ? _buildIpCharacter(spec, expanded: false) : null;
        final title = Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: spec.accentA.withValues(alpha: 0.15))),
          ),
          child: Row(
            children: [
              Icon(Icons.inventory_2_outlined, size: 16, color: spec.accentB),
              const SizedBox(width: 8),
              Text('代码成果',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: spec.textMain)),
            ],
          ),
        );
        final codeArea = _buildCodeArea(preview?.code, preview?.lang, spec);
        final paramCard = _buildParamCard(c, spec);
        final inputCard = _buildInputCard(c, spec);

        if (short) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      dock,
                      if (charActor != null) charActor,
                      title,
                      SizedBox(height: 300, child: codeArea),
                      paramCard,
                    ],
                  ),
                ),
              ),
              inputCard,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            dock,
            if (charActor != null) charActor,
            title,
            Expanded(child: codeArea),
            paramCard,
            inputCard,
          ],
        );
      }),
    );
  }


  /// 代码输出区（工具行 + 代码预览 + 编译引导控制台）
  Widget _buildCodeArea(String? code, String? lang, EndThemeSpec spec) {
    final l = lang ?? 'Python';
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(builder: (context, box) {
            final dense = box.maxWidth < 340;
            return Row(
              children: [
                _toolBtn(spec, Icons.copy_rounded, '复制', code != null, () => _copyCode(code!),
                    dense: dense),
                const SizedBox(width: 8),
                _toolBtn(spec, Icons.edit_note_rounded, '在IDE中编辑', code != null,
                    () => _editInIde(code!, l), dense: dense),
                const SizedBox(width: 8),
                _toolBtn(spec, Icons.outbox_rounded, '导出代码文件', code != null,
                    () => _saveCode(code!, l), dense: dense),
              ],
            );
          }),
          const SizedBox(height: 12),
          Expanded(
            child: code == null
                ? Center(
                    child: Text('暂无生成代码\n生成代码后将在此预览',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: EndColors.textTertiary, fontSize: 12.5)),
                  )
                : SingleChildScrollView(
                    child: CodeView(code: code, lang: l),
                  ),
          ),
          const SizedBox(height: 12),
          Expanded(
            flex: 2,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: EndColors.codeBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: spec.accentA.withValues(alpha: 0.2)),
              ),
              child: _buildConsole(spec),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsole(EndThemeSpec spec) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('> 手机端未内置编译器（在线执行服务已移除，不再出现连接失败）',
              style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: spec.accentB)),
          const SizedBox(height: 8),
          Text(
            '代码已自动复制到剪贴板。\n'
            '· 电脑：粘贴到 Dev-C++ / VS Code + GCC 编译运行\n'
            '· 手机：安装 Termux，g++ 编译运行\n'
            '· Windows 桌面版将内置本地编译，无需在线服务',
            style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: EndColors.textSecondary, height: 1.7),
          ),
        ],
      ),
    );
  }

  // =============== IP 主题立绘（右侧常驻） ===============
  Widget _buildIpCharacter(EndThemeSpec spec, {required bool expanded}) {
    final asset = switch (EndTheme.instance.uiStyle) {
      UiStyle.roco => 'assets/themes/roco_kingdom/char.png',
      UiStyle.endfield => 'assets/themes/end_field/char.png',
      _ => 'assets/themes/luotianyi/char.png',
    };
    final tagline = switch (EndTheme.instance.uiStyle) {
      UiStyle.roco => '黄昏森林 · 王国城堡',
      UiStyle.endfield => '废墟终端 · 战术中枢',
      _ => '舞台光束 · 歌行四方',
    };
    final border = GlassBorder.ipBorderColor(spec);
    return Container(
      height: expanded ? null : 110,
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border.withValues(alpha: 0.75), width: 1.4),
        boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 14)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(asset, fit: BoxFit.cover, alignment: const Alignment(0, -0.12)),
          // 底部渐隐遮罩，保证徽章与文字对比度
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xB0060A10)],
              ),
            ),
          ),
          // 主题名徽章
          Positioned(
            top: 8,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: const Color(0xCC0A0F18),
                border: Border.all(color: border.withValues(alpha: 0.6), width: 1),
              ),
              child: Text(
                spec.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: border.withValues(alpha: 0.9),
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          // 底部说明
          Positioned(
            bottom: 7,
            right: 10,
            child: Text(
              tagline,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: 0.85),
                letterSpacing: 0.4,
                shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolBtn(EndThemeSpec spec, IconData icon, String label, bool enabled, VoidCallback onTap,
      {bool dense = false}) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 7 : 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: spec.gradient,
          boxShadow: enabled ? [BoxShadow(color: spec.glowColor, blurRadius: 10)] : null,
        ),
        child: dense
            ? Tooltip(
                message: label,
                waitDuration: const Duration(milliseconds: 600),
                child: Icon(icon,
                    size: 15, color: enabled ? spec.btnText : spec.btnText.withValues(alpha: 0.6)),
              )
            : Row(
                children: [
                  Icon(icon, size: 14, color: enabled ? spec.btnText : spec.btnText.withValues(alpha: 0.6)),
                  const SizedBox(width: 4),
                  Text(label, style: TextStyle(fontSize: 12, color: enabled ? spec.btnText : spec.btnText.withValues(alpha: 0.6), fontWeight: FontWeight.w600)),
                ],
              ),
      ),
    );
  }

  /// 参数小框（独立卡片）：思考强度独占一行铺满，语言/模板/附带次行
  Widget _buildParamCard(Conversation? c, EndThemeSpec spec) {
    final mode = c == null ? WorkMode.normal : WorkModeX.fromId(c.workMode);
    final template = c == null
        ? kNoTemplateObj
        : templateById(c.templateId, _storage.customTemplates, fallbackMode: mode);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: EndColors.glassCard.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
        boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 12, spreadRadius: -8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 第一行：思考强度（6 档磁吸拖动条）
          ThinkingBar(
            value: c?.temperature ?? 0.7,
            enabled: !_sending,
            onChanged: (v) {
              if (c != null) {
                c.temperature = v;
                _storage.saveConversation(c);
                setState(() {});
              }
            },
          ),
          const SizedBox(height: 8),
          // 第二行：语言（编程/引导模式）+ 模板 + 附带文件
          // 窄栏（横屏手机 ~230dp）自动拆成两行，避免右侧溢出压字
          LayoutBuilder(builder: (context, box) {
            final lang = mode != WorkMode.normal
                ? _dropdown<String>(
                    value: c?.language ?? languages.first.name,
                    items: languages.map((l) => l.name).toList(),
                    label: '语言',
                    onChanged: _sending ? null : (v) {
                      if (v != null && c != null) {
                        c.language = v;
                        _storage.saveConversation(c);
                        setState(() {});
                      }
                    },
                  )
                : null;
            final templatePill = GestureDetector(
                  onTap: _sending ? null : () => _pickTemplate(c),
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: template.id == kNoTemplate ? EndColors.glassInput : spec.accentA.withValues(alpha: 0.12),
                      border: Border.all(
                        color: template.id == kNoTemplate ? EndColors.borderInner : spec.accentA,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 13, color: spec.accentA),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(template.id == kNoTemplate ? '无模板' : template.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: template.id == kNoTemplate ? EndColors.textSecondary : spec.accentA)),
                        ),
                        Icon(Icons.unfold_more_rounded, size: 12, color: EndColors.textTertiary),
                      ],
                    ),
                  ),
                );
            final filePill = GestureDetector(
                  onTap: _sending ? null : _pickFile,
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: _attachedName.isNotEmpty ? spec.accentA.withValues(alpha: 0.15) : EndColors.glassInput,
                      border: Border.all(color: _attachedName.isNotEmpty ? spec.accentA : EndColors.borderInner),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.attach_file_rounded, size: 13, color: spec.accentA),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _attachedName.isNotEmpty ? _attachedName : '附带文件',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: _attachedName.isNotEmpty ? spec.accentA : EndColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
            final narrow = box.maxWidth < 340;
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (lang != null) ...[lang, const SizedBox(height: 8)],
                  templatePill,
                  const SizedBox(height: 8),
                  filePill,
                ],
              );
            }
            return Row(
              children: [
                if (lang != null) ...[lang, const SizedBox(width: 8)],
                Expanded(flex: 2, child: templatePill),
                const SizedBox(width: 8),
                Expanded(child: filePill),
              ],
            );
          }),
        ],
      ),
    );
  }

  /// 输入小框（独立卡片）：输入框 + 补充 / 发送
  Widget _buildInputCard(Conversation? c, EndThemeSpec spec) {
    final mode = c == null ? WorkMode.normal : WorkModeX.fromId(c.workMode);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: EndColors.glassCard.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.3)),
        boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 14, spreadRadius: -6)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 输入框（收窄高度）
          TextField(
            controller: _input,
            enabled: !_sending,
            minLines: 1,
            maxLines: 3,
            style: TextStyle(fontSize: 13.5, color: EndColors.inputText),
            decoration: InputDecoration(
              isDense: true,
              hintText: mode == WorkMode.normal ? '开始对话…' : '描述编程内容，或输入补充要求…',
            ),
          ),
          const SizedBox(height: 8),
          // 快捷补充 + 发送
          Row(
            children: [
              PopupMenuButton<String>(
                enabled: !_sending,
                tooltip: '快捷补充提示词',
                onSelected: (v) {
                  _input.text = v;
                  _input.selection = TextSelection.collapsed(offset: v.length);
                },
                itemBuilder: (_) => [
                  for (final p in _quickPrompts)
                    PopupMenuItem(value: p, child: Text(p, style: TextStyle(fontSize: 13, color: EndColors.textPrimary))),
                ],
                child: LayoutBuilder(builder: (context, box) {
                  final dense = MediaQuery.sizeOf(context).width < 900;
                  return Container(
                    padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: spec.accentA.withValues(alpha: 0.4)),
                    ),
                    child: dense
                        ? Tooltip(
                            message: '快捷补充',
                            child: Icon(Icons.bolt_rounded, size: 16, color: spec.accentA),
                          )
                        : Row(
                            children: [
                              Icon(Icons.bolt_rounded, size: 15, color: spec.accentA),
                              const SizedBox(width: 4),
                              Text('补充', style: TextStyle(fontSize: 12.5, color: spec.accentA)),
                            ],
                          ),
                  );
                }),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _sending
                  ? GlowButton(
                      label: '停止',
                      icon: Icons.stop_rounded,
                      height: 40,
                      onPressed: () {
                        // 停止生成：中断云端请求；本地流在 onDelta 检查取消标志
                        DeepSeekService.instance.cancel();
                        LocalModelEngineImpl.cancelRequested = true;
                        if (mounted) setState(() => _sending = false);
                      },
                    )
                  : GlowButton(
                      label: '发送',
                      icon: Icons.send_rounded,
                      height: 40,
                      loading: _sending,
                      onPressed: _send,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 模板选择：底部抽屉（引导模式强制模板，普通对话无内置）
  Future<void> _pickTemplate(Conversation? c) async {
    if (c == null) return;
    final mode = WorkModeX.fromId(c.workMode);
    final allowNone = mode != WorkMode.guide;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 280),
        reverseDuration: Duration(milliseconds: 220),
      ),
      builder: (_) => TemplatePickSheet(
        mode: mode,
        customs: _storage.customTemplates,
        currentId: c.templateId,
        allowNone: allowNone,
      ),
    );
    if (picked == null) return;
    // 引导模式不允许「不使用模板」：若返回无模板则回退第一个引导模板
    var id = picked;
    if (!allowNone && id == kNoTemplate) {
      id = templateById(null, _storage.customTemplates, fallbackMode: mode).id;
    }
    final t = templateById(id, _storage.customTemplates, fallbackMode: mode);
    c.templateId = t.id;
    c.systemPrompt = t.prompt;
    if (t.id == kNoTemplate) {
      c.messages.removeWhere((m) => m.role == 'system');
    } else if (c.messages.isNotEmpty && c.messages.first.role == 'system') {
      c.messages.first.content = t.prompt;
    } else {
      c.messages.insert(0, ChatMessage(role: 'system', content: t.prompt, time: DateTime.now()));
    }
    await _storage.saveConversation(c);
    if (mounted) setState(() {});
  }

  /// 当前会话模型摘要（输入区上方与头部共用）
  String _modelSummary(Conversation? c) {
    if (c == null) return '未选择对话';
    if (c.modelSource == 'local') {
      final m = LocalModelService.instance.byId(c.modelName);
      return m == null ? '本地模型' : '本地 · ${m.name}${m.paramsLabel.isNotEmpty ? ' · ${m.paramsLabel}' : ''}';
    }
    final provider = switch (c.provider) {
      'qwen' => '千问',
      'zhipu' => '智谱',
      _ => 'DeepSeek',
    };
    // 会话绑定优先：apiId → provider 匹配 → 全局选中
    final api = c.apiId.isNotEmpty
        ? (_storage.apiById(c.apiId) ?? _storage.apiOf(c.provider) ?? _storage.selectedApi)
        : (_storage.apiOf(c.provider) ?? _storage.selectedApi);
    final model = c.modelName.isNotEmpty ? c.modelName : (api?.model ?? 'deepseek-chat');
    return '$provider · $model';
  }

  /// 模式标签（对话名称下方）：普通对话 / 编程模式 · Python / 引导模式 · C++
  String _modeLabel(Conversation c) {
    final m = WorkModeX.fromId(c.workMode);
    if (m == WorkMode.normal) return '普通对话';
    return '${m.label} · ${c.language}';
  }

  /// 根据本轮用户提问生成迭代名（取 12~18 个有效字符）
  String _buildIterationName(String question) {
    var clean = question.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return '迭代_新对话';
    // 去掉可能的文件内容前缀，取需求主干
    if (clean.length > 24) {
      final idx = clean.indexOf('需求：');
      if (idx >= 0) clean = clean.substring(idx + 3);
    }
    clean = clean.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final len = clean.length;
    final take = len <= 12 ? len : (len <= 18 ? len : 14);
    var name = clean.substring(0, take);
    return '迭代_$name';
  }

  /// 模型与模式选择：底部抽屉复用 ModelModePanel
  Future<void> _pickModelSheet(Conversation? c) async {
    if (c == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 280),
        reverseDuration: Duration(milliseconds: 220),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.82,
        child: GlassBorder.wrap(
          context: context,
          glassColor: EndColors.overlayBase,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GradientTitle('模型与模式', size: 16),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: EndColors.glassInput,
                          border: Border.all(color: EndColors.borderInner),
                        ),
                        child: Text('完成', style: TextStyle(fontSize: 12.5, color: EndColors.textPrimary, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('会话内随时切换模型与模式，不影响其他对话',
                    style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
                const SizedBox(height: 10),
                Expanded(
                  child: SingleChildScrollView(
                    child: ModelModePanel(
                      conv: c,
                      enabled: true,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _dropdown<T>({
    required T value,
    required List<T> items,
    required String label,
    required ValueChanged<T?>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: EndColors.glassInput,
        border: Border.all(color: EndColors.borderInner),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label ', style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
          Flexible(
            child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isDense: true,
              isExpanded: true,
              dropdownColor: EndColors.overlayBase,
              style: TextStyle(fontSize: 12, color: EndColors.textPrimary),
              icon: Icon(Icons.arrow_drop_down_rounded, size: 18, color: EndColors.textSecondary),
              items: [
                for (final it in items)
                  DropdownMenuItem(
                    value: it,
                    child: Text(it.toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  )
              ],
              onChanged: onChanged,
            ),
          ),
          ),
        ],
      ),
    );
  }

  // =============== 逻辑 ===============
  ({String lang, String code})? _currentCode(Conversation? c) {
    if (c == null) return null;
    for (final m in c.messages.reversed) {
      if (m.role == 'assistant') {
        final blocks = extractCodeBlocks(m.content);
        if (blocks.isNotEmpty) return blocks.first;
      }
    }
    return null;
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final c = _conv;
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

    // 附加文件内容并入用户消息
    var content = text;
    if (_attachedContent.isNotEmpty) {
      content = '以下是文件「$_attachedName」的内容，请结合它完成需求：\n```\n$_attachedContent\n```\n\n需求：$text';
    }

    setState(() {
      _sending = true;
      _input.clear();
      _attachedName = '';
      _attachedContent = '';
    });
    _scrollToBottom();

    c.messages.add(ChatMessage(role: 'user', content: content, time: DateTime.now()));

    final temperature = c.temperature.clamp(0.0, 2.0);

    // 三模式系统提示彻底隔离：普通对话不诱导代码，编程模式才带语言提示
    final mode = WorkModeX.fromId(c.workMode);
    final extraSystem = switch (mode) {
      WorkMode.normal =>
        '你是友好的中文 AI 助手，正常自然地回答用户问题；除非用户明确要求写代码，否则不要主动输出代码块或编程内容。',
      WorkMode.code =>
        '你是专业编程助手。请用 ${c.language} 编写规范、可运行的代码，代码用 ``` 代码块包裹，并附简短说明。',
      WorkMode.guide => '', // 引导模式由模板 systemPrompt 主导
    };

    try {
      // 完整上下文：带上整个对话；接近模型窗口时自动压缩早期对话为摘要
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
        extraSystem: extraSystem,
      );
      if (!mounted) return;
      c.messages.add(ChatMessage(role: 'assistant', content: result.content, time: DateTime.now()));
      c.addUsage(result.usage);
      c.iterationName = _buildIterationName(content);
      await _storage.saveConversation(c);
      await _storage.addGlobalUsage(result.usage);
      setState(() {});
    } catch (e) {
      if (mounted) {
        // 用户主动停止：不弹错误，保留已生成内容
        if (!e.toString().contains('Client') && !e.toString().contains('关闭')) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('生成失败：$e')));
        }
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  /// 本地模型离线对话：流式生成、不产生云端用量
  Future<void> _sendLocal(Conversation c, String text) async {
    final local = LocalModelService.instance;
    if (!local.enabled.value) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('本地模型已关闭，请到「设置 → 本地模型」开启'),
          action: SnackBarAction(label: '去设置', onPressed: _openSettings),
        ));
      }
      return;
    }
    if (local.engine == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('本地模型未加载，请到「设置 → 本地模型」下载并加载'),
          action: SnackBarAction(label: '去设置', onPressed: _openSettings),
        ));
      }
      return;
    }
    var content = text;
    if (_attachedContent.isNotEmpty) {
      content = '以下是文件「$_attachedName」的内容，请结合它完成需求：\n```\n$_attachedContent\n```\n\n需求：$text';
    }
    setState(() {
      _sending = true;
      _input.clear();
      _attachedName = '';
      _attachedContent = '';
    });
    _scrollToBottom();
    c.messages.add(ChatMessage(role: 'user', content: content, time: DateTime.now()));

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
      // 三模式系统提示隔离：引导模式用模板，编程模式带语言提示，普通对话不诱导代码
      final localMode = WorkModeX.fromId(c.workMode);
      final localSystem = switch (localMode) {
        WorkMode.normal =>
          c.usesTemplate ? c.systemPrompt : '你是友好的中文助手，正常回答问题，不要主动输出代码块。',
        WorkMode.code =>
          '请用 ${c.language} 编写规范、可运行的代码，代码用 ``` 代码块包裹。',
        WorkMode.guide =>
          c.usesTemplate ? c.systemPrompt : '',
      };
      // 完整上下文 + 本地规则压缩（本地窗口小，不额外做模型摘要）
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
        systemPrompt: localSystem,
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
      c.iterationName = _buildIterationName(content);
      await _storage.saveConversation(c);
    } catch (e) {
      if (mounted) {
        // 用户主动停止：不弹错误，仅保留已生成内容
        if (e.toString().contains('已停止生成')) {
          if (sb.isEmpty) c.messages.remove(assistant);
        } else {
          c.messages.remove(assistant);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('本地推理失败：$e')));
        }
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  /// 代码运行引导：复制代码 + 提示本地编译方式
  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('代码已复制到剪贴板')));
    }
  }

  /// 导出代码文件（SAF 选择保存位置，按语言后缀）
  Future<void> _saveCode(String code, String lang) async {
    try {
      final base = _conv?.iterationName.isNotEmpty == true
          ? _conv!.iterationName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          : '末影box_代码';
      final path = await exportCodeFile(code, lang: lang, baseName: base);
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

  /// 跳转 IDE 工作台并载入当前代码，可继续编辑与向 AI 提问
  Future<void> _editInIde(String code, String lang) async {
    Navigator.push(
      context,
      fadeRoute(IdePage(initialCode: code, initialLang: lang)),
    );
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'py', 'c', 'cpp', 'java', 'js', 'md', 'json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final f = result.files.first;
      final content = f.bytes != null
          ? String.fromCharCodes(f.bytes!)
          : await File(f.path!).readAsString();
      setState(() {
        _attachedName = f.name;
        _attachedContent = content.length > 12000 ? content.substring(0, 12000) : content;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('读取文件失败：$e')));
      }
    }
  }

  Future<void> _createConversation() async {
    final created = await showDialog<
            ({String title, String language, WorkMode mode, AiTemplate template, ModelSourceKind source})>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NewConversationDialog(),
    );
    if (created == null || !mounted) return;
    final conv = Conversation(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: created.title.isEmpty ? '新对话' : created.title,
      language: created.language,
      systemPrompt: created.template.prompt,
      createdAt: DateTime.now(),
      workMode: created.mode.id,
      templateId: created.template.id,
      modelSource: 'cloud',
      modelName: '',
      temperature: 0.7,
    );
    // 仅使用模板时才注入 system 消息
    if (created.template.id != kNoTemplate) {
      conv.messages.add(ChatMessage(role: 'system', content: created.template.prompt, time: DateTime.now()));
    }
    await _storage.saveConversation(conv);
    setState(() => _conv = conv);
  }

  Future<void> _renameConversation(Conversation c) async {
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

  Future<void> _deleteConversation(Conversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('删除对话？'),
        content: Text('将删除「${c.title}」及其全部消息与统计。', style: EndText.bodySecondary),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text('删除', style: TextStyle(color: EndColors.error))),
        ],
      ),
    );
    if (ok == true) {
      await _storage.deleteConversation(c.id);
      if (_conv?.id == c.id) _conv = _storage.currentConversation;
      if (mounted) setState(() {});
    }
  }

  void _openSettings() {
    showDialog(
      context: context,
      builder: (_) => const SettingsDialog(),
    );
  }

  void _openPlatform() {
    final api = _storage.selectedApi;
    final url = switch (api?.provider) {
      'qwen' => 'https://bailian.console.aliyun.com/',
      'zhipu' => 'https://open.bigmodel.cn/',
      _ => 'https://platform.deepseek.com/api_keys',
    };
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _showApiWarning() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('请先在 API 设置中填写 API Key'),
        action: SnackBarAction(label: '去设置', textColor: EndColors.textPrimary, onPressed: _openSettings),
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

/// 新建对话对话框
class _NewConversationDialog extends StatefulWidget {
  const _NewConversationDialog();

  @override
  State<_NewConversationDialog> createState() => _NewConversationDialogState();
}

class _NewConversationDialogState extends State<_NewConversationDialog> {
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
      title: Text('新建对话'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: '对话标题（可选）')),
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
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('取消')),
        GlowButton(label: '创建', height: 38, width: 86, onPressed: () {
          Navigator.pop(context,
              (title: _title.text.trim(), language: _language, mode: _mode, template: _template, source: _source));
        }),
      ],
    );
  }
}
