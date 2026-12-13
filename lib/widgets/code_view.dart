import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';

/// 从 AI 回复文本中提取 ```lang ... ``` 代码块
List<({String lang, String code})> extractCodeBlocks(String text) {
  final result = <({String lang, String code})>[];
  final re = RegExp(r'```([a-zA-Z+#]*)\s*\n([\s\S]*?)```');
  for (final m in re.allMatches(text)) {
    final lang = m.group(1)?.trim() ?? '';
    final code = (m.group(2) ?? '').trim();
    if (code.isNotEmpty) {
      result.add((lang: lang, code: code));
    }
  }
  return result;
}

/// 带简单语法高亮的代码展示卡片（主题驱动）
class CodeView extends StatelessWidget {
  const CodeView({
    super.key,
    required this.code,
    this.lang = '',
    this.onExport,
    this.onEditIde,
  });

  final String code;
  final String lang;

  /// 导出代码文件（按语言后缀，系统文件选择器）
  final VoidCallback? onExport;

  /// 在 IDE 工作台中继续编辑并询问
  final VoidCallback? onEditIde;

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);
    final label = lang.isEmpty ? '代码' : lang.toUpperCase();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: EndColors.codeBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: spec.accentA.withValues(alpha: 0.22)),
        boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 12, spreadRadius: -6)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: spec.accentA.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: LayoutBuilder(builder: (context, box) {
              // 窄屏（手机 360dp）只保留图标，防止右侧操作组溢出压住代码
              final dense = box.maxWidth < 520;
              return Row(
              children: [
                Icon(Icons.code_rounded, size: 14, color: spec.accentB),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: spec.accentB,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                _CodeAction(
                  icon: Icons.copy_rounded,
                  label: '复制',
                  dense: dense,
                  filled: false,
                  spec: spec,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('代码已复制到剪贴板')),
                    );
                  },
                ),
                if (onEditIde != null) ...[
                  const SizedBox(width: 6),
                  _CodeAction(
                    icon: Icons.edit_note_rounded,
                    label: '在IDE中编辑',
                    dense: dense,
                    filled: false,
                    spec: spec,
                    onTap: onEditIde,
                  ),
                ],
                if (onExport != null) ...[
                  const SizedBox(width: 6),
                  _CodeAction(
                    icon: Icons.outbox_rounded,
                    label: '导出代码文件',
                    dense: dense,
                    filled: true,
                    spec: spec,
                    onTap: onExport,
                  ),
                ],
              ],
            );
            }),
          ),
          // 代码区：行号栏与代码逐行对齐（同一 split，天然一一对应，空行带号）
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 行号栏：固定不横向滚动，右对齐
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < code.split('\n').length; i++)
                      Text(
                        '${i + 1}',
                        style: EndText.mono.copyWith(
                          fontSize: 12.5,
                          height: 1.5,
                          color: EndColors.codeComment,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                // 代码：逐行高亮，与行号同高
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final span in _highlightLines(code, lang))
                      Text.rich(
                        span,
                        style: EndText.mono.copyWith(
                          fontSize: 12.5,
                          height: 1.5,
                          color: EndColors.codeText,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CodeAction extends StatelessWidget {
  const _CodeAction({
    required this.icon,
    required this.label,
    required this.filled,
    required this.spec,
    this.dense = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final bool dense;
  final EndThemeSpec spec;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textColor = filled ? spec.btnText : spec.accentA;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 9, vertical: dense ? 5 : 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          gradient: filled ? spec.gradient : null,
          color: filled ? null : spec.accentA.withValues(alpha: 0.1),
          border: filled ? null : Border.all(color: spec.accentA.withValues(alpha: 0.5)),
          boxShadow: filled
              ? [BoxShadow(color: spec.glowColor, blurRadius: 8)]
              : null,
        ),
        child: dense
            ? Tooltip(
                message: label,
                waitDuration: const Duration(milliseconds: 600),
                child: Icon(icon, size: 14, color: textColor),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 13, color: textColor),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(fontSize: 11, color: textColor, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
      ),
    );
  }
}

// ---------------- 简单语法高亮 ----------------
const _keywordPattern =
    r'\b(def|return|if|elif|else|for|while|import|from|as|class|int|float|str|bool|None|True|False|'
    r'print|break|continue|try|except|finally|pass|lambda|global|nonlocal|raise|with|in|is|and|or|not|'
    r'include|using|namespace|void|main|public|private|protected|static|final|const|var|let|function|'
    r'new|this|sizeof|typedef|struct|enum|switch|case|default|do|char|double|long|short|unsigned|signed|'
    r'printf|scanf|cout|cin|endl|System|stdio|iostream|std|string|vector|map|return|template|typename|'
    r'async|await|constexpr|nullptr|override|virtual|delete|malloc|free)\b';

const _stringPattern =
    r"""(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'""";
final _numberPattern = RegExp(r'\b\d+(\.\d+)?\b');

final _commentPattern = RegExp(r'(#|//).*');
final _codeScanPattern = RegExp(
  '($_stringPattern)|($_keywordPattern)|(${_numberPattern.pattern})',
);

Color _colorFor(String s) {
  if (s.startsWith('"') || s.startsWith("'")) return EndColors.codeString;
  if (s.contains('.')) return const Color(0xFFFFE082);
  if (_numberPattern.hasMatch(s) && !s.contains('(')) return const Color(0xFFFFE082);
  return EndColors.codeKeyword;
}

/// 逐行语法高亮：每行返回一个 TextSpan（不含换行符），与行号栏一一对应
List<TextSpan> _highlightLines(String code, String lang) {
  final lines = code.split('\n');
  final result = <TextSpan>[];
  final plainStyle = TextStyle(color: EndColors.codeText);
  for (final rawLine in lines) {
    final line = rawLine;
    final commentMatch = _commentPattern.firstMatch(line);
    final codeEnd = commentMatch?.start ?? line.length;
    final codePart = line.substring(0, codeEnd);
    final commentPart = commentMatch?.group(0) ?? '';

    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _codeScanPattern.allMatches(codePart)) {
      if (m.start > last) {
        spans.add(TextSpan(text: codePart.substring(last, m.start), style: plainStyle));
      }
      final tok = m.group(0)!;
      spans.add(TextSpan(
        text: tok,
        style: TextStyle(color: _colorFor(tok), fontWeight: FontWeight.w600),
      ));
      last = m.end;
    }
    if (last < codePart.length) {
      spans.add(TextSpan(text: codePart.substring(last), style: plainStyle));
    }
    if (commentPart.isNotEmpty) {
      spans.add(TextSpan(
        text: commentPart,
        style: TextStyle(color: EndColors.codeComment, fontStyle: FontStyle.italic),
      ));
    }
    result.add(TextSpan(children: spans));
  }
  return result;
}
