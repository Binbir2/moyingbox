import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:end_forge_app/models/api_config.dart';
import 'package:end_forge_app/models/conversation.dart';
import 'package:end_forge_app/pages/chat_page.dart';
import 'package:end_forge_app/pages/conversation_list_page.dart';
import 'package:end_forge_app/pages/settings_page.dart';
import 'package:end_forge_app/pages/workspace_page.dart';
import 'package:end_forge_app/services/storage_service.dart';
import 'package:end_forge_app/theme/end_theme.dart';
import 'package:end_forge_app/theme/theme_controller.dart';

import 'tolerant_golden.dart';

/// 界面渲染 golden 截图验证（--update-goldens 生成 PNG 供人工检查）
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useTolerantGoldenComparator(tolerance: 0.05);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    // 加载真实中文字体，避免 golden 里中文渲染为方块占位符
    final fontBytes = File('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc').readAsBytesSync();
    final loader = FontLoader('SourceHanSans')..addFont(Future.value(fontBytes.buffer.asByteData()));
    await loader.load();
    // 加载 Material 图标字体，避免截图里图标显示成方块
    final iconPath = File('/home/user/flutter47/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (iconPath.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(iconPath.readAsBytesSync().buffer.asByteData()));
      await icons.load();
    }
  });

  Future<void> pumpPage(WidgetTester tester, Widget home, {Size size = const Size(1080, 2340)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.0;
    // 截图稳定：关闭星空动画 + 固定主题（避免上一个用例切主题后串味）
    await EndTheme.instance.setAnimations(false);
    await EndTheme.instance.setTheme(EndTheme.specs[1].id);
    final base = buildEndTheme(EndTheme.instance.spec);
    final themed = base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'SourceHanSans'));
    await tester.pumpWidget(MaterialApp(theme: themed, home: home));
    // 背景 AnimatedContainer 600ms、抽屉 280ms：等待过渡结束再截图，避免半途色偏
    await tester.pump(const Duration(milliseconds: 900));
  }

  /// 造一个带消息与代码的会话
  Future<void> seedConversation({String workMode = 'normal'}) async {
    final c = Conversation(
      id: 'c1',
      title: '猜数字游戏',
      language: 'Python',
      workMode: workMode,
      systemPrompt: promptTemplates.first.content,
      createdAt: DateTime.now(),
    );
    c.messages.add(ChatMessage(role: 'system', content: promptTemplates.first.content));
    c.messages.add(ChatMessage(role: 'user', content: '用 Python 写一个猜数字游戏'));
    c.messages.add(ChatMessage(
        role: 'assistant', content: '好的，代码如下：\n```python\nimport random\nprint("hi")\n```'));
    c.addUsage(UsageRecord(promptTokens: 320, completionTokens: 180, cost: 0.002));
    await StorageService.instance.saveConversation(c);
  }

  testWidgets('golden: 会话列表页（竖屏）', (tester) async {
    await StorageService.instance.init();
    await seedConversation();
    await pumpPage(tester, const ConversationListPage());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/1_conversation_list.png'));
    tester.view.reset();
  });

  testWidgets('golden: 设置页（竖屏）', (tester) async {
    await StorageService.instance.init();
    await pumpPage(tester, const SettingsPage());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/2_settings.png'));
    tester.view.reset();
  });

  testWidgets('golden: 对话页（竖屏）', (tester) async {
    await StorageService.instance.init();
    await seedConversation();
    await pumpPage(tester, ChatPage(conversationId: 'c1'));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/3_chat.png'));
    tester.view.reset();
  });

  testWidgets('golden: 横屏工作台四主题', (tester) async {
    await StorageService.instance.init();
    await seedConversation();
    const size = Size(2400, 1080); // 逻辑 1200x540 → 走工作台
    for (final s in EndTheme.specs) {
      await EndTheme.instance.setTheme(s.id);
      await pumpPage(tester, const WorkspacePage(), size: size);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/workspace_${s.id.name}.png'),
      );
    }
    tester.view.reset();
  });
}
