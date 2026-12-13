import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_template.dart';
import '../models/api_config.dart';
import '../models/conversation.dart';

/// 本地持久化存储（shared_preferences）
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  static const _kApiConfigs = 'endforge.apiConfigs';
  static const _kSelectedApi = 'endforge.selectedApiId';
  static const _kConversations = 'endforge.conversations';
  static const _kCurrentConversation = 'endforge.currentConversationId';
  static const _kGlobalPromptTokens = 'endforge.globalPromptTokens';
  static const _kGlobalCompletionTokens = 'endforge.globalCompletionTokens';
  static const _kGlobalCost = 'endforge.globalCost';
  static const _kCustomTemplates = 'endforge.customTemplates';

  late SharedPreferences _prefs;

  List<ApiConfig> apiConfigs = [];
  String? selectedApiId;
  List<Conversation> conversations = [];
  String? currentConversationId;
  List<AiTemplate> customTemplates = [];

  int globalPromptTokens = 0;
  int globalCompletionTokens = 0;
  double globalCost = 0.0;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();

    // API 配置
    final apiJson = _prefs.getString(_kApiConfigs);
    if (apiJson != null) {
      final list = jsonDecode(apiJson) as List;
      apiConfigs = list
          .map((e) => ApiConfig.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    selectedApiId = _prefs.getString(_kSelectedApi);

    // 对话
    final convJson = _prefs.getString(_kConversations);
    if (convJson != null) {
      final list = jsonDecode(convJson) as List;
      conversations = list
          .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    currentConversationId = _prefs.getString(_kCurrentConversation);

    // 自定义模板
    final tplJson = _prefs.getString(_kCustomTemplates);
    if (tplJson != null) {
      final list = jsonDecode(tplJson) as List;
      customTemplates = list
          .map((e) => AiTemplate.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    globalPromptTokens = _prefs.getInt(_kGlobalPromptTokens) ?? 0;
    globalCompletionTokens = _prefs.getInt(_kGlobalCompletionTokens) ?? 0;
    globalCost = _prefs.getDouble(_kGlobalCost) ?? 0.0;

    // 兜底：没有任何配置时给一个默认空配置
    if (apiConfigs.isEmpty) {
      apiConfigs.add(ApiConfig.defaults());
      selectedApiId = apiConfigs.first.id;
      await _saveApiConfigs();
    }
    if (selectedApiId == null || !apiConfigs.any((c) => c.id == selectedApiId)) {
      selectedApiId = apiConfigs.first.id;
      await _saveSelected();
    }
  }

  // ---------- API 配置 ----------
  ApiConfig? get selectedApi {
    for (final c in apiConfigs) {
      if (c.id == selectedApiId) return c;
    }
    return apiConfigs.isEmpty ? null : apiConfigs.first;
  }

  /// 按提供商找第一个可用 API（会话模型选择用）
  ApiConfig? apiOf(String provider) {
    for (final c in apiConfigs) {
      if (c.provider == provider && c.apiKey.isNotEmpty) return c;
    }
    // 找不到同提供商，退回全局选中
    return selectedApi;
  }

  /// 按凭证 id 精确查找（会话绑定 apiId 用）
  ApiConfig? apiById(String id) {
    for (final c in apiConfigs) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> addApi(ApiConfig config) async {
    apiConfigs.add(config);
    if (apiConfigs.length == 1 || selectedApiId == null) {
      selectedApiId = config.id;
    }
    await _saveApiConfigs();
    await _saveSelected();
  }

  Future<void> updateApi(ApiConfig config) async {
    final idx = apiConfigs.indexWhere((c) => c.id == config.id);
    if (idx >= 0) {
      apiConfigs[idx] = config;
    }
    await _saveApiConfigs();
  }

  Future<void> removeApi(String id) async {
    apiConfigs.removeWhere((c) => c.id == id);
    if (selectedApiId == id) {
      selectedApiId = apiConfigs.isEmpty ? null : apiConfigs.first.id;
    }
    await _saveApiConfigs();
    await _saveSelected();
  }

  Future<void> selectApi(String id) async {
    selectedApiId = id;
    await _saveSelected();
  }

  Future<void> _saveApiConfigs() async {
    await _prefs.setString(
        _kApiConfigs, jsonEncode(apiConfigs.map((c) => c.toJson()).toList()));
  }

  Future<void> _saveSelected() async {
    if (selectedApiId == null) {
      await _prefs.remove(_kSelectedApi);
    } else {
      await _prefs.setString(_kSelectedApi, selectedApiId!);
    }
  }

  // ---------- 自定义模板 ----------
  Future<void> addTemplate(AiTemplate t) async {
    customTemplates.add(t);
    await _saveTemplates();
  }

  Future<void> updateTemplate(AiTemplate t) async {
    final idx = customTemplates.indexWhere((x) => x.id == t.id);
    if (idx >= 0) customTemplates[idx] = t;
    await _saveTemplates();
  }

  Future<void> removeTemplate(String id) async {
    customTemplates.removeWhere((x) => x.id == id);
    await _saveTemplates();
  }

  Future<void> _saveTemplates() async {
    await _prefs.setString(
        _kCustomTemplates, jsonEncode(customTemplates.map((t) => t.toJson()).toList()));
  }

  // ---------- 对话 ----------
  Future<void> saveConversation(Conversation c) async {
    final idx = conversations.indexWhere((x) => x.id == c.id);
    if (idx >= 0) {
      conversations[idx] = c;
    } else {
      conversations.insert(0, c);
    }
    currentConversationId = c.id;
    await _saveConversations();
    await _prefs.setString(_kCurrentConversation, c.id);
  }

  Future<void> deleteConversation(String id) async {
    conversations.removeWhere((x) => x.id == id);
    if (currentConversationId == id) {
      currentConversationId = conversations.isEmpty ? null : conversations.first.id;
    }
    await _saveConversations();
    if (currentConversationId == null) {
      await _prefs.remove(_kCurrentConversation);
    } else {
      await _prefs.setString(_kCurrentConversation, currentConversationId!);
    }
  }

  Conversation? get currentConversation {
    for (final c in conversations) {
      if (c.id == currentConversationId) return c;
    }
    return conversations.isEmpty ? null : conversations.first;
  }

  Future<void> _saveConversations() async {
    await _prefs.setString(
        _kConversations, jsonEncode(conversations.map((c) => c.toJson()).toList()));
  }

  /// 全量持久化（账户导入后调用）
  Future<void> persistAll() async {
    await _saveApiConfigs();
    await _saveSelected();
    await _saveTemplates();
    await _saveConversations();
  }

  // ---------- 全局统计 ----------
  Future<void> addGlobalUsage(UsageRecord r) async {
    globalPromptTokens += r.promptTokens;
    globalCompletionTokens += r.completionTokens;
    globalCost += r.cost;
    await _prefs.setInt(_kGlobalPromptTokens, globalPromptTokens);
    await _prefs.setInt(_kGlobalCompletionTokens, globalCompletionTokens);
    await _prefs.setDouble(_kGlobalCost, globalCost);
  }
}
