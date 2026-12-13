import 'package:llamadart/llamadart.dart';

/// llamadart 本地推理引擎（GGUF / llama.cpp）
/// 由 LocalModelService 调用；未加载时抛 StateError
class LocalModelEngineImpl {
  static LlamaEngine? _engine;

  static bool get isLoaded => _engine != null;

  /// 停止生成标志：用户点停止后置 true，流式输出循环检查后中断
  static bool cancelRequested = false;

  static Future<void> load(String path, int contextSize) async {
    try {
      await _engine?.dispose();
    } catch (_) {}
    _engine = await LlamaEngine.load(
      LlamaModel(ModelSource.path(path)),
      params: ModelParams(contextSize: contextSize),
    );
  }

  static Future<void> unload() async {
    try {
      await _engine?.dispose();
    } catch (_) {}
    _engine = null;
  }

  /// 流式对话补全：返回完整文本，增量回调 onDelta
  /// [maxTokens] 输出长度上限，默认 384，为输入上下文保留空间（本地小模型记忆窗口有限）
  static Future<String> complete({
    required List<Map<String, String>> messages,
    required String systemPrompt,
    double temperature = 0.7,
    int maxTokens = 384,
    void Function(String)? onDelta,
  }) async {
    final engine = _engine;
    if (engine == null) {
      throw StateError('本地模型未加载');
    }
    final chat = <LlamaChatMessage>[
      if (systemPrompt.isNotEmpty)
        LlamaChatMessage(role: 'system', content: systemPrompt),
      for (final m in messages)
        LlamaChatMessage(role: m['role'] ?? 'user', content: m['content'] ?? ''),
    ];
    final sb = StringBuffer();
    cancelRequested = false;
    // 推理看门狗：60s 无输出即中断，避免低内存设备卡死
    await for (final chunk in engine
        .create(
          chat,
          params: GenerationParams(maxTokens: maxTokens, temp: temperature),
        )
        .timeout(const Duration(seconds: 60))) {
      if (cancelRequested) {
        throw Exception('已停止生成');
      }
      final delta = chunk.choices.isEmpty ? null : chunk.choices.first.delta.content;
      if (delta != null && delta.isNotEmpty) {
        sb.write(delta);
        onDelta?.call(delta);
      }
    }
    return sb.toString();
  }
}
