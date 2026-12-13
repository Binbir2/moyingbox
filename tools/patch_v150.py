# -*- coding: utf-8 -*-
"""v1.5.0 第一批：智谱 GLM-4.7-Flash 全量适配 + 版本号 + 测试断言"""
import io, re, os

ROOT = "/home/user/Desktop/end_forge_app"
ENV = os.environ

def patch(rel, pairs, must_all=True):
    path = os.path.join(ROOT, rel)
    with io.open(path, "r", encoding="utf-8") as f:
        s = f.read()
    for old, new in pairs:
        if old not in s:
            print(f"[MISS] {rel}: {old[:70]!r}")
            if must_all:
                raise SystemExit(1)
        s = s.replace(old, new)
    with io.open(path, "w", encoding="utf-8", newline="") as f:
        f.write(s)
    print(f"[OK] {rel}")

# ---------- 1. api_config.dart：新增智谱预设 ----------
patch("lib/models/api_config.dart", [
    ("""  ModelPreset(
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
];""",
     """  ModelPreset(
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
];"""),
    ("  String provider; // 'deepseek' / 'qwen'",
     "  String provider; // 'deepseek' / 'qwen' / 'zhipu'"),
])

# ---------- 2. pubspec 版本 ----------
patch("pubspec.yaml", [
    ("version: 1.40.0+5", "version: 1.5.0+5"),
])

# ---------- 3. deepseek_service.dart ----------
patch("lib/services/deepseek_service.dart", [
    ("        final providerName = api.provider == 'qwen' ? '通义千问' : 'DeepSeek';",
     """        final providerName = switch (api.provider) {
          'qwen' => '通义千问',
          'zhipu' => '智谱 GLM',
          _ => 'DeepSeek',
        };"""),
])

# ---------- 4. settings_page.dart ----------
patch("lib/pages/settings_page.dart", [
    ("const String appVersion = '1.40-B-Flash';", "const String appVersion = '1.5.0';"),
    ("""                      color: p.provider == 'qwen' ? const Color(0xFF47D6CC) : const Color(0xFF9D8FFF),""",
     """                      color: p.provider == 'qwen'
                          ? const Color(0xFF47D6CC)
                          : (p.provider == 'zhipu' ? const Color(0xFF4B8BFF) : const Color(0xFF9D8FFF)),"""),
    ("""                  '${c.provider == 'qwen' ? '千问' : 'DeepSeek'} · ${c.model} · ${c.apiKey.isEmpty ? '未填 Key' : '已填 Key'}',""",
     """                  '${switch (c.provider) { 'qwen' => '千问', 'zhipu' => '智谱', _ => 'DeepSeek' }} · ${c.model} · ${c.apiKey.isEmpty ? '未填 Key' : '已填 Key'}',"""),
    ("""    final url = api == null || api.provider == 'deepseek'
        ? 'https://platform.deepseek.com/api_keys'
        : 'https://bailian.console.aliyun.com/';
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _addApi() async {""",
     """    final url = switch (api?.provider) {
      'qwen' => 'https://bailian.console.aliyun.com/',
      'zhipu' => 'https://open.bigmodel.cn/',
      _ => 'https://platform.deepseek.com/api_keys',
    };
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _addApi() async {"""),
    ("""    final url = _preset?.platformUrl ??
        (_provider == 'qwen' ? 'https://bailian.console.aliyun.com/' : 'https://platform.deepseek.com/api_keys');""",
     """    final url = _preset?.platformUrl ??
        switch (_provider) {
          'qwen' => 'https://bailian.console.aliyun.com/',
          'zhipu' => 'https://open.bigmodel.cn/',
          _ => 'https://platform.deepseek.com/api_keys',
        };"""),
    ("""                DropdownMenuItem(value: 'deepseek', child: Text('DeepSeek')),
                DropdownMenuItem(value: 'qwen', child: Text('通义千问（阿里云百炼）')),""",
     """                DropdownMenuItem(value: 'deepseek', child: Text('DeepSeek')),
                DropdownMenuItem(value: 'qwen', child: Text('通义千问（阿里云百炼）')),
                DropdownMenuItem(value: 'zhipu', child: Text('智谱 GLM')),"""),
    ("""                  '前往 ${_provider == 'qwen' ? '阿里云百炼' : 'DeepSeek 开放平台'} 获取 API Key →',""",
     """                  '前往 ${switch (_provider) { 'qwen' => '阿里云百炼', 'zhipu' => '智谱开放平台', _ => 'DeepSeek 开放平台' }} 获取 API Key →',"""),
])

# ---------- 5. model_mode_panel.dart ----------
patch("lib/widgets/model_mode_panel.dart", [
    ("""                    : '${api?.provider == 'qwen' ? '千问' : 'DeepSeek'} · $modelName',""",
     """                    : '${switch (api?.provider) { 'qwen' => '千问', 'zhipu' => '智谱', _ => 'DeepSeek' }} · $modelName',"""),
    ("""                      DropdownMenuItem(value: 'deepseek', child: Text('DeepSeek')),
                      DropdownMenuItem(value: 'qwen', child: Text('通义千问（阿里云百炼）')),""",
     """                      DropdownMenuItem(value: 'deepseek', child: Text('DeepSeek')),
                      DropdownMenuItem(value: 'qwen', child: Text('通义千问（阿里云百炼）')),
                      DropdownMenuItem(value: 'zhipu', child: Text('智谱 GLM')),"""),
])

# ---------- 6. workspace_page.dart ----------
patch("lib/pages/workspace_page.dart", [
    ("""    final url = api == null || api.provider == 'deepseek'
        ? 'https://platform.deepseek.com/api_keys'
        : 'https://bailian.console.aliyun.com/';
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }""",
     """    final url = switch (api?.provider) {
      'qwen' => 'https://bailian.console.aliyun.com/',
      'zhipu' => 'https://open.bigmodel.cn/',
      _ => 'https://platform.deepseek.com/api_keys',
    };
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }"""),
])

# ---------- 7. 测试断言 ----------
patch("test/widget_test.dart", [
    ("""    test('模型预设：DeepSeek 与千问均可用', () {
      expect(modelPresets.length, 7);""",
     """    test('模型预设：DeepSeek、千问、智谱均可用', () {
      expect(modelPresets.length, 8);"""),
    ("""      for (final p in qwen) {
        expect(p.baseUrl, contains('dashscope.aliyuncs.com'));
        expect(p.platformUrl, isNotNull);
      }
    });""",
     """      for (final p in qwen) {
        expect(p.baseUrl, contains('dashscope.aliyuncs.com'));
        expect(p.platformUrl, isNotNull);
      }
      final zhipu = presetsOf('zhipu');
      expect(zhipu, isNotEmpty);
      expect(zhipu.map((p) => p.model), containsAll(['glm-4.7-flash']));
      expect(zhipu.first.inPrice, 0.0);
      expect(zhipu.first.outPrice, 0.0);
    });"""),
])

print("ALL DONE")
