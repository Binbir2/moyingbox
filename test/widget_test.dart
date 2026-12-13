import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:end_forge_app/models/ai_template.dart';
import 'package:end_forge_app/models/api_config.dart';
import 'package:end_forge_app/models/conversation.dart';
import 'package:end_forge_app/pages/chat_page.dart';
import 'package:end_forge_app/pages/conversation_list_page.dart';
import 'package:end_forge_app/pages/settings_page.dart';
import 'package:end_forge_app/pages/workspace_page.dart';
import 'package:end_forge_app/services/local_model_service.dart';
import 'package:end_forge_app/services/storage_service.dart';
import 'package:end_forge_app/theme/end_theme.dart';
import 'package:end_forge_app/theme/theme_controller.dart';
import 'package:end_forge_app/widgets/code_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('模型与工具函数', () {
    test('ApiConfig 序列化往返一致', () {
      final c = ApiConfig(
        id: '1',
        name: '测试',
        apiKey: 'sk-abc',
        baseUrl: 'https://api.deepseek.com/',
        model: 'deepseek-chat',
        inPrice: 2.0,
        outPrice: 8.0,
      );
      final restored = ApiConfig.fromJson(c.toJson());
      expect(restored.id, '1');
      expect(restored.name, '测试');
      expect(restored.apiKey, 'sk-abc');
      expect(restored.chatUrl, 'https://api.deepseek.com/chat/completions');
      expect(restored.provider, 'deepseek');
    });

    test('ApiConfig provider 序列化（千问）', () {
      final c = ApiConfig(
        id: '2',
        name: '千问 Coder',
        apiKey: 'sk-qwen',
        baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
        model: 'qwen-coder-turbo',
        inPrice: 2.0,
        outPrice: 6.0,
        provider: 'qwen',
      );
      final restored = ApiConfig.fromJson(c.toJson());
      expect(restored.provider, 'qwen');
      expect(restored.chatUrl, 'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions');
    });

    test('模型预设：DeepSeek、千问、智谱均可用', () {
      expect(modelPresets.length, 8);
      final deepseek = presetsOf('deepseek');
      expect(deepseek, isNotEmpty);
      expect(deepseek.map((p) => p.model), containsAll(['deepseek-chat', 'deepseek-r1', 'deepseek-v4.1fresh']));
      final qwen = presetsOf('qwen');
      expect(qwen.map((p) => p.model), containsAll(['qwen-turbo', 'qwen-coder-turbo']));
      for (final p in qwen) {
        expect(p.baseUrl, contains('dashscope.aliyuncs.com'));
        expect(p.platformUrl, isNotNull);
      }
      final zhipu = presetsOf('zhipu');
      expect(zhipu, isNotEmpty);
      expect(zhipu.map((p) => p.model), containsAll(['glm-4.7-flash']));
      expect(zhipu.first.inPrice, 0.0);
      expect(zhipu.first.outPrice, 0.0);
    });

    test('本地模型目录：Qwen2.5-Coder-3B 预置可用', () {
      expect(localModels, isNotEmpty);
      final m = localModels.first;
      expect(m.name, contains('Qwen2.5-Coder-3B'));
      expect(m.quant, 'Q4_K_M');
      expect(m.sizeMB, greaterThan(1800));
      expect(m.url, contains('modelscope.cn'));
      expect(m.minRamGB, lessThanOrEqualTo(8));
    });

    test('Conversation 序列化往返一致', () {
      final c = Conversation(
        id: 'c1',
        title: '猜数字',
        language: 'Python',
        systemPrompt: '你是老师',
        createdAt: DateTime(2026, 10, 12),
      );
      c.messages.add(ChatMessage(role: 'user', content: '写个猜数字', time: DateTime(2026, 10, 12)));
      c.addUsage(UsageRecord(promptTokens: 100, completionTokens: 50, cost: 0.0006));
      final restored = Conversation.fromJson(c.toJson());
      expect(restored.id, 'c1');
      expect(restored.messages.length, 1);
      expect(restored.totalTokens, 150);
      expect(restored.totalCost, closeTo(0.0006, 1e-9));
    });

    test('Conversation 会话级模型/模式字段兼容', () {
      final c = Conversation(
        id: 'c2',
        title: '千问编程',
        language: 'C++',
        systemPrompt: '生成模板提示词',
        createdAt: DateTime(2026, 10, 13),
        provider: 'qwen',
        modelName: 'qwen-coder-turbo',
        workMode: WorkMode.code.id,
        templateId: 'code-generate',
      );
      final restored = Conversation.fromJson(c.toJson());
      expect(restored.provider, 'qwen');
      expect(restored.modelName, 'qwen-coder-turbo');
      expect(restored.workMode, 'code');
      expect(restored.templateId, 'code-generate');
      // 旧数据缺省字段应回退默认
      final legacy = Conversation.fromJson({
        'id': 'old',
        'title': '旧对话',
        'language': 'Python',
        'systemPrompt': '',
        'createdAt': DateTime(2026, 1, 1).toIso8601String(),
        'messages': <dynamic>[],
      });
      expect(legacy.provider, '');
      expect(legacy.workMode, 'normal');
      expect(legacy.templateId, kNoTemplate);
      expect(legacy.temperature, 0.7);
    });

    test('模板系统：内置精简 + 无模板选项 + 模式过滤', () {
      expect(builtinTemplates.length, 3);
      // 普通对话模式无内置模板
      expect(templatesOf(WorkMode.normal, []), isEmpty);
      expect(templatesOf(WorkMode.code, []).map((t) => t.id), containsAll(['code-generate', 'code-improve']));
      expect(templatesOf(WorkMode.guide, []).map((t) => t.id), contains('guide-step'));
      expect(kNoTemplate, 'none');
      expect(kNoTemplateObj.id, 'none');
      expect(kNoTemplateObj.isCustom, false);
      final custom = AiTemplate(
        id: 'my1',
        name: '我的模板',
        mode: WorkMode.guide,
        prompt: '自定义引导内容',
        isCustom: true,
      );
      final restored = AiTemplate.fromJson(custom.toJson());
      expect(restored.id, 'my1');
      expect(restored.isCustom, true);
      expect(templatesOf(WorkMode.guide, [restored]).length, greaterThan(1));
      // 找不到时回退模式默认模板
      final fallback = templateById('not-exist', [], fallbackMode: WorkMode.guide);
      expect(fallback.id, 'guide-step');
    });

    test('主题规格：炫彩白深色文字 + 初音绿三色渐变', () {
      final prism = EndTheme.specs.firstWhere((x) => x.id == EndThemeId.prism);
      expect(prism.brightness, Brightness.light);
      expect(prism.textPrimary, const Color(0xFF1B1724));
      expect(prism.textSecondary, const Color(0xFF4A4560));
      final green = EndTheme.specs.firstWhere((x) => x.id == EndThemeId.green);
      expect(green.gradientColors.length, 3);
      expect(green.gradientColors.first, const Color(0xFF2FB8AF));
      expect(green.gradientColors.last, const Color(0xFF47D6CC));
    });

    test('extractCodeBlocks 解析多种代码块', () {
      const text = '思路如下：\n```python\nprint("hi")\n```\n然后另一个：\n```c\nint main(){return 0;}\n```';
      final blocks = extractCodeBlocks(text);
      expect(blocks.length, 2);
      expect(blocks[0].lang, 'python');
      expect(blocks[0].code, 'print("hi")');
      expect(blocks[1].lang, 'c');
    });

    test('无代码块返回空', () {
      expect(extractCodeBlocks('普通文本回答'), isEmpty);
    });

    test('语言映射包含教学常用语言', () {
      expect(languages.map((l) => l.name), containsAll(['Python', 'C', 'C++', 'Java', 'JavaScript']));
    });
  });

  group('StorageService 持久化', () {
    test('init 后默认有一个 API 配置', () async {
      await StorageService.instance.init();
      expect(StorageService.instance.apiConfigs.length, 1);
      expect(StorageService.instance.selectedApi, isNotNull);
    });

    test('增删 API 与切换', () async {
      await StorageService.instance.init();
      final api = ApiConfig.defaults()..name = '二号';
      await StorageService.instance.addApi(api);
      expect(StorageService.instance.apiConfigs.length, 2);
      await StorageService.instance.selectApi(api.id);
      expect(StorageService.instance.selectedApiId, api.id);
      await StorageService.instance.removeApi(api.id);
      expect(StorageService.instance.apiConfigs.length, 1);
    });

    test('会话保存与删除', () async {
      await StorageService.instance.init();
      final c = Conversation(
        id: 'c1',
        title: '测试对话',
        language: 'Python',
        systemPrompt: '',
        createdAt: DateTime.now(),
      );
      await StorageService.instance.saveConversation(c);
      expect(StorageService.instance.currentConversationId, 'c1');
      await StorageService.instance.deleteConversation('c1');
      expect(StorageService.instance.conversations, isEmpty);
    });
  });

  group('页面构建（界面无冲突验证）', () {
    Future<void> pumpApp(WidgetTester tester, Widget app) async {
      await tester.pumpWidget(MaterialApp(theme: buildEndTheme(EndTheme.instance.spec), home: app));
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('主页面构建正常', (tester) async {
      await StorageService.instance.init();
      await pumpApp(tester, const ConversationListPage());
      expect(find.text('末影box'), findsOneWidget);
      expect(find.text('新建对话'), findsOneWidget);
      expect(find.text('设置'), findsOneWidget);
    });

    testWidgets('新建对话流程：选择语言与模板后创建', (tester) async {
      await StorageService.instance.init();
      await pumpApp(tester, const ConversationListPage());

      await tester.tap(find.text('新建对话'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('工作模式'), findsOneWidget);
      // 普通对话默认不显示编程语言；新弹窗不再有模板选择区块
      expect(find.text('编程语言'), findsNothing);
      expect(find.textContaining('模板（'), findsNothing);
      // 切换到编程模式后语言区淡入显示
      await tester.tap(find.text('编程模式'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('编程语言'), findsOneWidget);

      await tester.tap(find.text('创建'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // 创建后进入对话页
      expect(find.byType(ChatPage), findsOneWidget);
      expect(find.textContaining('新对话 · Python'), findsOneWidget);
    });

    testWidgets('设置页构建正常，可打开编辑对话框', (tester) async {
      await StorageService.instance.init();
      await pumpApp(tester, const SettingsPage());
      expect(find.text('API 管理'), findsOneWidget);
      expect(find.text('添加 API'), findsOneWidget);
      expect(find.text('界面主题'), findsOneWidget);
      expect(find.text('用量与费用'), findsOneWidget);
      expect(find.text('本地模型（离线）'), findsOneWidget);
      expect(find.text('末影box v1.7.5'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('添加 API'), 150,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('添加 API'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('保存'), findsOneWidget);
      expect(find.text('测试连接'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
    });

    testWidgets('对话页构建正常，消息与代码块渲染', (tester) async {
      await StorageService.instance.init();
      final c = Conversation(
        id: 'c1',
        title: '猜数字',
        language: 'Python',
        systemPrompt: '你是老师',
        createdAt: DateTime.now(),
        workMode: WorkMode.code.id,
        templateId: 'code-generate',
      );
      c.messages.add(ChatMessage(role: 'system', content: '你是老师', time: DateTime.now()));
      c.messages.add(ChatMessage(
        role: 'user',
        content: '写一个猜数字游戏',
        time: DateTime.now(),
      ));
      c.messages.add(ChatMessage(
        role: 'assistant',
        content: '好的，代码如下：\n```python\nprint("hi")\n```',
        time: DateTime.now(),
      ));
      await StorageService.instance.saveConversation(c);

      await pumpApp(tester, ChatPage(conversationId: 'c1'));
      expect(find.textContaining('猜数字 · Python'), findsOneWidget);
      expect(find.text('写一个猜数字游戏'), findsOneWidget);
      expect(find.textContaining('代码如下'), findsOneWidget);
      // 代码块渲染出"复制/在IDE中编辑/导出"操作（手机端无运行）
      expect(find.text('复制'), findsOneWidget);
      expect(find.text('在IDE中编辑'), findsOneWidget);
      expect(find.text('导出代码文件'), findsOneWidget);
      expect(find.textContaining('print("hi")'), findsOneWidget);
    });

    testWidgets('末地主题关键配色生效', (tester) async {
      final theme = buildEndTheme(EndTheme.specs.first);
      expect(theme.scaffoldBackgroundColor, EndColors.bgDeep);
      expect(theme.colorScheme.primary, EndTheme.specs.first.accentA);
      expect(theme.brightness, EndTheme.specs.first.brightness);
    });

    testWidgets('五套主题可切换且 spec 完整', (tester) async {
      expect(EndTheme.specs.length, 5);
      for (final s in EndTheme.specs) {
        expect(s.label.isNotEmpty, isTrue);
        expect(s.gradientColors.length >= 2, isTrue);
      }
      expect(EndTheme.specs.map((s) => s.id).toSet().length, 5);
      // 炫酷黑仅保留定义（白昼单模式下设置页不可见）
      expect(EndTheme.specs.any((s) => s.id == EndThemeId.black), isTrue);
    });

    testWidgets('普通版：设置页不含 IP 主题入口', (tester) async {
      await StorageService.instance.init();
      await EndTheme.instance.setUiStyle(UiStyle.glass);
      await tester.pumpWidget(MaterialApp(home: const SettingsPage()));
      await tester.pump(const Duration(milliseconds: 200));
      // 普通版：三个 IP 主题选项不可见（Pro 专属）
      expect(find.text('洛天依 · 歌行四方'), findsNothing);
      expect(find.text('洛克王国 · 王国城堡'), findsNothing);
      expect(find.text('终末地 · 废墟终端'), findsNothing);
      expect(find.text('界面主题'), findsOneWidget);
      expect(find.text('本地模型（离线）'), findsOneWidget);
    });

    testWidgets('横屏普通对话模式发送框常驻', (tester) async {
      await StorageService.instance.init();
      // 创建一个普通对话模式的会话并设为当前会话
      final c = Conversation(
        id: 'c2',
        title: '普通闲聊',
        language: '',
        systemPrompt: '',
        createdAt: DateTime.now(),
        workMode: WorkMode.normal.id,
        templateId: kNoTemplateObj.id,
      );
      c.messages.add(ChatMessage(role: 'system', content: '', time: DateTime.now()));
      // saveConversation 会将其设为当前会话
      await StorageService.instance.saveConversation(c);

      // 横屏视口
      tester.view.physicalSize = const Size(2400, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        theme: buildEndTheme(EndTheme.instance.spec),
        home: const WorkspacePage(),
      ));
      await tester.pump(const Duration(milliseconds: 200));
      // 普通模式下右侧输入发送区仍存在（发送框不再丢失）
      expect(find.byType(TextField), findsWidgets);
      expect(find.textContaining('普通对话'), findsWidgets);
    });
  });
}
