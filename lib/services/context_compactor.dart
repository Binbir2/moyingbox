import '../models/api_config.dart';
import '../models/conversation.dart';
import 'deepseek_service.dart';

/// 上下文构建与自动压缩
///
/// 设计目标：
/// - 上下文属于「整个对话」，不再只截取最近几条；
/// - 当估算 token 接近模型窗口时，自动把早期对话压缩成一条摘要，
///   保留模板 system 与最近若干条原文；
/// - 云端走一次模型摘要（失败自动退化为规则截断）；本地模型不额外请求，
///   直接规则截断，避免在手机上二次推理造成卡顿。
class ContextCompactor {
  /// 粗略 token 估算：中文约 1 字 ≈ 1 token，英文约 4 字符 ≈ 1 token，取折中
  static int estimateTokens(Iterable<ChatMessage> msgs) {
    var chars = 0;
    for (final m in msgs) {
      chars += m.content.length;
    }
    return (chars / 1.6).ceil();
  }

  /// 构建本次发送给模型的消息列表；必要时就地更新 conv 的摘要字段。
  ///
  /// [windowTokens] 模型上下文窗口；[reserveTokens] 给回复预留的空间；
  /// [keepRecent] 触发压缩后至少保留的最近原文条数。
  static Future<List<ChatMessage>> build({
    required Conversation conv,
    ApiConfig? api,
    required int windowTokens,
    int reserveTokens = 3000,
    int keepRecent = 8,
    bool cloud = true,
  }) async {
    final systems = conv.messages.where((m) => m.role == 'system').toList();
    final nonSystem = conv.messages.where((m) => m.role != 'system').toList();

    var covered = conv.summarizedCount.clamp(0, nonSystem.length);
    var prefix = conv.summarizedPrefix;
    var tail = nonSystem.sublist(covered);

    final trigger = (windowTokens - reserveTokens).clamp(2000, windowTokens);

    List<ChatMessage> compose() {
      final out = <ChatMessage>[...systems];
      if (prefix.isNotEmpty) {
        out.add(ChatMessage(
          role: 'system',
          content: '【早期对话摘要】以下是此前对话的压缩回顾，请结合它保持连贯：\n$prefix',
        ));
      }
      out.addAll(tail);
      return out;
    }

    // 超阈值时反复压缩，直到保留最近原文且总量回到阈值内
    var guard = 0;
    while (estimateTokens(compose()) > trigger && tail.length > keepRecent && guard < 6) {
      guard++;
      final compressCount = tail.length - keepRecent;
      final batch = tail.sublist(0, compressCount);
      if (cloud && api != null) {
        final summarized = await _summarizeByModel(api, prefix, batch);
        prefix = summarized;
      } else {
        prefix = _ruleSummary(prefix, batch);
      }
      covered += compressCount;
      tail = tail.sublist(compressCount);
    }

    // 即使原文条数不足以整体压缩，但仍超窗口（单条超长），对最旧原文做硬截断保护
    if (estimateTokens(compose()) > trigger) {
      tail = _hardTrim(tail, trigger - estimateTokens(systems) - 200);
    }

    conv.summarizedPrefix = prefix;
    conv.summarizedCount = covered;
    return compose();
  }

  /// 调用模型生成摘要；失败退化为规则摘要，保证不阻断主流程
  static Future<String> _summarizeByModel(
      ApiConfig api, String oldSummary, List<ChatMessage> batch) async {
    final buf = StringBuffer();
    if (oldSummary.isNotEmpty) {
      buf.writeln('已有摘要：$oldSummary\n');
    }
    for (final m in batch) {
      final who = m.role == 'user' ? '用户' : '助手';
      var text = m.content;
      if (text.length > 1200) text = '${text.substring(0, 1200)}…(内容过长已截断)';
      buf.writeln('$who：$text');
    }
    try {
      final res = await DeepSeekService.instance.chatCompletion(
        api: api,
        language: '',
        temperature: 0.1,
        withLanguageHint: false,
        messages: [
          ChatMessage(
            role: 'user',
            content: '压缩为要点：需求、关键代码、待解决。勿复述：\n$buf',
          ),
        ],
      );
      if (res.content.trim().isNotEmpty) return res.content.trim();
      return _ruleSummary(oldSummary, batch);
    } catch (_) {
      return _ruleSummary(oldSummary, batch);
    }
  }

  /// 规则摘要（本地模型或模型摘要失败时）：提取每轮用户问题主干
  static String _ruleSummary(String oldSummary, List<ChatMessage> batch) {
    final points = <String>[];
    if (oldSummary.isNotEmpty) points.add(oldSummary);
    for (final m in batch) {
      if (m.role != 'user') continue;
      var t = m.content.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (t.length > 60) t = '${t.substring(0, 60)}…';
      if (t.isNotEmpty) points.add('· $t');
    }
    if (points.isEmpty) return '已省略更早的 ${batch.length} 条消息。';
    return '${points.join('\n')}\n（另有 ${batch.length} 条更早消息已压缩）';
  }

  /// 单条超长时的硬截断保护，从最旧的助手消息开始裁
  static List<ChatMessage> _hardTrim(List<ChatMessage> tail, int budgetChars) {
    var budget = budgetChars < 800 ? 800 : budgetChars;
    budget = (budget * 1.6).round();
    final out = <ChatMessage>[];
    for (var i = tail.length - 1; i >= 0; i--) {
      final m = tail[i];
      var content = m.content;
      if (budget - content.length < 0) {
        if (budget > 200) {
          content = '${content.substring(0, budget ~/ 1)}…(超长已截断)';
          budget = 0;
        } else {
          continue;
        }
      } else {
        budget -= content.length;
      }
      out.insert(0, ChatMessage(role: m.role, content: content, time: m.time));
    }
    return out;
  }
}
