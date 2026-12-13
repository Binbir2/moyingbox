# 借物表 / Credits

本项目在实现过程中使用了以下第三方软件、素材与工具。按「运行时依赖 → 开发依赖 → 原生组件 → 美术素材 → 图标与字体 → 工具链」分类列出，版本号取自 `pubspec.lock`。

## 一、运行时依赖（随 APK 一起分发）

| 组件 | 版本 | 许可证 | 作者 / 维护方 | 在本项目中的用途 |
| --- | --- | --- | --- | --- |
| Flutter SDK | 3.47.x | BSD-3-Clause | Google / Flutter Team | 跨平台 UI 框架与渲染引擎 |
| `shared_preferences` | 2.5.6 | BSD-3-Clause | flutter.dev | 会话、API 配置、主题与设置的本地持久化 |
| `http` | 1.6.0 | BSD-3-Clause | Dart Team | DeepSeek / 千问等云端模型的 HTTP 调用 |
| `file_picker` | 8.3.7 | MIT | Miguel Ruivo | 导入 `.gguf` 模型、附加代码文件 |
| `path_provider` | 2.1.6 | BSD-3-Clause | flutter.dev | 模型与导出文件的沙盒目录 |
| `share_plus` | 10.1.4 | BSD-3-Clause | Flutter Community | 分享 / 导出代码与备份文件 |
| `url_launcher` | 6.3.3 | BSD-3-Clause | flutter.dev | 打开平台充值页、外链文档 |
| `cupertino_icons` | 1.0.9 | MIT | Vladimir Kharlampidi | 少量 iOS 风格图标字形 |
| `llamadart` | 0.11.1 | MIT | Jhin Lee | 本地 GGUF 模型的 Dart 侧推理封装 |
| llama.cpp（由 `llamadart` 以原生运行时形式引入） | 随包 | MIT | Georgi Gerganov 及贡献者 | 端侧推理内核（CPU / NEON 加速） |

> 说明：`glassmorphism`（MIT）曾在 v1.7.2 阶段用于玻璃质感实验，v1.7.5 已改为自绘静态磨砂面板并从依赖中移除，不再随包分发。

## 二、开发依赖（不进入安装包）

| 组件 | 版本 | 许可证 | 用途 |
| --- | --- | --- | --- |
| `flutter_test` | SDK | BSD-3-Clause | 组件测试、golden 截图回归 |
| `flutter_lints` | 5.0.0 | BSD-3-Clause | 静态检查规则集 |

## 三、美术与音频素材

| 素材 | 位置 | 来源说明 | 版权归属 |
| --- | --- | --- | --- |
| 洛天依 主题背景 / 立绘 | `assets/themes/luotianyi/{bg.jpg, char.png}` | 项目内自备的同人插画，用于「舞台光束」风格界面 | 角色形象版权归 **上海禾念信息科技有限公司 / VOCALOID** 权利人所有 |
| 终末地 主题背景 / 立绘 | `assets/themes/end_field/{bg.jpg, char.png}` | 项目内自备的同人插画，用于「废墟终端」风格界面 | 角色与世界观版权归 **鹰角网络（Hypergryph）** 所有 |
| 洛克王国 主题背景 / 立绘 | `assets/themes/roco_kingdom/{bg.jpg, char.png}` | 项目内自备的同人插画，用于「王国城堡」风格界面 | 角色形象版权归 **腾讯（Tencent）** 所有 |
| 星点、流星、水纹、扫描线、噪点 | 代码绘制 | 由本项目用 `CustomPainter` 程序化生成，无外部素材 | 本项目（MIT） |

**版权与使用限制（重要）**

1. 上述三套 IP 素材**仅用于个人学习与非商业演示**，不构成任何授权；角色、名称、世界观归原权利人所有。
2. 若要公开发布或商用，请**替换或移除** `assets/themes/` 下的图片（删除后主题会自动回落到纯色渐变背景，功能不受影响），或自行取得授权。
3. 本仓库的 MIT 许可证**只覆盖源代码**，不覆盖 `assets/themes/` 目录中的第三方 IP 素材。

## 四、图标、字体与着色器

| 项目 | 来源 | 许可证 |
| --- | --- | --- |
| Material Icons | Flutter SDK 内置图标字体 | Apache-2.0 |
| 界面字体 | 系统字体（Android 默认 Roboto / 思源黑体回退），未内嵌字体文件 | 随系统授权 |
| 渐变、模糊、发光 | Flutter `dart:ui`（`ImageFilter.blur`、`LinearGradient`、`BoxShadow`） | BSD-3-Clause |

## 五、开发与构建工具链

| 工具 | 用途 |
| --- | --- |
| Flutter 3.47.x / Dart 3.x | 编译、测试、打包 |
| Android SDK（compileSdk 35 级别） + Gradle | APK 构建 |
| JDK 17 | Gradle 运行时 |
| `dart analyze` + `flutter test` + golden 截图 | 交付前的静态检查与视觉回归 |

## 六、设计与灵感

- 液态玻璃（Liquid Glass）视觉语言参考 Apple iOS 26 设计语言与社区公开讨论，本项目以自绘「静态磨砂 + 内高光 + 外发光」实现，未复用任何闭源资源。
- 终端 / 战术界面信息层级参考常见科幻游戏 HUD 排版，属通用设计手法。
