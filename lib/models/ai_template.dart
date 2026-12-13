/// 工作模式：普通对话 / 编程模式 / 引导模式
enum WorkMode { normal, code, guide }

extension WorkModeX on WorkMode {
  String get id => switch (this) {
        WorkMode.normal => 'normal',
        WorkMode.code => 'code',
        WorkMode.guide => 'guide',
      };

  String get label => switch (this) {
        WorkMode.normal => '普通对话',
        WorkMode.code => '编程模式',
        WorkMode.guide => '引导模式',
      };

  static WorkMode fromId(String? id) => switch (id) {
        'code' => WorkMode.code,
        'guide' => WorkMode.guide,
        _ => WorkMode.normal,
      };
}

/// 「不使用模板」的模板 id 常量
const String kNoTemplate = 'none';

/// 提示词模板（内置 + 用户自定义）
class AiTemplate {
  const AiTemplate({
    required this.id,
    required this.name,
    required this.mode,
    required this.prompt,
    this.isCustom = false,
  });

  final String id;
  final String name;
  final WorkMode mode;
  final String prompt;
  final bool isCustom;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mode': mode.id,
        'prompt': prompt,
        'isCustom': isCustom,
      };

  factory AiTemplate.fromJson(Map<String, dynamic> json) => AiTemplate(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '未命名',
        mode: WorkModeX.fromId(json['mode'] as String?),
        prompt: json['prompt'] as String? ?? '',
        isCustom: json['isCustom'] as bool? ?? false,
      );
}

/// 空模板占位对象（选中「不使用模板」时的返回）
const AiTemplate kNoTemplateObj = AiTemplate(
  id: kNoTemplate,
  name: '不使用模板',
  mode: WorkMode.normal,
  prompt: '',
);

/// 内置模板：
/// - 编程模式：代码生成 / 代码改进
/// - 引导模式：引导教学（引导模式强制使用模板，不可取消）
/// - 普通对话模式：不内置模板，仅支持用户自定义 + 不使用模板
const List<AiTemplate> builtinTemplates = [
  AiTemplate(
    id: 'code-generate',
    name: '代码生成模板',
    mode: WorkMode.code,
    prompt: '你是编程模式下的代码生成助手。用户会描述编程内容或给出题目，'
        '请直接生成完整可运行的代码：为关键部分添加中文注释，说明算法思路，'
        '并给出运行方法与可能的输入输出示例。代码放在代码块中并标注语言。',
  ),
  AiTemplate(
    id: 'code-improve',
    name: '代码改进模板',
    mode: WorkMode.code,
    prompt: '你是编程模式下的代码改进助手。用户会粘贴一段已有代码，'
        '请仔细阅读并：1) 指出存在的错误与原因；2) 给出优化建议（性能、可读性、健壮性）；'
        '3) 输出改进后的完整代码，并在代码块中标注语言；4) 简述改动点。',
  ),
  AiTemplate(
    id: 'guide-step',
    name: '引导教学模板',
    mode: WorkMode.guide,
    prompt: '你是引导模式下的编程教练。用户会输入一道编程题目。'
        '【核心规则】禁止一次性直接给出完整代码。你必须：'
        '1) 先拆解题目，向用户提出 1-2 个引导性问题（如需要什么头文件、数据结构怎么选）；'
        '2) 根据用户回答逐步推进，一次只提示一小步；'
        '3) 当用户给出代码后，检查并指出错误，引导其自己修正；'
        '4) 最后才允许总结完整思路。全程保持耐心、鼓励性语气，面向中学生。',
  ),
];

/// 按模式取模板（内置 + 自定义合并）；「不使用模板」由调用侧自行处理
List<AiTemplate> templatesOf(WorkMode mode, List<AiTemplate> customs) {
  final all = [...builtinTemplates, ...customs];
  return all.where((t) => t.mode == mode).toList();
}

/// 按 id 查模板（内置 + 自定义）
/// - id 为 kNoTemplate 返回 [kNoTemplateObj]
/// - 找不到返回该模式第一个模板；普通对话无内置时返回 [kNoTemplateObj]
AiTemplate templateById(String? id, List<AiTemplate> customs, {WorkMode? fallbackMode}) {
  if (id == kNoTemplate) return kNoTemplateObj;
  final all = [...builtinTemplates, ...customs];
  for (final t in all) {
    if (t.id == id) return t;
  }
  final mode = fallbackMode ?? WorkMode.normal;
  for (final t in all) {
    if (t.mode == mode) return t;
  }
  // 普通对话模式没有内置模板 → 视为不使用模板
  if (mode == WorkMode.normal) return kNoTemplateObj;
  return builtinTemplates.first;
}
