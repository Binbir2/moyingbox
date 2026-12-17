import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import '../theme/motion.dart';
import '../theme/theme_controller.dart';
import '../widgets/code_view.dart';
import '../widgets/custom_dock.dart';
import '../widgets/desktop/desktop_controls.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/model_mode_panel.dart';
import '../widgets/new_conversation_dialog.dart';
import '../widgets/starfield_background.dart';
import '../widgets/thinking_bar.dart';
import 'ide_page.dart';
import 'settings_page.dart';
import '../services/platform_links.dart';

/// 末影box · Windows 桌面端主界面
///
/// 桌面端专属设计（不复用手机横屏三栏的交互习惯）：
/// - 左侧可折叠 / 可拖拽调宽的对话侧栏（搜索、悬停操作、右键菜单）
/// - 中间消息流（最大宽度居中，Enter 发送 / Shift+Enter 换行）
/// - 右侧可折叠 / 可拖拽的代码成果与参数面板
/// - 全局快捷键：Ctrl+N 新建 · Ctrl+B 侧栏 · Ctrl+Shift+P 右栏 · Ctrl+K 搜索 ·
///   Ctrl+, 设置 · Ctrl+1 IDE 工作台 · Esc 停止生成
/// - 弹层全部改为桌面对话框（不再使用手机底部抽屉）
class DesktopPage extends StatefulWidget {
  const DesktopPage({super.key});

  @override
  State<DesktopPage> createState() => _DesktopPageState();
}

class _DesktopPageState extends State<DesktopPage> {
  final _storage = StorageService.instance;
  final _theme = EndTheme.instance;
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  final _rightScroll = ScrollController();
  final _listScroll = ScrollController();

  Conversation? _conv;
  bool _sending = false;
  String _attachedName = '';
  String _attachedContent = '';
  String _query = '';

  // 可拖拽布局（持久化到本机）
  static const _kSidebarWidth = 'endforge.desktop.sidebarWidth';
  static const _kRightWidth = 'endforge.desktop.rightWidth';
  static const _kRightCollapsed = 'endforge.desktop.rightCollapsed';
  static const double _defaultSidebar = 268;
  static const double _defaultRight = 384;
  double _sidebarWidth = _defaultSidebar;
  double _rightWidth = _defaultRight;
  bool _sidebarCollapsed = false;
  bool _rightCollapsed = false;

  /// 流式内容版本号：仅刷新消息区 / 代码预览，不整页重建
  final ValueNotifier<int> _streamRev = ValueNotifier<int>(0);

