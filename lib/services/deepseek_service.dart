import 'dart:convert';
import 'dart:collection';

import 'package:http/http.dart' as http;

import '../models/api_config.dart';
import '../models/conversation.dart';

/// 对话补全结果
class ChatResult {
  ChatResult({required this.content, required this.usage, this.fromCache = false});

  final String content;
  final UsageRecord usage;
  final bool fromCache;
}

/// DeepSeek API 调用封装
/// 对话补全 + 余额查询 + token 用量与费用计算
/// v1.7.2 优化：响应缓存(LRU)、system prompt 合并省 token、超时优化、自动重试
class DeepSeekService {
  DeepSeekService._();
  static final DeepSeekService instance = DeepSeekService._();

  static const _timeout = Duration(seconds: 45);
  static const _maxTokens = 4096;

  /// 响应缓存：LRU，最多 32 条，命中时省 token 且瞬时响应
  final LRUCache<String, ChatResult> _cache = LRUCache(maxSize: 32);

  /// 可取消的 HTTP 客户端：停止生成时 close 中断进行中的请求
  http.Client _client = http.Client();

  /// 停止生成：中断当前请求（下次自动重建客户端）
  void cancel() {
    try {
      _client.close();
    } catch (_) {}
    _client = http.Client();
  }

  /// 清空响应缓存（切换模型/API 时调用）
  void clearCache() => _cache.clear();

  /// 生成缓存 key：FNV-1a 哈希（不依赖 crypto 包）
  String _cacheKey(ApiConfig api, List<ChatMessage> messages, double temp) {
    var hash = 0xcbf29ce4;
    void mix(String s) {
      for (final c in s.codeUnits) {
        hash = (hash ^ c) & 0xFFFFFFFF;
        hash = (hash + ((hash << 1) + (hash << 4) + (hash << 7) + (hash << 8) + (hash << 24))) & 0xFFFFFFFF;
      }
    }
    mix('${api.model}:$temp:');
    for (final m in messages) {
      mix(m.role);
      mix(':');
      mix(m.content);
      mix('|');
    }
    return hash.toRadixString(16);
  }

