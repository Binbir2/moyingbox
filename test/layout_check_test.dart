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
import 'package:end_forge_app/widgets/model_mode_panel.dart';

/// 小屏（360×740dp）+ 横屏矮屏（740×360dp）全页面溢出检查：
/// 捕获 RenderFlex overflow / 遮挡类报错
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final fontBytes = File('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc').readAsBytesSync();
    final loader = FontLoader('SourceHanSans')..addFont(Future.value(fontBytes.buffer.asByteData()));
    await loader.load();
  });

  Future<void> pump(WidgetTester t, Widget home, Size logical) async {
    t.view.physicalSize = Size(logical.width * 2, logical.height * 2);
    t.view.devicePixelRatio = 2.0;
    await EndTheme.instance.setAnimations(false);
    final base = buildEndTheme(EndTheme.instance.spec);
    await t.pumpWidget(MaterialApp(
      theme: base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'SourceHanSans')),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.2)),
        child: child!,
      ),
      home: home,
    ));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> seed() async {
    await StorageService.instance.init();
    final c = Conversation(
      id: 'c1',
      title: '一个非常非常长的对话标题用来测试溢出边界情况',
      language: 'Python',
      workMode: 'normal',
      systemPrompt: promptTemplates.first.content,
      createdAt: DateTime.now(),
    );
    c.messages.add(ChatMessage(role: 'user', content: '用 Python 写一个猜数字游戏'));
    c.messages.add(ChatMessage(
        role: 'assistant',
        content: '好的，代码如下：\n```python\nimport random\nprint("hi")\n```\n再补一句很长的解释文字，用来测试自动换行是否正常，不会顶出容器边界造成遮挡。'));
    await StorageService.instance.saveConversation(c);
  }

  testWidgets('360x740 全页面无溢出', (t) async {
    await seed();
    const s = Size(360, 740);
    await pump(t, const ConversationListPage(), s);
    await pump(t, const SettingsPage(), s);
    await pump(t, const ChatPage(conversationId: 'c1'), s);
    t.view.reset();
  });

  testWidgets('740x360 横屏无溢出', (t) async {
    await seed();
    const s = Size(740, 360);
    await pump(t, const ConversationListPage(), s);
    await pump(t, const ChatPage(conversationId: 'c1'), s);
    await pump(t, const SettingsPage(), s);
    t.view.reset();
  });

  testWidgets('780x360 横屏工作台无溢出', (t) async {
    await seed();
    await pump(t, const WorkspacePage(), const Size(780, 360));
    t.view.reset();
  });

  testWidgets('780x360 编程模式工作台无溢出', (t) async {
    await StorageService.instance.init();
    final c = Conversation(
      id: 'c2', title: '代码模式', language: 'Python', workMode: 'code',
      systemPrompt: promptTemplates.first.content, createdAt: DateTime.now(),
    );
    c.messages.add(ChatMessage(role: 'user', content: '写一个贪吃蛇'));
    c.messages.add(ChatMessage(role: 'assistant', content: '如下：\n```python\nprint(1)\n```'));
    await StorageService.instance.saveConversation(c);
    await pump(t, const WorkspacePage(), const Size(780, 360));
    t.view.reset();
  });

  testWidgets('1024x600 平板工作台无溢出', (t) async {
    await seed();
    await pump(t, const WorkspacePage(), const Size(1024, 600));
    t.view.reset();
  });

  testWidgets('模型与模式抽屉无溢出', (t) async {
    await seed();
    final c = StorageService.instance.conversations.first;
    await pump(
      t,
      Scaffold(body: SingleChildScrollView(child: ModelModeSheet(conv: c))),
      const Size(360, 740),
    );
    t.view.reset();
  });
}