  static const _quickPrompts = [
    '优化代码并增加注释',
    '增加异常处理',
    '改用递归写法',
    '指出代码可能的错误',
    '解释这段代码的思路',
  ];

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
    _inputFocus.addListener(_onFocusChanged);
    _loadLayoutPrefs();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLayoutPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _sidebarWidth = (p.getDouble(_kSidebarWidth) ?? _defaultSidebar).clamp(208.0, 360.0);
        _rightWidth = (p.getDouble(_kRightWidth) ?? _defaultRight).clamp(300.0, 600.0);
        _rightCollapsed = p.getBool(_kRightCollapsed) ?? false;
      });
    } catch (_) {}
  }

  Future<void> _saveLayoutPref(String key, Object value) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (value is double) await p.setDouble(key, value);
      if (value is bool) await p.setBool(key, value);
    } catch (_) {}
  }

  @override
  void dispose() {
    _inputFocus.removeListener(_onFocusChanged);
    _input.dispose();
    _inputFocus.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    _rightScroll.dispose();
    _listScroll.dispose();
    _streamRev.dispose();
    super.dispose();
  }

  // ==================== 快捷键 ====================

  Map<ShortcutActivator, VoidCallback> _shortcuts() => {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _createConversation,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): _toggleSidebar,
        const SingleActivator(LogicalKeyboardKey.keyP, control: true, shift: true): _toggleRight,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _focusSearch,
        const SingleActivator(LogicalKeyboardKey.comma, control: true): _openSettings,
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): _openIde,
        const SingleActivator(LogicalKeyboardKey.escape): _onEscape,
      };

  void _toggleSidebar() {
    setState(() => _sidebarCollapsed = !_sidebarCollapsed);
  }

  void _toggleRight() {
    setState(() => _rightCollapsed = !_rightCollapsed);
    _saveLayoutPref(_kRightCollapsed, _rightCollapsed);
  }

  void _focusSearch() {
    if (_sidebarCollapsed) setState(() => _sidebarCollapsed = false);
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  void _onEscape() {
    if (_sending) {
      _stop();
      return;
    }
    if (_searchFocus.hasFocus) {
      if (_searchCtrl.text.isNotEmpty) {
        _searchCtrl.clear();
        setState(() => _query = '');
      } else {
        _searchFocus.unfocus();
      }
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _openIde() {
    Navigator.push(context, fadeRoute(const IdePage()));
  }

  // ==================== 布局 ====================

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _theme,
      builder: (context, _) {
        final spec = _theme.spec;
        return CallbackShortcuts(
          bindings: _shortcuts(),
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(gradient: endBackgroundGradient(spec)),
                    ),
                  ),
                  Positioned.fill(
                    child: StarfieldBackground(
                      child: SafeArea(
                        child: LayoutBuilder(
                          builder: (context, box) => _buildLayout(spec, box),
                        ),
                      ),
                    ),
                  ),
                  // 拖动分隔条时覆盖全屏的调整光标，防止鼠标离开把手后光标抖动
                  if (_dragActive)
                    const Positioned.fill(
                      child: MouseRegion(cursor: SystemMouseCursors.resizeColumn),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  bool _dragActive = false;

  Widget _buildLayout(EndThemeSpec spec, BoxConstraints box) {
    final w = box.maxWidth;
    final pad = w >= 1280 ? 12.0 : 8.0;
    final avail = w - pad * 2;
    // 窄窗口（如最小尺寸 1024）：自动收紧两侧栏宽度，把空间留给对话区
    final compactWindow = avail < 1120;
    final maxSide = (avail * 0.30).clamp(208.0, compactWindow ? 228.0 : 360.0);
    final sidebarW = _sidebarCollapsed ? 54.0 : _sidebarWidth.clamp(208.0, maxSide);
    final maxRight = (avail * 0.42).clamp(280.0, compactWindow ? 300.0 : 600.0);
    final rightW = _rightCollapsed ? 0.0 : _rightWidth.clamp(280.0, maxRight);

    return Padding(
      padding: EdgeInsets.all(pad),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: sidebarW,
            child: _sidebarCollapsed ? _buildSidebarRail(spec) : _buildSidebar(spec),
          ),
          if (!_sidebarCollapsed)
            SplitHandle(
              onDrag: (dx) {
                setState(() {
                  _dragActive = true;
                  _sidebarWidth = (_sidebarWidth + dx).clamp(208.0, 360.0);
                });
              },
              onDragEnd: () {
                _dragActive = false;
                _saveLayoutPref(_kSidebarWidth, _sidebarWidth);
              },
              onDoubleTap: () {
                setState(() => _sidebarWidth = _defaultSidebar);
                _saveLayoutPref(_kSidebarWidth, _defaultSidebar);
              },
            ),
          Expanded(child: _buildChatPanel(spec)),
          if (!_rightCollapsed)
            SplitHandle(
              onDrag: (dx) {
                setState(() {
                  _dragActive = true;
                  _rightWidth = (_rightWidth - dx).clamp(300.0, 600.0);
                });
              },
              onDragEnd: () {
                _dragActive = false;
                _saveLayoutPref(_kRightWidth, _rightWidth);
              },
              onDoubleTap: () {
                setState(() => _rightWidth = _defaultRight);
                _saveLayoutPref(_kRightWidth, _defaultRight);
              },
            ),
          if (!_rightCollapsed) SizedBox(width: rightW, child: _buildRightPanel(spec)),
        ],
      ),
    );
  }

  // ==================== 左侧栏 ====================

  Widget _buildSidebarRail(EndThemeSpec spec) {
    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassSide,
      radius: 16,
      child: Column(
        children: [
          const SizedBox(height: 10),
          DesktopIconButton(
            icon: Icons.keyboard_double_arrow_right_rounded,
            tooltip: '展开侧栏 (Ctrl+B)',
            onPressed: _toggleSidebar,
            size: 34,
            iconSize: 18,
          ),
          const SizedBox(height: 10),
          DesktopIconButton(
            icon: Icons.add_comment_outlined,
            tooltip: '新建对话 (Ctrl+N)',
            onPressed: _sending ? null : _createConversation,
            color: spec.accentA,
            size: 34,
            iconSize: 19,
          ),
          const Spacer(),
          DesktopIconButton(
            icon: Icons.code_rounded,
            tooltip: 'IDE 工作台 (Ctrl+1)',
            onPressed: _openIde,
            size: 34,
            iconSize: 18,
          ),
          const SizedBox(height: 6),
          DesktopIconButton(
            icon: Icons.settings_outlined,
            tooltip: '设置 (Ctrl+,)',
            onPressed: _openSettings,
            size: 34,
            iconSize: 18,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildSidebar(EndThemeSpec spec) {
    final convs = _filteredConversations();
    final api = _storage.selectedApi;
    final total = _storage.conversations.length;

    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassSide,
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
            child: Row(
              children: [
                const GradientTitle('末影box', size: 18),
                const Spacer(),
                DesktopIconButton(
                  icon: Icons.keyboard_double_arrow_left_rounded,
                  tooltip: '收起侧栏 (Ctrl+B)',
                  onPressed: _toggleSidebar,
                  size: 30,
                  iconSize: 17,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GlowButton(
              label: '新建对话',
              icon: Icons.add_rounded,
              height: 40,
              onPressed: _sending ? null : _createConversation,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: SizedBox(
              height: 34,
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                style: TextStyle(fontSize: 12.5, color: EndColors.inputText),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: EndColors.glassInput,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  hintText: '搜索对话  Ctrl+K',
                  hintStyle: TextStyle(fontSize: 12.5, color: EndColors.textTertiary),
                  prefixIcon: Icon(Icons.search_rounded, size: 16, color: EndColors.textTertiary),
                  prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 30),
                  suffixIcon: _query.isEmpty
                      ? null
                      : Hoverable(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          builder: (_, hovered, __) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(Icons.close_rounded,
                                size: 15,
                                color: hovered ? EndColors.textPrimary : EndColors.textTertiary),
                          ),
                        ),
                  suffixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: BorderSide(color: EndColors.borderInner),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: BorderSide(color: EndColors.borderInner),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: BorderSide(color: spec.accentA, width: 1.2),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
            child: Text(
              _query.isEmpty ? '对话记录 · $total' : '匹配 ${convs.length} / $total',
              style: TextStyle(fontSize: 11, color: EndColors.textTertiary),
            ),
          ),
          Expanded(
            child: convs.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        _query.isEmpty ? '暂无对话\n点击上方「新建对话」开始' : '没有找到匹配的对话',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: EndColors.textTertiary, fontSize: 12.5, height: 1.6),
                      ),
                    ),
                  )
                : Scrollbar(
                    controller: _listScroll,
                    thumbVisibility: true,
                    child: ListView.builder(
                      controller: _listScroll,
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                      itemCount: convs.length,
                      itemExtent: 58 * MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5),
                      itemBuilder: (context, i) {
                        final c = convs[i];
                        return _ConversationTile(
                          conversation: c,
                          active: c.id == _conv?.id,
                          onTap: () => _selectConversation(c),
                          onRename: () => _renameConversation(c),
                          onDelete: () => _deleteConversation(c),
                          onContextMenu: (pos) => _showConvContextMenu(c, pos),
                        );
                      },
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: _apiStrip(spec, api),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: _footBtn(spec, Icons.settings_outlined, '设置', _openSettings, tip: '设置 (Ctrl+,)'),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _footBtn(spec, Icons.open_in_new_rounded, '余额', _openPlatform, tip: '前往平台查余额'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Conversation> _filteredConversations() {
    final all = List<Conversation>.from(_storage.conversations);
    if (_query.isEmpty) return all;
    bool hit(Conversation c) {
      if (c.title.toLowerCase().contains(_query)) return true;
      for (final m in c.messages) {
        if (m.role != 'system' && m.content.toLowerCase().contains(_query)) return true;
      }
      return false;
    }

    return all.where(hit).toList();
  }

  void _selectConversation(Conversation c) {
    _storage.currentConversationId = c.id;
    setState(() => _conv = c);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _showConvContextMenu(Conversation c, Offset globalPos) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final local = overlay.globalToLocal(globalPos);
    final picked = await showMenu<String>(
      context: context,
      color: EndColors.overlayBase,
      position: RelativeRect.fromLTRB(local.dx, local.dy, overlay.size.width - local.dx, overlay.size.height - local.dy),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _theme.spec.accentA.withValues(alpha: 0.4)),
      ),
      items: [
        PopupMenuItem(
          value: 'rename',
          height: 38,
          child: Row(children: [
            Icon(Icons.drive_file_rename_outline_rounded, size: 16, color: EndColors.textSecondary),
            const SizedBox(width: 8),
            const Text('重命名', style: TextStyle(fontSize: 13)),
          ]),
        ),
        PopupMenuItem(
          value: 'delete',
          height: 38,
          child: Row(children: [
            const Icon(Icons.delete_outline_rounded, size: 16, color: EndColors.error),
            const SizedBox(width: 8),
            const Text('删除', style: TextStyle(fontSize: 13, color: EndColors.error)),
          ]),
        ),
      ],
    );
    if (picked == 'rename') await _renameConversation(c);
    if (picked == 'delete') await _deleteConversation(c);
  }

  Widget _apiStrip(EndThemeSpec spec, ApiConfig? api) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: spec.accentA.withValues(alpha: 0.08),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.dns_rounded, size: 14, color: spec.accentB),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: api == null
                  ? '尚未配置 API，点击「设置」添加'
                  : (api.apiKey.isEmpty ? '${api.name}（未填 Key）' : '${api.name} · ${api.model}'),
              child: Text(
                api == null
                    ? '未配置 API'
                    : api.apiKey.isEmpty
                        ? '${api.name}（未填 Key）'
                        : '${api.name} · ${api.model}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: EndColors.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footBtn(EndThemeSpec spec, IconData icon, String label, VoidCallback onTap, {String? tip}) {
    Widget body = Hoverable(
      onTap: onTap,
      builder: (context, hovered, pressed) => AnimatedContainer(
        duration: EndMotion.fast,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: spec.accentA.withValues(alpha: hovered ? 0.65 : 0.35)),
          color: spec.accentA.withValues(alpha: hovered ? 0.14 : 0.06),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: spec.accentA),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: EndColors.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
    if (tip != null) {
      body = Tooltip(message: tip, waitDuration: const Duration(milliseconds: 450), child: body);
    }
    return body;
  }

  // ==================== 中间：对话面板 ====================

  Widget _buildChatPanel(EndThemeSpec spec) {
    final c = _conv;
    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassMid,
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _chatHeader(spec, c),
          Expanded(child: _messagesArea(spec, c)),
          _composer(spec, c),
        ],
      ),
    );
  }

  Widget _chatHeader(EndThemeSpec spec, Conversation? c) {
    final visibleCount = c == null ? 0 : c.messages.where((m) => m.role != 'system').length;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: spec.accentA.withValues(alpha: 0.15))),
      ),
      child: Row(
        children: [
          if (_sidebarCollapsed)
            DesktopIconButton(
              icon: Icons.menu_rounded,
              tooltip: '展开侧栏 (Ctrl+B)',
              onPressed: _toggleSidebar,
            ),
          if (_sidebarCollapsed) const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  c == null ? '未选择对话' : c.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: spec.textMain),
                ),
                if (c != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${_modeLabel(c)} · $visibleCount 条消息',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: EndColors.textTertiary),
                    ),
                  ),
              ],
            ),
          ),
          if (c != null) ...[
            // 模型选择器
            Tooltip(
              message: '切换模型与模式',
              waitDuration: const Duration(milliseconds: 450),
              child: Hoverable(
                onTap: _sending ? null : () => _showModelDialog(c),
                builder: (context, hovered, pressed) => AnimatedContainer(
                  duration: EndMotion.fast,
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    color: spec.accentA.withValues(alpha: hovered ? 0.18 : 0.10),
                    border: Border.all(color: spec.accentA.withValues(alpha: hovered ? 0.75 : 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(c.modelSource == 'local' ? Icons.phonelink_rounded : Icons.cloud_rounded,
                          size: 13, color: spec.accentA),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 190),
                        child: Text(
                          _modelSummary(c),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: spec.accentA, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.unfold_more_rounded, size: 13, color: EndColors.textTertiary),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: 'IDE 工作台 (Ctrl+1)',
              waitDuration: const Duration(milliseconds: 450),
              child: Hoverable(
                onTap: _openIde,
                builder: (context, hovered, pressed) => AnimatedContainer(
                  duration: EndMotion.fast,
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    color: hovered ? Colors.white.withValues(alpha: 0.10) : Colors.transparent,
                    border: Border.all(color: EndColors.borderInner),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.code_rounded, size: 14, color: EndColors.textPrimary),
                      const SizedBox(width: 5),
                      Text('IDE', style: TextStyle(fontSize: 12, color: EndColors.textPrimary, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: '更多操作',
              color: EndColors.overlayBase,
              onSelected: (v) {
                if (v == 'rename') _renameConversation(c);
                if (v == 'delete') _deleteConversation(c);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', height: 38, child: Text('重命名对话')),
                PopupMenuItem(value: 'delete', height: 38, child: Text('删除对话', style: TextStyle(color: EndColors.error))),
              ],
              icon: Icon(Icons.more_horiz_rounded, size: 18, color: EndColors.textSecondary),
            ),
          ],
          DesktopIconButton(
            icon: _rightCollapsed ? Icons.view_sidebar_outlined : Icons.view_sidebar_rounded,
            tooltip: _rightCollapsed ? '展开右侧面板 (Ctrl+Shift+P)' : '收起右侧面板 (Ctrl+Shift+P)',
            onPressed: _toggleRight,
            active: !_rightCollapsed,
          ),
        ],
      ),
    );
  }

  Widget _messagesArea(EndThemeSpec spec, Conversation? c) {
    if (c == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome_mosaic_outlined, size: 44, color: Color(0x338E7BB5)),
            const SizedBox(height: 12),
            Text('在左侧选择或新建一个对话', style: TextStyle(color: EndColors.textTertiary, fontSize: 13)),
            const SizedBox(height: 14),
            GlowButton(label: '新建对话', icon: Icons.add_rounded, height: 38, width: 136, onPressed: _createConversation),
          ],
        ),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: _streamRev,
      builder: (context, _, __) {
        final visible = c.messages.where((m) => m.role != 'system').toList();
        if (visible.isEmpty) {
          return _emptyConversation(spec, c);
        }
        final showTyping = _sending && (visible.isEmpty || visible.last.role == 'user' || visible.last.content.isEmpty);
        return Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            itemCount: visible.length + (showTyping ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= visible.length) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: _TypingIndicator(),
                    ),
                  ),
                );
              }
              final m = visible[i];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: RepaintBoundary(
                    child: MessageFadeIn(
                      enabled: _theme.animations && m.role == 'assistant',
                      child: m.role == 'user'
                          ? _UserMessage(text: m.content, spec: spec)
                          : _AssistantMessage(
                              text: m.content,
                              spec: spec,
                              language: c.language,
                              onEditIde: _editInIde,
                              onExport: _saveCode,
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _emptyConversation(EndThemeSpec spec, Conversation c) {
    final mode = WorkModeX.fromId(c.workMode);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: spec.gradient,
                boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 18)],
              ),
              child: Icon(Icons.chat_bubble_outline_rounded, size: 26, color: spec.btnText),
            ),
            const SizedBox(height: 16),
            Text(
              c.title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: EndColors.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              mode == WorkMode.normal
                  ? '在下方输入框开始对话，Enter 发送，Shift+Enter 换行'
                  : '描述你的编程需求，或附带一个代码文件让我帮你分析',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: EndColors.textTertiary, height: 1.6),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final p in _quickPrompts.take(3))
                  EndChip(
                    label: p,
                    onTap: () {
                      _input.text = p;
                      _input.selection = TextSelection.collapsed(offset: p.length);
                      _inputFocus.requestFocus();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 输入区 ====================

  Widget _composer(EndThemeSpec spec, Conversation? c) {
    final mode = c == null ? WorkMode.normal : WorkModeX.fromId(c.workMode);
    final enabled = c != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: EndColors.glassCard.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _inputFocus.hasFocus ? spec.accentA : spec.accentA.withValues(alpha: 0.3),
                width: _inputFocus.hasFocus ? 1.4 : 1,
              ),
              boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 14, spreadRadius: -6)],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_attachedName.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: spec.accentA.withValues(alpha: 0.14),
                      border: Border.all(color: spec.accentA.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.attach_file_rounded, size: 13, color: spec.accentA),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(
                            _attachedName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: spec.accentA),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Hoverable(
                          onTap: () => setState(() {
                            _attachedName = '';
                            _attachedContent = '';
                          }),
                          builder: (_, hovered, __) => Icon(Icons.close_rounded,
                              size: 14, color: hovered ? EndColors.textPrimary : EndColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                Focus(
                  onKeyEvent: _onComposerKey,
                  child: TextField(
                    controller: _input,
                    focusNode: _inputFocus,
                    enabled: enabled && !_sending,
                    minLines: 1,
                    maxLines: 8,
                    style: TextStyle(fontSize: 14, color: EndColors.inputText, height: 1.5),
                    decoration: InputDecoration(
                      filled: false,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      hintText: mode == WorkMode.normal
                          ? '输入消息，Enter 发送 · Shift+Enter 换行'
                          : '描述编程内容或输入补充要求，Enter 发送 · Shift+Enter 换行',
                      hintStyle: TextStyle(fontSize: 13.5, color: EndColors.textTertiary),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                LayoutBuilder(builder: (context, box) {
                  final compact = box.maxWidth < 460;
                  return Row(
                    children: [
                      Tooltip(
                        message: '附带文件（txt / py / c / cpp / java / js / md / json）',
                        waitDuration: const Duration(milliseconds: 450),
                        child: DesktopIconButton(
                          icon: Icons.attach_file_rounded,
                          tooltip: '',
                          onPressed: enabled && !_sending ? _pickFile : null,
                          size: 30,
                          iconSize: 17,
                          color: _attachedName.isNotEmpty ? spec.accentA : null,
                        ),
                      ),
                      const SizedBox(width: 2),
                      PopupMenuButton<String>(
                        enabled: enabled && !_sending,
                        tooltip: '快捷补充提示词',
                        color: EndColors.overlayBase,
                        onSelected: (v) {
                          _input.text = v;
                          _input.selection = TextSelection.collapsed(offset: v.length);
                          _inputFocus.requestFocus();
                        },
                        itemBuilder: (_) => [
                          for (final p in _quickPrompts)
                            PopupMenuItem(
                              value: p,
                              height: 36,
                              child: Text(p, style: TextStyle(fontSize: 13, color: EndColors.textPrimary)),
                            ),
                        ],
                        child: compact
                            ? Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(Icons.bolt_rounded, size: 17, color: spec.accentA),
                              )
                            : Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.bolt_rounded, size: 16, color: spec.accentA),
                                    const SizedBox(width: 3),
                                    Text('快捷补充', style: TextStyle(fontSize: 12, color: spec.accentA)),
                                  ],
                                ),
                              ),
                      ),
                      const Spacer(),
                      if (!compact) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Text(
                            'Enter 发送 · Shift+Enter 换行',
                            style: TextStyle(fontSize: 11, color: EndColors.textTertiary),
                          ),
                        ),
                      ],
                      if (_sending)
                        GlowButton(
                          label: '停止',
                          icon: Icons.stop_rounded,
                          height: 36,
                          width: compact ? 80 : 98,
                          onPressed: _stop,
                        )
                      else
                        GlowButton(
                          label: '发送',
                          icon: Icons.send_rounded,
                          height: 36,
                          width: compact ? 80 : 98,
                          onPressed: enabled ? _send : null,
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  KeyEventResult _onComposerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    final hk = HardwareKeyboard.instance;
    if (hk.isShiftPressed || hk.isControlPressed || hk.isAltPressed) {
      return KeyEventResult.ignored;
    }
    // 中文输入法组词中：回车用于确认候选词，不发送
    if (_input.value.composing.isValid) return KeyEventResult.ignored;
    if (_sending) return KeyEventResult.handled;
    _send();
    return KeyEventResult.handled;
  }

  // ==================== 右侧：代码成果与参数 ====================

  Widget _buildRightPanel(EndThemeSpec spec) {
    final c = _conv;
    final isNormal = _isNormalMode;
    return GlassBorder.wrap(
      context: context,
      glassColor: EndColors.glassSide,
      radius: 16,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: spec.accentA.withValues(alpha: 0.15))),
            ),
            child: Row(
              children: [
                Icon(isNormal ? Icons.auto_awesome_outlined : Icons.inventory_2_outlined,
                    size: 16, color: spec.accentB),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isNormal ? '对话助手' : '代码成果',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: spec.textMain),
                  ),
                ),
                DesktopIconButton(
                  icon: Icons.keyboard_double_arrow_right_rounded,
                  tooltip: '收起右侧面板 (Ctrl+Shift+P)',
                  onPressed: _toggleRight,
                  size: 30,
                  iconSize: 17,
                ),
              ],
            ),
          ),
          Expanded(
            child: Scrollbar(
              controller: _rightScroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _rightScroll,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isNormal) ...[
                      ValueListenableBuilder<int>(
                        valueListenable: _streamRev,
                        builder: (context, _, __) {
                          final preview = _currentCode(c);
                          if (preview == null) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
                              decoration: BoxDecoration(
                                color: EndColors.codeBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: spec.accentA.withValues(alpha: 0.2)),
                              ),
                              child: Text(
                                '暂无生成代码\n生成代码后将在此预览，可一键复制、导出或在 IDE 中编辑',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: EndColors.textTertiary, fontSize: 12.5, height: 1.7),
                              ),
                            );
                          }
                          return CodeView(
                            code: preview.code,
                            lang: preview.lang,
                            onEditIde: () => _editInIde(preview.code, preview.lang),
                            onExport: () => _saveCode(preview.code, preview.lang),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (EndTheme.instance.isIpStyle) _buildIpCharacter(spec),
                    _buildParamCard(c, spec),
                    const SizedBox(height: 10),
                    if (isNormal)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '已开启普通对话模式：不显示代码成果面板。需要生成代码时，可在上方模型按钮中切换为「编程模式」。',
                          style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary, height: 1.6),
                        ),
                      ),
                    CustomDockCard(conversation: c),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIpCharacter(EndThemeSpec spec) {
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
      height: 110,
      margin: const EdgeInsets.only(bottom: 12),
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
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xB0060A10)],
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: const Color(0xCC0A0F18),
                border: Border.all(color: border.withValues(alpha: 0.6)),
              ),
              child: Text(
                spec.label,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: border.withValues(alpha: 0.9)),
              ),
            ),
          ),
          Positioned(
            bottom: 7,
            right: 10,
            child: Text(
              tagline,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: 0.85),
                shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParamCard(Conversation? c, EndThemeSpec spec) {
    final mode = c == null ? WorkMode.normal : WorkModeX.fromId(c.workMode);
    final template = c == null
        ? kNoTemplateObj
        : templateById(c.templateId, _storage.customTemplates, fallbackMode: mode);
    return Container(
      width: double.infinity,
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
          LayoutBuilder(builder: (context, box) {
            final lang = mode != WorkMode.normal
                ? _dropdown<String>(
                    value: c?.language ?? languages.first.name,
                    items: languages.map((l) => l.name).toList(),
                    label: '语言',
                    onChanged: _sending
                        ? null
                        : (v) {
                            if (v != null && c != null) {
                              c.language = v;
                              _storage.saveConversation(c);
                              setState(() {});
                            }
                          },
                  )
                : null;
            final templatePill = _pill(
              spec,
              icon: Icons.auto_awesome_rounded,
              label: template.id == kNoTemplate ? '无模板' : template.name,
              active: template.id != kNoTemplate,
              onTap: _sending ? null : () => _pickTemplate(c),
            );
            final filePill = _pill(
              spec,
              icon: Icons.attach_file_rounded,
              label: _attachedName.isNotEmpty ? _attachedName : '附带文件',
              active: _attachedName.isNotEmpty,
              onTap: _sending ? null : _pickFile,
            );
            final narrow = box.maxWidth < 300;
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

  Widget _pill(EndThemeSpec spec, {required IconData icon, required String label, required bool active, VoidCallback? onTap}) {
    return Hoverable(
      onTap: onTap,
      builder: (context, hovered, pressed) => AnimatedContainer(
        duration: EndMotion.fast,
        curve: Curves.easeOut,
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: active ? spec.accentA.withValues(alpha: hovered ? 0.2 : 0.14) : EndColors.glassInput,
          border: Border.all(
            color: active
                ? spec.accentA
                : (hovered ? spec.accentA.withValues(alpha: 0.6) : EndColors.borderInner),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 13, color: spec.accentA),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: active ? spec.accentA : EndColors.textSecondary,
                ),
              ),
            ),
            if (onTap != null) Icon(Icons.unfold_more_rounded, size: 12, color: EndColors.textTertiary),
          ],
        ),
      ),
    );
  }

  Widget _dropdown<T>({
    required T value,
    required List<T> items,
    required String label,
    required ValueChanged<T?>? onChanged,
  }) {
    return Container(
      height: 32,
      width: 126,
      padding: const EdgeInsets.only(left: 8, right: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: EndColors.glassInput,
        border: Border.all(color: EndColors.borderInner),
      ),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
          const SizedBox(width: 2),
          Expanded(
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
                    ),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 桌面对话框 ====================

  Future<void> _showModelDialog(Conversation c) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 660),
          child: Container(
            decoration: BoxDecoration(
              color: EndColors.overlayBase,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _theme.spec.accentA.withValues(alpha: 0.45), width: 1.2),
              boxShadow: [
                BoxShadow(color: _theme.spec.glowColor, blurRadius: 28),
                const BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 12)),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const GradientTitle('模型与模式', size: 16),
                    const Spacer(),
                    DesktopIconButton(
                      icon: Icons.close_rounded,
                      tooltip: '关闭 (Esc)',
                      onPressed: () => Navigator.pop(ctx),
                      size: 30,
                      iconSize: 17,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('会话内随时切换模型与模式，不影响其他对话',
                    style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
                const SizedBox(height: 10),
                Expanded(
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(right: 6),
                      child: ModelModePanel(
                        conv: c,
                        enabled: true,
                        onChanged: () {
                          if (mounted) setState(() {});
                        },
                      ),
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

  Future<void> _pickTemplate(Conversation? c) async {
    if (c == null) return;
    final mode = WorkModeX.fromId(c.workMode);
    final allowNone = mode != WorkMode.guide;
    final list = templatesOf(mode, _storage.customTemplates);
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final spec = _theme.spec;
        Widget tile({required String title, String? subtitle, required bool selected, required String id, bool danger = false}) {
          return Hoverable(
            onTap: () => Navigator.pop(ctx, id),
            builder: (context, hovered, pressed) => AnimatedContainer(
              duration: EndMotion.fast,
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: selected
                    ? spec.accentA.withValues(alpha: 0.16)
                    : (hovered ? Colors.white.withValues(alpha: 0.08) : EndColors.glassInput),
                border: Border.all(
                  color: selected ? spec.accentA : (hovered ? spec.accentA.withValues(alpha: 0.55) : EndColors.borderInner),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13.5,
                                color: danger ? EndColors.error : EndColors.textPrimary,
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: EndColors.textTertiary)),
                          ),
                      ],
                    ),
                  ),
                  if (selected) Icon(Icons.check_rounded, size: 18, color: spec.accentA),
                ],
              ),
            ),
          );
        }

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 520),
            child: Container(
              decoration: BoxDecoration(
                color: EndColors.overlayBase,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: spec.accentA.withValues(alpha: 0.45)),
                boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 24)],
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const GradientTitle('选择模板', size: 15),
                      const SizedBox(width: 8),
                      Text(mode.label, style: TextStyle(fontSize: 11.5, color: EndColors.textTertiary)),
                      const Spacer(),
                      DesktopIconButton(
                        icon: Icons.close_rounded,
                        tooltip: '关闭',
                        onPressed: () => Navigator.pop(ctx),
                        size: 28,
                        iconSize: 16,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(right: 6),
                        child: Column(
                          children: [
                            if (allowNone)
                              tile(title: '不使用模板', subtitle: '按系统默认提示回答', selected: c.templateId == kNoTemplate, id: kNoTemplate),
                            for (final t in list)
                              tile(
                                title: t.isCustom ? '${t.name}（自定义）' : t.name,
                                subtitle: t.prompt,
                                selected: c.templateId == t.id,
                                id: t.id,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (picked == null) return;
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

  // ==================== 文案与摘要 ====================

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
    final api = c.apiId.isNotEmpty
        ? (_storage.apiById(c.apiId) ?? _storage.apiOf(c.provider) ?? _storage.selectedApi)
        : (_storage.apiOf(c.provider) ?? _storage.selectedApi);
    final model = c.modelName.isNotEmpty ? c.modelName : (api?.model ?? 'deepseek-chat');
    return '$provider · $model';
  }

  String _modeLabel(Conversation c) {
    final m = WorkModeX.fromId(c.workMode);
    if (m == WorkMode.normal) return '普通对话';
    return '${m.label} · ${c.language}';
  }

  String _buildIterationName(String question) {
    var clean = question.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return '迭代_新对话';
    if (clean.length > 24) {
      final idx = clean.indexOf('需求：');
      if (idx >= 0) clean = clean.substring(idx + 3);
    }
    clean = clean.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final len = clean.length;
    final take = len <= 12 ? len : (len <= 18 ? len : 14);
    return '迭代_${clean.substring(0, take)}';
  }

  // ==================== 逻辑 ====================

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

  void _stop() {
    DeepSeekService.instance.cancel();
    LocalModelEngineImpl.cancelRequested = true;
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final c = _conv;
    if (c == null) return;

    if (c.modelSource == 'local') {
      await _sendLocal(c, text);
      return;
    }

    final cfg = c.apiId.isNotEmpty
        ? (_storage.apiById(c.apiId) ?? _storage.apiOf(c.provider) ?? _storage.selectedApi)
        : (_storage.apiOf(c.provider) ?? _storage.selectedApi);
    if (cfg == null || cfg.apiKey.isEmpty) {
      _showApiWarning();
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
    _scrollToBottom(animate: false);

    c.messages.add(ChatMessage(role: 'user', content: content, time: DateTime.now()));
    _streamRev.value++;

    final temperature = c.temperature.clamp(0.0, 2.0);
    final mode = WorkModeX.fromId(c.workMode);
    final extraSystem = switch (mode) {
      WorkMode.normal =>
        '你是友好的中文 AI 助手，正常自然地回答用户问题；除非用户明确要求写代码，否则不要主动输出代码块或编程内容。',
      WorkMode.code =>
        '你是专业编程助手。请用 ${c.language} 编写规范、可运行的代码，代码用 ``` 代码块包裹，并附简短说明。',
      WorkMode.guide => '',
    };

    try {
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
      _streamRev.value++;
      await _storage.saveConversation(c);
      await _storage.addGlobalUsage(result.usage);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        if (!e.toString().contains('Client') && !e.toString().contains('关闭')) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('生成失败：$e')));
        }
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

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
    _scrollToBottom(animate: false);
    c.messages.add(ChatMessage(role: 'user', content: content, time: DateTime.now()));

    final sb = StringBuffer();
    final assistant = ChatMessage(role: 'assistant', content: '', time: DateTime.now());
    c.messages.add(assistant);
    _streamRev.value++;
    final info = LocalModelService.instance.byId(c.modelName) ??
        LocalModelService.instance.allModels.firstOrNull;
    if (info == null) {
      c.messages.remove(assistant);
      if (mounted) setState(() => _sending = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('未找到本地模型，请到设置页检查')));
      }
      return;
    }
    try {
      final localMode = WorkModeX.fromId(c.workMode);
      final localSystem = switch (localMode) {
        WorkMode.normal => c.usesTemplate ? c.systemPrompt : '你是友好的中文助手，正常回答问题，不要主动输出代码块。',
        WorkMode.code => '请用 ${c.language} 编写规范、可运行的代码，代码用 ``` 代码块包裹。',
        WorkMode.guide => c.usesTemplate ? c.systemPrompt : '',
      };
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
            assistant.content = sb.toString();
            _streamRev.value++;
            _followBottom();
          }
        },
      );
      assistant.content = reply;
      _streamRev.value++;
      c.iterationName = _buildIterationName(content);
      await _storage.saveConversation(c);
    } catch (e) {
      if (mounted) {
        if (e.toString().contains('已停止生成')) {
          if (sb.isEmpty) c.messages.remove(assistant);
        } else {
          c.messages.remove(assistant);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('本地推理失败：$e')));
        }
        _streamRev.value++;
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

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

  Future<void> _editInIde(String code, String lang) async {
    Navigator.push(context, fadeRoute(IdePage(initialCode: code, initialLang: lang)));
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
      if (!mounted) return;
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
      builder: (_) => const NewConversationDialog(),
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
      modelSource: created.source == ModelSourceKind.local ? 'local' : 'cloud',
      modelName: '',
      temperature: 0.7,
    );
    if (created.template.id != kNoTemplate) {
      conv.messages.add(ChatMessage(role: 'system', content: created.template.prompt, time: DateTime.now()));
    }
    await _storage.saveConversation(conv);
    if (!mounted) return;
    setState(() {
      _conv = conv;
      _query = '';
      _searchCtrl.clear();
    });
    _inputFocus.requestFocus();
  }

  Future<void> _renameConversation(Conversation c) async {
    final controller = TextEditingController(text: c.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名对话'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: '标题'),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          GlowButton(label: '保存', height: 36, width: 80, onPressed: () => Navigator.pop(ctx, controller.text.trim())),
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
      builder: (ctx) => AlertDialog(
        title: const Text('删除对话？'),
        content: Text('将删除「${c.title}」及其全部消息与统计。', style: EndText.bodySecondary),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('删除', style: TextStyle(color: EndColors.error))),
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
    showDialog(context: context, builder: (_) => const SettingsDialog());
  }

  void _openPlatform() {
    final api = _storage.selectedApi;
    final url = switch (api?.provider) {
      'qwen' => 'https://bailian.console.aliyun.com/',
      'zhipu' => 'https://open.bigmodel.cn/',
      _ => 'https://platform.deepseek.com/api_keys',
    };
    openExternalUrl(url);
  }

  void _showApiWarning() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('请先在 API 设置中填写 API Key'),
        action: SnackBarAction(label: '去设置', textColor: EndColors.textPrimary, onPressed: _openSettings),
      ),
    );
  }

  /// 流式输出时跟随底部：仅当用户停留在底部附近，避免打断向上翻阅
  void _followBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final pos = _scroll.position;
      if (pos.maxScrollExtent - pos.pixels < 180) {
        _scroll.jumpTo(pos.maxScrollExtent);
      }
    });
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      if (animate) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }
}

