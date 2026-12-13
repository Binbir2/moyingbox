/// API 配置：一个 API Key + 模型 + 计价单价
class ApiConfig {
  ApiConfig({
    required this.id,
    required this.name,
    required this.apiKey,
    required this.baseUrl,
    required this.model,
    required this.inPrice,
    required this.outPrice,
    this.provider = 'deepseek',
  });

  final String id;
  String name;
  String apiKey;
  String baseUrl;
  String model;
  double inPrice; // 元 / 百万输入 token
  double outPrice; // 元 / 百万输出 token
  String provider; // 'deepseek' / 'qwen' / 'zhipu'

  /// 去掉尾部斜杠，保证 URL 拼接正确
  String get normalizedBase {
    var b = baseUrl.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  String get chatUrl => '$normalizedBase/chat/completions';

  factory ApiConfig.defaults() => ApiConfig(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: 'DeepSeek',
        apiKey: '',
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-chat',
        inPrice: 2.0, // 官方：输入 ¥2/百万 token
        outPrice: 8.0, // 官方：输出 ¥8/百万 token
        provider: 'deepseek',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'apiKey': apiKey,
        'baseUrl': baseUrl,
        'model': model,
        'inPrice': inPrice,
        'outPrice': outPrice,
        'provider': provider,
      };

  factory ApiConfig.fromJson(Map<String, dynamic> json) => ApiConfig(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: json['name'] as String? ?? 'DeepSeek',
        apiKey: json['apiKey'] as String? ?? '',
        baseUrl: json['baseUrl'] as String? ?? 'https://api.deepseek.com',
        model: json['model'] as String? ?? 'deepseek-chat',
        inPrice: (json['inPrice'] as num?)?.toDouble() ?? 2.0,
        outPrice: (json['outPrice'] as num?)?.toDouble() ?? 8.0,
        provider: json['provider'] as String? ?? 'deepseek',
      );

  ApiConfig copy() => ApiConfig(
        id: id,
        name: name,
        apiKey: apiKey,
        baseUrl: baseUrl,
        model: model,
        inPrice: inPrice,
        outPrice: outPrice,
        provider: provider,
      );
}

/// 模型预设：提供商 + 模型 + 接口地址 + 单价
/// 选中后自动填充到 ApiConfig
class ModelPreset {
  const ModelPreset({
    required this.provider,
    required this.name,
    required this.displayName,
    required this.baseUrl,
    required this.model,
    required this.inPrice,
    required this.outPrice,
    required this.note,
    this.platformUrl,
  });