  /// 对话补全（非流式）
  /// v1.7.2：响应缓存命中瞬时返回、system prompt 合并省 token、45s 超时
  Future<ChatResult> chatCompletion({
    required ApiConfig api,
    required List<ChatMessage> messages,
    required String language,
    double temperature = 0.3,
    bool withLanguageHint = true,
    String? extraSystem,
  }) async {
    // 1. 缓存命中检查（完全相同的请求瞬时返回，省 token）
    final key = _cacheKey(api, messages, temperature);
    final cached = _cache.get(key);
    if (cached != null) {
      return ChatResult(
        content: cached.content,
        usage: UsageRecord(
          promptTokens: cached.usage.promptTokens,
          completionTokens: cached.usage.completionTokens,
          cost: 0, // 缓存命中不扣费
          cacheHitTokens: cached.usage.promptTokens,
        ),
        fromCache: true,
      );
    }

    // 2. 构建 payload：合并 system prompt，减少消息条数省 token
    final systems = <String>[];
    final payload = <Map<String, String>>[];
    for (final m in messages) {
      if (m.role == 'system') {
        systems.add(m.content);
      } else {
        payload.add({'role': m.role, 'content': m.content});
      }
    }
    if (extraSystem != null && extraSystem.isNotEmpty) {
      systems.add(extraSystem);
    } else if (withLanguageHint && language.isNotEmpty) {
      systems.add('用$language回复。');
    }
    if (systems.isNotEmpty) {
      payload.insert(0, {'role': 'system', 'content': systems.join('\n')});
    }

    final body = jsonEncode({
      'model': api.model,
      'messages': payload,
      'stream': false,
      'temperature': temperature,
      'top_p': 0.9,
      'max_tokens': _maxTokens,
    });

    // 3. 一次自动重试：网络抖动/5xx 时重试一次
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final resp = await _client
            .post(
              Uri.parse(api.chatUrl),
              headers: {
                'Authorization': 'Bearer ${api.apiKey}',
                'Content-Type': 'application/json',
                'Accept-Encoding': 'gzip',
              },
              body: body,
            )
            .timeout(_timeout);

        if (resp.statusCode == 200) {
          final json = jsonDecode(resp.body) as Map<String, dynamic>;
          final content = (json['choices'] as List).first['message']['content'] as String? ?? '';
          final usageJson = json['usage'] as Map<String, dynamic>? ?? const {};
          final promptTokens = (usageJson['prompt_tokens'] as num?)?.toInt() ?? 0;
          final completionTokens = (usageJson['completion_tokens'] as num?)?.toInt() ?? 0;
          final cacheHitTokens =
              (usageJson['prompt_cache_hit_tokens'] as num?)?.toInt() ??
                  (usageJson['cached_tokens'] as num?)?.toInt() ?? 0;

          final cost = (promptTokens / 1000000.0 * api.inPrice) +
              (completionTokens / 1000000.0 * api.outPrice);

          final result = ChatResult(
            content: content,
            usage: UsageRecord(
              promptTokens: promptTokens,
              completionTokens: completionTokens,
              cost: cost,
              cacheHitTokens: cacheHitTokens,
            ),
          );
          // 写入缓存（仅缓存非空、非超长回复）
          if (content.isNotEmpty && content.length < 8000) {
            _cache.put(key, result);
          }
          return result;
        }

        // 5xx 或 429 可重试；4xx 直接抛错
        if (resp.statusCode >= 500 || resp.statusCode == 429) {
          if (attempt == 0) {
            await Future.delayed(const Duration(milliseconds: 600));
            continue;
          }
        }
        throw _apiError(resp.statusCode, resp.body);
      } catch (e) {
        if (attempt == 0 && e is! Exception) {
          await Future.delayed(const Duration(milliseconds: 600));
          continue;
        }
        rethrow;
      }
    }
    throw Exception('请求失败，请稍后重试');
  }

  /// 测试连接：校验 API Key、接口连通性与模型可调用性
  /// 使用极小的 max_tokens 请求，不产生实质费用
  Future<String> testConnection(ApiConfig api) async {
    try {
      final resp = await http
          .post(
            Uri.parse(api.chatUrl),
            headers: {
              'Authorization': 'Bearer ${api.apiKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': api.model,
              'messages': [
                {'role': 'user', 'content': 'ping'},
              ],
              'max_tokens': 1,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final providerName = switch (api.provider) {
          'qwen' => '通义千问',
          'zhipu' => '智谱 GLM',
          _ => 'DeepSeek',
        };
        return '连接成功：$providerName 模型 ${api.model} 可正常调用';
      }
      return '连接失败：${_apiError(resp.statusCode, resp.body)}';
    } catch (e) {
      return '连接失败：$e';
    }
  }

  /// 将 HTTP 状态码转成可读的中文错误
  Exception _apiError(int status, String body) {
    String message;
    switch (status) {
      case 401:
        message = 'API Key 无效或已过期，请到设置中检查密钥。';
      case 402:
        message = '账户余额不足，请到 DeepSeek 平台充值。';
      case 403:
        message = '无权访问该接口。';
      case 404:
        message = '接口地址或模型名称错误，请检查 Base URL / 模型名。';
      case 429:
        message = '请求过于频繁，请稍后重试。';
      case 500:
      case 502:
      case 503:
        message = 'DeepSeek 服务暂时不可用，请稍后重试。';
      default:
        message = '请求失败（HTTP $status）。';
    }
    // 尝试提取官方返回的 error message
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      final err = json['error'] as Map<String, dynamic>?;
      if (err != null && err['message'] != null) {
        message = '$message 详情：${err['message']}';
      }
    } catch (_) {}
    return Exception(message);
  }
}

/// 简单 LRU 缓存：超出 maxSize 时淘汰最久未访问项
class LRUCache<K, V> {
  LRUCache({this.maxSize = 32});
  final int maxSize;
  final LinkedHashMap<K, V> _map = LinkedHashMap();

  V? get(K key) {
    if (!_map.containsKey(key)) return null;
    // 移到末尾（最近使用）
    final v = _map.remove(key);
    if (v == null) return null;
    _map[key] = v;
    return v;
  }

  void put(K key, V value) {
    if (_map.containsKey(key)) _map.remove(key);
    _map[key] = value;
    while (_map.length > maxSize) {
      _map.remove(_map.keys.first);
    }
  }

  void clear() => _map.clear();
}
