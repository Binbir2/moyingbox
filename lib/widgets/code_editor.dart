import 'package:flutter/material.dart';

import '../theme/end_theme.dart';
import '../theme/motion.dart';
import '../theme/theme_controller.dart';

/// 轻量代码编辑器：行号 + 等宽字体 + 可编辑 + 勾选行/段落向 AI 提问。
/// 行号栏与内容区共用同一个 ScrollController，避免多视图 attach 同一控制器导致闪退。
class CodeEditor extends StatefulWidget {
  const CodeEditor({
    super.key,
    required this.controller,
    this.language = 'C++',
    this.onChanged,
    this.onAskSelected,
  });

  final TextEditingController controller;
  final String language;
  final ValueChanged<String>? onChanged;

  /// 用户勾选若干行并确认后回调选中代码（可为空）
  final ValueChanged<String>? onAskSelected;

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  final ScrollController _codeScroll = ScrollController(); // 编辑 TextField
  final ScrollController _lineScroll = ScrollController(); // 行号栏（跟随 _codeScroll 平移）
  final ScrollController _selectScroll = ScrollController(); // 选择模式
  bool _selectMode = false;
  final Set<int> _selected = {};

  // 行高固定：monospace 13.5 × height 1.5 = 20.25，行号与代码逐行一致
  static const double _lineHeight = 20.25;

  @override
  void initState() {
    super.initState();
    // 行号栏跟随编辑区滚动（独立 controller + jumpTo，避免双视图 attach 同一控制器闪退）
    _codeScroll.addListener(_syncLineScroll);
  }

  void _syncLineScroll() {
    if (_lineScroll.hasClients && _codeScroll.hasClients) {
      _lineScroll.jumpTo(_codeScroll.position.pixels);
    }
  }

  @override
  void dispose() {
    _codeScroll.removeListener(_syncLineScroll);
    _codeScroll.dispose();
    _lineScroll.dispose();
    _selectScroll.dispose();
    super.dispose();
  }

  List<String> get _lines {
    final text = widget.controller.text;
    if (text.isEmpty) return const [''];
    return text.split('\n');
  }

  void _toggleSelectMode() {
    setState(() {
      _selectMode = !_selectMode;
      _selected.clear();
    });
  }

  void _toggleLine(int i) {
    setState(() {
      if (!_selected.add(i)) _selected.remove(i);
    });
  }

  String get _selectedText {
    if (_selected.isEmpty) return '';
    final lines = _lines;
    final idx = _selected.toList()..sort();
    final buf = StringBuffer();
    for (final i in idx) {
      buf.writeln(lines[i]);
    }
    return buf.toString().trimRight();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: EndColors.codeBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: EndColors.borderInner),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: _selectMode ? _buildSelectBody() : _buildEditBody(),
          ),
          if (_selectMode) _buildSelectBar(),
        ],
      ),
    );
  }

  // ---------- 编辑模式 ----------
  // v1.7.2：行号栏独立 ListView（itemExtent 固定 + padding 与 TextField contentPadding 完全一致），
  // 通过 _codeScroll 监听 jumpTo 同步滚动，行号与代码逐行像素级对齐。
  Widget _buildEditBody() {
    return Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 行号栏
            Container(
              width: 52,
              color: EndColors.glassInput,
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.controller,
                builder: (_, v, __) {
                  final lineCount = '\n'.allMatches(v.text).length + 1;
                  return ListView.builder(
                    controller: _lineScroll,
                    primary: false,
                    itemExtent: _lineHeight,
                    padding: const EdgeInsets.only(top: 12, bottom: 12),
                    itemCount: lineCount,
                    itemBuilder: (_, i) => Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: EndColors.textTertiary,
                            fontFamily: 'monospace',
                            fontSize: 13.5,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            // 编辑区
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) => false,
                child: TextField(
                  controller: widget.controller,
                  scrollController: _codeScroll,
                  maxLines: null,
                  expands: true,
                  keyboardType: TextInputType.multiline,
                  style: TextStyle(
                    color: EndColors.codeText,
                    fontFamily: 'monospace',
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                  cursorColor: EndColors.textPrimary,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(12),
                  ),
                  onChanged: widget.onChanged,
                ),
              ),
            ),
          ],
        ),
        // 勾选提问入口
        Positioned(
          top: 6,
          right: 8,
          child: GestureDetector(
            onTap: widget.onAskSelected == null ? null : _toggleSelectMode,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: EndColors.glassInput,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: EndColors.borderInner),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.checklist_rounded, size: 13, color: EndColors.accentA(context)),
                  const SizedBox(width: 4),
                  Text(
                    '选择提问',
                    style: TextStyle(fontSize: 11, color: EndColors.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------- 选择模式：行号 + 行内容共用 _selectScroll，置于同一 ListView ----------
  Widget _buildSelectBody() {
    final spec = EndTheme.of(context);
    final lines = _lines;
    return ListView.builder(
      controller: _selectScroll,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      itemCount: lines.length,
      itemExtent: _lineHeight,
      itemBuilder: (_, i) {
        final selected = _selected.contains(i);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggleLine(i),
          child: Container(
            decoration: BoxDecoration(
              color: selected ? spec.accentA.withValues(alpha: 0.12) : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: selected ? spec.accentA : EndColors.textTertiary,
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: EndMotion.fast,
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? spec.accentA : Colors.transparent,
                    border: Border.all(
                      color: selected ? spec.accentA : EndColors.textTertiary,
                      width: 1.6,
                    ),
                  ),
                  child: selected ? Icon(Icons.check, size: 11, color: spec.btnText) : null,
                ),
                Expanded(
                  child: Text(
                    lines[i].isEmpty ? ' ' : lines[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: EndColors.codeText,
                      fontFamily: 'monospace',
                      fontSize: 13.5,
                      height: 1.5,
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

  Widget _buildSelectBar() {
    final spec = EndTheme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: EndColors.glassInput,
        border: Border(top: BorderSide(color: EndColors.borderInner)),
      ),
      child: Row(
        children: [
          Text(
            '已选 ${_selected.length} 行',
            style: TextStyle(fontSize: 12, color: EndColors.textSecondary, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _toggleSelectMode,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: EndColors.borderInner),
              ),
              child: Text('取消', style: TextStyle(fontSize: 12, color: EndColors.textSecondary)),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _selected.isEmpty
                ? null
                : () {
                    widget.onAskSelected?.call(_selectedText);
                    _toggleSelectMode();
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: spec.gradient,
                boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 8)],
              ),
              child: Text('向 AI 提问',
                  style: TextStyle(fontSize: 12, color: spec.btnText, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
