import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:end_forge_app/models/api_config.dart';
import 'package:end_forge_app/models/conversation.dart';
import 'package:end_forge_app/pages/desktop_page.dart';
import 'package:end_forge_app/services/storage_service.dart';
import 'package:end_forge_app/theme/end_theme.dart';
import 'package:end_forge_app/theme/theme_controller.dart';

import 'tolerant_golden.dart';

/// Windows 桌面端（DesktopPage）布局 / 交互 / 快捷键检查
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useTolerantGoldenComparator(tolerance: 0.05);

  setUpAll(() async {
    final fontBytes = File('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc').readAsBytesSync();
    final loader = FontLoader('SourceHanSans')..addFont(Future.value(fontBytes.buffer.asByteData()));
    await loader.load();
    final iconPath = File('/home/user/flutter47/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (iconPath.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(iconPath.readAsBytesSync().buffer.asByteData()));
      await icons.load();
    }
  });

  final winVariant = TargetPlatformVariant.only(TargetPlatform.windows);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await EndTheme.instance.setAnimations(false);
    await EndTheme.instance.setTheme(EndThemeId.purple);
  });

  Future<void> seed() async {
    await StorageService.instance.init();
    final normal = Conversation(
      id: 'c0',
      title: 'Python 作业答疑',
      language: 'Python',
      workMode: 'normal',
      systemPrompt: '',
      createdAt: DateTime.now(),
    );
    normal.messages.add(ChatMessage(role: 'user', content: '循环里怎么提前结束？'));
    normal.messages.add(ChatMessage(role: 'assistant', content: '可以用 break 语句提前结束循环。'));
    await StorageService.instance.saveConversation(normal);

    final code = Conversation(
      id: 'c1',
      title: '猜数字游戏',
      language: 'Python',
      workMode: 'code',
      systemPrompt: promptTemplates.first.content,
      createdAt: DateTime.now(),
    );
    code.messages.add(ChatMessage(role: 'system', content: promptTemplates.first.content));
    code.messages.add(ChatMessage(role: 'user', content: '用 Python 写一个猜数字游戏'));
    code.messages.add(ChatMessage(
        role: 'assistant',
        content: '好的，代码如下：\n```python\nimport random\nsecret = random.randint(1, 100)\nprint("猜数字")\n```\n运行后输入 1~100 的整数即可。'));
    code.addUsage(UsageRecord(promptTokens: 320, completionTokens: 180, cost: 0.002));
    await StorageService.instance.saveConversation(code);
  }

  Future<void> pumpDesktop(WidgetTester t, Size logical, {double textScale = 1.0}) async {
    t.view.physicalSize = Size(logical.width * 2, logical.height * 2);
    t.view.devicePixelRatio = 2.0;
    final base = buildEndTheme(EndTheme.instance.spec);
    await t.pumpWidget(MaterialApp(
      theme: base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'SourceHanSans')),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const DesktopPage(),
    ));
    await t.pump(const Duration(milliseconds: 600));
  }

  testWidgets('桌面端 1440x900：三栏完整渲染、无溢出、无遮挡异常', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    expect(find.text('末影box'), findsOneWidget);
    expect(find.text('新建对话'), findsWidgets);
    expect(find.text('猜数字游戏'), findsWidgets);
    expect(find.text('代码成果'), findsOneWidget);
    expect(find.text('用 Python 写一个猜数字游戏'), findsOneWidget);
    expect(find.text('Enter 发送 · Shift+Enter 换行'), findsOneWidget);
    expect(t.takeException(), isNull);
    t.view.reset();
  }, variant: winVariant);

  testWidgets('桌面端最小窗口 1024x680：无溢出（含 1.2 倍字体）', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1024, 680), textScale: 1.2);
    expect(find.text('末影box'), findsOneWidget);
    expect(t.takeException(), isNull);
    t.view.reset();
  }, variant: winVariant);

  testWidgets('快捷键 Ctrl+B 收起/展开侧栏，Ctrl+Shift+P 收起右栏', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    expect(find.text('对话记录 · 2'), findsOneWidget);

    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyB);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('对话记录 · 2'), findsNothing);
    expect(find.byTooltip('展开侧栏 (Ctrl+B)'), findsWidgets);

    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyB);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('对话记录 · 2'), findsOneWidget);

    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyP);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('代码成果'), findsNothing);
    expect(t.takeException(), isNull);
    t.view.reset();
  }, variant: winVariant);

  testWidgets('搜索框过滤对话列表', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    final search = find.byType(TextField).first;
    await t.enterText(search, '猜数字');
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('匹配 1 / 2'), findsOneWidget);
    await t.enterText(search, '');
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('对话记录 · 2'), findsOneWidget);
    t.view.reset();
  }, variant: winVariant);

  testWidgets('侧栏对话右键弹出上下文菜单', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    // 侧栏中的第二个对话标题
    await t.tap(find.text('Python 作业答疑'), buttons: kSecondaryButton);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    t.view.reset();
  }, variant: winVariant);

  testWidgets('点击侧栏对话可切换当前会话', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    expect(find.text('用 Python 写一个猜数字游戏'), findsOneWidget);
    await t.tap(find.text('Python 作业答疑'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('循环里怎么提前结束？'), findsOneWidget);
    expect(t.takeException(), isNull);
    t.view.reset();
  }, variant: winVariant);

  testWidgets('golden: 桌面端三栏界面（1440x900）', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/desktop_1440x900.png'));
    t.view.reset();
  }, variant: winVariant);

  testWidgets('golden: 桌面端侧栏收起后的对话界面（1440x900）', (t) async {
    await seed();
    await pumpDesktop(t, const Size(1440, 900));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyB);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/desktop_1440x900_rail.png'));
    t.view.reset();
  }, variant: winVariant);
}