// ==================== 消息气泡 ====================

/// 用户消息：右对齐渐变气泡，悬停显示复制按钮
class _UserMessage extends StatelessWidget {
  const _UserMessage({required this.text, required this.spec});

  final String text;
  final EndThemeSpec spec;

  @override
  Widget build(BuildContext context) {
    final minimal = EndTheme.instance.isMinimal;
    final ip = EndTheme.instance.isIpStyle;
    return Hoverable(
      cursor: SystemMouseCursors.basic,
      onTap: null,
      builder: (context, hovered, pressed) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedOpacity(
            opacity: hovered ? 1 : 0,
            duration: EndMotion.fast,
            curve: Curves.easeOut,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, right: 4),
              child: DesktopIconButton(
                icon: Icons.copy_rounded,
                tooltip: '复制消息',
                size: 26,
                iconSize: 14,
                onPressed: hovered
                    ? () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(content: Text('已复制到剪贴板')));
                        }
                      }
                    : null,
              ),
            ),
          ),
          Flexible(
            child: Container(
              margin: const EdgeInsets.only(bottom: 12, left: 48),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: GlassBorder.ipBubbleRadius(spec, isUser: true),
                gradient: minimal ? null : spec.gradient,
                color: minimal ? EndColors.glassCard : null,
                border: minimal
                    ? Border.all(color: spec.accentA.withValues(alpha: 0.55), width: 1.3)
                    : (ip ? Border.all(color: GlassBorder.ipBorderColor(spec), width: 1.4) : null),
                boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 10)],
              ),
              child: SelectableText(
                text,
                style: TextStyle(fontSize: 14, color: EndColors.userBubbleText, height: 1.55),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// AI 消息：整宽内容卡片（代码块交给 CodeView），悬停显示复制按钮
class _AssistantMessage extends StatefulWidget {
  const _AssistantMessage({
    required this.text,
    required this.spec,
    required this.language,
    required this.onEditIde,
    required this.onExport,
  });

  final String text;
  final EndThemeSpec spec;
  final String language;
  final void Function(String code, String lang) onEditIde;
  final void Function(String code, String lang) onExport;

  @override
  State<_AssistantMessage> createState() => _AssistantMessageState();
}

class _AssistantMessageState extends State<_AssistantMessage> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final text = widget.text;
    final blocks = extractCodeBlocks(text);
    final bodyTextColor = EndColors.aiBodyText;

    Widget copyButton() => AnimatedOpacity(
          opacity: _hover ? 1 : 0,
          duration: EndMotion.fast,
          curve: Curves.easeOut,
          child: DesktopIconButton(
            icon: Icons.copy_rounded,
            tooltip: '复制回复',
            size: 26,
            iconSize: 14,
            onPressed: _hover
                ? () async {
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('已复制到剪贴板')));
                    }
                  }
                : null,
          ),
        );

    if (blocks.isEmpty) {
      return MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, right: 48),
          padding: const EdgeInsets.fromLTRB(15, 11, 10, 11),
          decoration: BoxDecoration(
            borderRadius: GlassBorder.ipBubbleRadius(spec, isUser: false),
            color: EndColors.glassCard.withValues(alpha: 0.72),
            border: Border.all(
              color: EndTheme.instance.isIpStyle
                  ? GlassBorder.ipBorderColor(spec).withValues(alpha: 0.55)
                  : spec.accentA.withValues(alpha: 0.18),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SelectableText(
                  text,
                  style: EndText.bodySecondary.copyWith(color: bodyTextColor),
                ),
              ),
              const SizedBox(width: 6),
              copyButton(),
            ],
          ),
        ),
      );
    }

    final children = <Widget>[];
    var cursor = 0;
    for (final b in blocks) {
      final start = text.indexOf('```', cursor);
      if (start > cursor) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SelectableText(
            text.substring(cursor, start).trim(),
            style: EndText.bodySecondary.copyWith(color: bodyTextColor),
          ),
        ));
      }
      final code = b.code;
      final lang = b.lang;
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: CodeView(
          code: code,
          lang: lang,
          onEditIde: () => widget.onEditIde(code, lang),
          onExport: () => widget.onExport(code, lang),
        ),
      ));
      cursor = start + 6 + b.lang.length + 1 + b.code.length;
      if (cursor > text.length) cursor = text.length;
    }
    if (cursor < text.length) {
      final rest = text.substring(cursor).trim();
      if (rest.isNotEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SelectableText(
            rest,
            style: EndText.bodySecondary.copyWith(color: bodyTextColor),
          ),
        ));
      }
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [copyButton()],
          ),
          ...children,
        ],
      ),
    );
  }
}