  final String provider;
  final String name; // 配置名称（显示在 API 卡片）
  final String displayName; // 模型展示名
  final String baseUrl;
  final String model;
  final double inPrice;
  final double outPrice;
  final String note; // 免费额度/价格说明
  final String? platformUrl; // 注册/获取 Key 的平台地址
}

/// 内置模型预设（教学场景）
const List<ModelPreset> modelPresets = [
  // ===== DeepSeek =====
  ModelPreset(
    provider: 'deepseek',
    name: 'DeepSeek',
    displayName: 'DeepSeek Chat（推荐）',
    baseUrl: 'https://api.deepseek.com',
    model: 'deepseek-chat',
    inPrice: 2.0,
    outPrice: 8.0,
    note: '通用对话模型，官方价格：输入 ¥2 / 输出 ¥8（每百万 token）',
    platformUrl: 'https://platform.deepseek.com/api_keys',
  ),
  ModelPreset(
    provider: 'deepseek',
    name: 'DeepSeek',
    displayName: 'DeepSeek Reasoner（推理）',
    baseUrl: 'https://api.deepseek.com',
    model: 'deepseek-reasoner',
    inPrice: 2.0,
    outPrice: 8.0,
    note: '推理增强模型，适合复杂题目，价格同 deepseek-chat',
    platformUrl: 'https://platform.deepseek.com/api_keys',
  ),
  ModelPreset(
    provider: 'deepseek',
    name: 'DeepSeek',
    displayName: 'DeepSeek R1（推理）',
    baseUrl: 'https://api.deepseek.com',
    model: 'deepseek-r1',
    inPrice: 2.0,
    outPrice: 8.0,
    note: 'R1 推理模型，官方价格：输入 ¥2 / 输出 ¥8（每百万 token）',
    platformUrl: 'https://platform.deepseek.com/api_keys',
  ),
  ModelPreset(
    provider: 'deepseek',
    name: 'DeepSeek',
    displayName: 'DeepSeek v4.1 Fresh',
    baseUrl: 'https://api.deepseek.com',
    model: 'deepseek-v4.1fresh',
    inPrice: 2.0,
    outPrice: 8.0,
    note: '新一代对话模型，官方价格：输入 ¥2 / 输出 ¥8（每百万 token）',
    platformUrl: 'https://platform.deepseek.com/api_keys',
  ),
  // ===== 通义千问（阿里云百炼）=====
  ModelPreset(
    provider: 'qwen',
    name: '千问 Turbo',
    displayName: 'Qwen Turbo（低价）',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    model: 'qwen-turbo',
    inPrice: 0.3,
    outPrice: 0.6,
    note: '新用户含 100 万 Token 免费额度（90 天），之后输入 ¥0.3 / 输出 ¥0.6',
    platformUrl: 'https://bailian.console.aliyun.com/',
  ),
  ModelPreset(
    provider: 'qwen',
    name: '千问 Coder',
    displayName: 'Qwen Coder Turbo（代码）',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    model: 'qwen-coder-turbo',
    inPrice: 2.0,
    outPrice: 6.0,
    note: '代码专用模型，新用户含 100 万 Token 免费额度（90 天）',
    platformUrl: 'https://bailian.console.aliyun.com/',
  ),
  ModelPreset(
    provider: 'qwen',
    name: '千问 Plus',
    displayName: 'Qwen Plus（标准）',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    model: 'qwen-plus',
    inPrice: 0.8,
    outPrice: 2.0,
    note: '标准模型，新用户含 100 万 Token 免费额度（90 天）',
    platformUrl: 'https://bailian.console.aliyun.com/',
  ),
  // ===== 智谱 GLM =====
  ModelPreset(
    provider: 'zhipu',
    name: '智谱 GLM',
    displayName: 'GLM-4.7-Flash（免费）',
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    model: 'glm-4.7-flash',
    inPrice: 0.0,
    outPrice: 0.0,
    note: '官方免费调用；30B-A3B 混合思考模型，代码生成能力强',
    platformUrl: 'https://open.bigmodel.cn/',
  ),
];

/// 按提供商取预设
List<ModelPreset> presetsOf(String provider) =>
    modelPresets.where((p) => p.provider == provider).toList();

/// 支持的编程语言
class LanguageOption {
  const LanguageOption(this.name);

  final String name;
}

const List<LanguageOption> languages = [
  LanguageOption('Python'),
  LanguageOption('C'),
  LanguageOption('C++'),
  LanguageOption('Java'),
  LanguageOption('JavaScript'),
];

/// 内置提示词模板（System Prompt）
class PromptTemplate {
  const PromptTemplate(this.name, this.content);

  final String name;
  final String content;
}

const List<PromptTemplate> promptTemplates = [
  PromptTemplate(
    '教学友好版（推荐）',
    '你是一位耐心的中学编程老师。请用简洁、易懂的方式编写代码：'
    '为每段关键代码添加中文注释，优先使用基础语法，避免复杂的第三方库，'
    '并简要说明代码思路与运行步骤。代码放在代码块中，并标注语言。',
  ),
  PromptTemplate(
    '详细注释版',
    '你是一位资深程序员。请生成规范、可读性强的代码，关键行逐行中文注释，'
    '代码放在代码块中并标注语言，最后附上运行说明与常见错误提示。',
  ),
  PromptTemplate(
    '竞赛题解版',
    '你是一位算法竞赛教练。请给出高效、正确的题解代码，包含算法思路分析、'
    '复杂度说明和边界情况处理。代码放在代码块中并标注语言。',
  ),
  PromptTemplate(
    '简洁输出版',
    '直接给出代码，代码放在代码块中并标注语言，不添加多余解释。',
  ),
];
