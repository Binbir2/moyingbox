import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/end_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/glow_widgets.dart';
import '../widgets/starfield_background.dart';
import 'conversation_list_page.dart';
import 'workspace_page.dart';

/// 教程指引页（首次启动展示，设置页可重看）
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pageCtrl = PageController();
  int _page = 0;

  static const _pages = <({IconData icon, String title, List<String> lines})>[
    (
      icon: Icons.key_rounded,
      title: '接入 AI 模型',
      lines: [
        '打开「设置」→「添加 API」，选择提供商：DeepSeek 或 通义千问（千问新用户含 100 万 Token 免费额度）。',
        '粘贴你的 API Key，点击「测试连接」可立即验证 Key 是否有效、模型是否可调用。',
        '账户真实余额请在设置页「前往平台查余额」跳转到对应开放平台登录查看。',
        '多个 Key 可同时保存，每条独立测试、独立统计本地用量。',
      ],
    ),
    (
      icon: Icons.tune_rounded,
      title: '对话设置：模型 · 模式 · 模板',
      lines: [
        '新建对话时选择编程语言、工作模式与模板；每个对话独立绑定模型，互不影响。',
        '普通对话：通用问答；编程模式：内置「代码生成」「代码改进」模板；引导模式：AI 逐步提问引导你写代码，不直接给完整答案。',
        '对话中随时点击顶部面板切换模型 / 模式 / 模板，历史消息保留。',
        '模板可自定义：复制内置模板或新建，自由编辑系统提示词。',
      ],
    ),
    (
      icon: Icons.play_circle_outline_rounded,
      title: '运行生成的代码',
      lines: [
        '手机端未内置编译器，为保证稳定已移除在线执行服务：点击「运行」会自动把代码复制到剪贴板。',
        '电脑：粘贴到 Dev-C++ / VS Code + GCC 编译运行；手机：安装 Termux 后用 g++ 编译运行。',
        '后续将推出 Windows 桌面版：内置本地编译器，一键运行，无需在线服务。',
        '横屏或平板会自动进入三栏工作台：左侧对话列表、中间对话、右侧代码成果。',
      ],
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('endforge.onboardingDone', true);
    } catch (_) {}
    if (!mounted) return;
    _goHome();
  }

  Future<void> _skip() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('endforge.onboardingDone', true);
    } catch (_) {}
    if (!mounted) return;
    _goHome();
  }

  void _goHome() {
    // 首次启动：直接替换为根路由，避免 canPop 判断导致 pop 空路由白屏
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LayoutBuilder(
          builder: (context, constraints) {
            return constraints.maxWidth >= 720
                ? WorkspacePage()
                : ConversationListPage();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = EndTheme.of(context);

    return Scaffold(
      body: AnimatedBuilder(
        animation: EndTheme.instance,
        builder: (context, _) {
          return StarfieldBackground(            child: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _pageCtrl,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemCount: _pages.length,
                      itemBuilder: (context, i) {
                        final page = _pages[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 86, height: 86,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  gradient: spec.gradient,
                                  boxShadow: [BoxShadow(color: spec.glowColor, blurRadius: 26)],
                                ),
                                child: Icon(page.icon, size: 40, color: spec.btnText),
                              ),
                              const SizedBox(height: 24),
                              Text(
                                page.title,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: EndColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 16),
                              for (final line in page.lines)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(
                                    '· $line',
                                    textAlign: TextAlign.left,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      height: 1.65,
                                      color: EndColors.textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  // 页码指示
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _pages.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: i == _page ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: i == _page ? spec.accentA : EndColors.textTertiary.withValues(alpha: 0.4),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: _skip,
                          child: Text('跳过', style: TextStyle(color: EndColors.textTertiary)),
                        ),
                        const Spacer(),
                        GlowButton(
                          label: _page == _pages.length - 1 ? '开始使用' : '下一页',
                          icon: _page == _pages.length - 1 ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                          height: 44,
                          width: 128,
                          onPressed: () {
                            if (_page == _pages.length - 1) {
                              _finish();
                            } else {
                              _pageCtrl.nextPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