/// 正在思考占位（仅透明度动画，低开销）
class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator();

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    if (EndTheme.instance.animations) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: EndColors.glassCard.withValues(alpha: 0.72),
            border: Border.all(color: spec.accentA.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2.5),
                          child: Opacity(
                            opacity: 0.35 + 0.65 * ((1 - ((_c.value * 3 - i).abs() % 3) / 3).clamp(0.0, 1.0)),
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: spec.accentA,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(width: 8),
              Text('正在思考…', style: TextStyle(fontSize: 12.5, color: EndColors.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// 侧栏对话条目：悬停高亮 + 悬停操作按钮 + 右键菜单 + 按压缩放
class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.active,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
    required this.onContextMenu,
  });

  final Conversation conversation;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final void Function(Offset globalPos) onContextMenu;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    return Hoverable(
      onTap: onTap,
      onSecondaryTapDown: (d) => onContextMenu(d.globalPosition),
      builder: (context, hovered, pressed) {
        return AnimatedContainer(
          duration: EndMotion.fast,
          curve: Curves.easeOut,
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            color: active
                ? spec.accentA.withValues(alpha: 0.16)
                : (hovered ? Colors.white.withValues(alpha: EndTheme.instance.isLightSurface ? 0.5 : 0.07) : Colors.transparent),
            border: Border.all(color: active ? spec.accentA : Colors.transparent),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 10, right: 4, top: 8, bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        conversation.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: active ? spec.accentA : EndColors.textPrimary,
                          fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${WorkModeX.fromId(conversation.workMode).label} · ${conversation.language}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: EndColors.textTertiary),
                      ),
                    ],
                  ),
                ),
                // 悬停时显示操作按钮（不占位、不推动布局）
                SizedBox(
                  width: 54,
                  child: AnimatedOpacity(
                    opacity: hovered ? 1 : 0,
                    duration: EndMotion.fast,
                    curve: Curves.easeOut,
                    child: IgnorePointer(
                      ignoring: !hovered,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          DesktopIconButton(
                            icon: Icons.drive_file_rename_outline_rounded,
                            tooltip: '重命名',
                            size: 24,
                            iconSize: 14,
                            onPressed: hovered ? onRename : null,
                          ),
                          DesktopIconButton(
                            icon: Icons.delete_outline_rounded,
                            tooltip: '删除',
                            size: 24,
                            iconSize: 14,
                            color: EndColors.error,
                            onPressed: hovered ? onDelete : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}