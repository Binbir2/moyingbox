/// 单条对话消息
class ChatMessage {
  ChatMessage({required this.role, required this.content, this.time});

  final String role; // system / user / assistant
  String content;
  DateTime? time;

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
        'time': time?.toIso8601String(),
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        role: json['role'] as String? ?? 'user',
        content: json['content'] as String? ?? '',
        time: json['time'] != null ? DateTime.tryParse(json['time'] as String) : null,
      );
}

/// 一次 API 调用的用量统计
class UsageRecord {
  UsageRecord({
    required this.promptTokens,
    required this.completionTokens,
    required this.cost,
    this.cacheHitTokens = 0,
  });

  final int promptTokens;
  final int completionTokens;
  final double cost; // 元
  /// 命中上下文缓存的 token 数（接口未返回时为 0）
  final int cacheHitTokens;
}

/// 一次对话（会话）
/// 会话独立绑定：API 提供商 + 模型 + 工作模式 + 模板 + 思考强度（互不影响其他会话）
class Conversation {
  Conversation({
    required this.id,
    required this.title,
    required this.language,
    required this.systemPrompt,
    required this.createdAt,
    this.provider = '',
    this.apiId = '',
    this.modelName = '',
    this.workMode = 'normal',
    this.templateId = 'none',
    this.modelSource = 'cloud',
    this.temperature = 0.7,
    this.iterationName = '',
  });

  final String id;
  String title;
  String language;
  String systemPrompt;
  final DateTime createdAt;
  DateTime updatedAt = DateTime.now();

  /// 模型大类：'cloud' 付费云端模型 / 'local' 本地离线模型
  String modelSource;
  /// 会话绑定的提供商（'deepseek'/'qwen'，空则跟随当前选中 API）
  String provider;
  /// 会话绑定的已保存 API 凭证 id（空则按 provider 回退匹配，再回退全局选中 API）
  String apiId;
  /// 会话绑定的模型名（空则跟随当前选中 API 的模型；本地模型存本地模型 id）
  String modelName;
  /// 工作模式：normal / code / guide
  String workMode;
  /// 当前使用的模板 id（'none' 表示不使用模板）
  String templateId;
  /// 思考强度（temperature 0.0~2.0）
  double temperature;

  /// 当前迭代名（横屏每轮对话 = 一次迭代，如「迭代_求最大公约数」；空 = 未命名）
  String iterationName;

  /// 早期对话的压缩摘要（空 = 尚未压缩）
  String summarizedPrefix = '';
  /// 已被摘要覆盖的非 system 消息条数
  int summarizedCount = 0;

  /// 是否使用模板
  bool get usesTemplate => templateId != 'none';

  final List<ChatMessage> messages = [];
  int totalPromptTokens = 0;
  int totalCompletionTokens = 0;
  int totalCacheHitTokens = 0;
  double totalCost = 0.0;

  int get totalTokens => totalPromptTokens + totalCompletionTokens;

  /// 缓存命中率（%）；无 prompt token 数据时返回 -1 表示接口未返回
  double get cacheHitRate =>
      totalPromptTokens <= 0 ? -1 : (totalCacheHitTokens / totalPromptTokens * 100).clamp(0, 100);

  /// 估算当前上下文 token 数（中文约 1 字 ≈ 1 token，英文约 4 字符 ≈ 1 token，取折中）
  int get contextTokens {
    var chars = 0;
    for (final m in messages) {
      chars += m.content.length;
    }
    return (chars / 1.6).ceil();
  }

  /// 上下文容量占用率（%）；[window] 为模型上下文窗口大小
  double contextUsage(int window) =>
      window <= 0 ? 0 : (contextTokens / window * 100).clamp(0, 100);

  void addUsage(UsageRecord r) {
    totalPromptTokens += r.promptTokens;
    totalCompletionTokens += r.completionTokens;
    totalCacheHitTokens += r.cacheHitTokens;
    totalCost += r.cost;
    updatedAt = DateTime.now();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'language': language,
        'systemPrompt': systemPrompt,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'provider': provider,
        'apiId': apiId,
        'modelName': modelName,
        'workMode': workMode,
        'templateId': templateId,
        'modelSource': modelSource,
        'temperature': temperature,
        'iterationName': iterationName,
        'summarizedPrefix': summarizedPrefix,
        'summarizedCount': summarizedCount,
        'messages': messages.map((m) => m.toJson()).toList(),
        'totalPromptTokens': totalPromptTokens,
        'totalCompletionTokens': totalCompletionTokens,
        'totalCacheHitTokens': totalCacheHitTokens,
        'totalCost': totalCost,
      };

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final c = Conversation(
      id: json['id'] as String,
      title: json['title'] as String? ?? '新对话',
      language: json['language'] as String? ?? 'Python',
      systemPrompt: json['systemPrompt'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      provider: json['provider'] as String? ?? '',
      apiId: json['apiId'] as String? ?? '',
      modelName: json['modelName'] as String? ?? '',
      workMode: json['workMode'] as String? ?? 'normal',
      templateId: json['templateId'] as String? ?? 'none',
      modelSource: json['modelSource'] as String? ?? 'cloud',
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.7,
      iterationName: json['iterationName'] as String? ?? '',
    );
    c.updatedAt = DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now();
    c.summarizedPrefix = json['summarizedPrefix'] as String? ?? '';
    c.summarizedCount = (json['summarizedCount'] as num?)?.toInt() ?? 0;
    final msgs = json['messages'] as List? ?? [];
    for (final m in msgs) {
      c.messages.add(ChatMessage.fromJson(m as Map<String, dynamic>));
    }
    c.totalPromptTokens = (json['totalPromptTokens'] as num?)?.toInt() ?? 0;
    c.totalCompletionTokens = (json['totalCompletionTokens'] as num?)?.toInt() ?? 0;
    c.totalCacheHitTokens = (json['totalCacheHitTokens'] as num?)?.toInt() ?? 0;
    c.totalCost = (json['totalCost'] as num?)?.toDouble() ?? 0.0;
    return c;
  }
}
