# 末影box

面向中学编程课的 AI 代码助教：课堂上可以直接连云端大模型讲解代码，断网时也能用手机本地跑一个 3B 模型。Android 手机 / 平板 / 横屏三栏工作台 / Windows 桌面共用一套 Flutter 代码。

> 非官方项目，与 DeepSeek、阿里通义、智谱、鹰角网络、腾讯、上海禾念均无隶属关系。第三方 IP 素材的使用限制见 [CREDITS.md](CREDITS.md)。

## 下载

**最新版 v1.7.5**

- Android 7.0+ · 145 MB · 含本地推理（arm64-v8a / armeabi-v7a / x86_64）：[moyingbox_v1.7.5.apk](https://github.com/Binbir2/moyingbox/releases/download/v1.7.5/moyingbox_v1.7.5.apk)
- Windows 10 1809+（x64）· 32 MB · 专用三栏桌面端：[moyingbox_v1.7.5_Windows_x64.zip](https://github.com/Binbir2/moyingbox/releases/download/v1.7.5/moyingbox_v1.7.5_Windows_x64.zip)（解压后双击 `末影box.exe`）
- 全部历史版本：[Releases](https://github.com/Binbir2/moyingbox/releases)（v0.1.0 起，含 Pro / 手机版 / 源码归档）

> 安装包不作为仓库文件存放，挂在 Releases 附件里，仓库内只放源码。
> APK SHA-256：`88c792236db157040d7ea369ae7707046b9357a3771d041f3f771b7c370481d1`
> Windows ZIP SHA-256：`6be5734013e114925e64d77c05234a1e824c19f0bb39390bd85469643b630407`

## 功能

| 模块 | 说明 |
| --- | --- |
| 对话 | DeepSeek / 通义千问（免费额度）/ 智谱 GLM 多模型，会话级绑定模型与 API 凭证 |
| 三种模式 | 普通对话、编程模式、引导模式；按模式过滤模板，普通模式无内置模板 |
| 思考强度 | 6 档磁吸（0 / 0.5 / 0.7 / 1.0 / 1.5 / 2.0），松手才提交 |
| 本地离线 | `llamadart` + llama.cpp 端侧推理，支持导入 `.gguf`、卸载、上下文 512–4096 档位 |
| 代码 | 代码块高亮、行号对齐、复制 / 在 IDE 编辑 / 导出文件；手机端不内置编译器 |
| IDE 工作台 | 横屏三栏：会话 / 代码编辑器 / 参数与发送；编辑器带行号与 AI 追问 |
| 主题 | 末地紫、天依蓝、初音绿、炫彩白四套 + 三套 IP 风格（立绘 + 动态背景） |
| 液态玻璃 | 开 / 关两档：磨砂背景 + 触控水纹 + 按钮反馈，关闭后零模糊开销 |
| 数据 | 会话与 API Key 仅存本机；账户备份支持密码保护与全量导出 |

## 截图

| 会话列表 | 设置 | 对话 |
| --- | --- | --- |
| ![](screenshots/01-conversations.png) | ![](screenshots/02-settings.png) | ![](screenshots/03-chat.png) |

## 技术栈

- Flutter 3.47 / Dart 3.x，Material 3
- 状态：`ChangeNotifier` + `ValueListenable`，无重型状态框架
- 存储：`shared_preferences`（JSON 序列化，单机）
- 网络：`http`，SSE 流式解析
- 端侧推理：`llamadart`（内置 llama.cpp 原生运行时）
- 渲染：`CustomPainter` 绘制星野、流星、水纹与 HUD；玻璃面板为静态渐变 + 内高光 + 外发光，不使用 `BackdropFilter`

```
lib/
├── main.dart                  # 启动、路由、错误兜底
├── models/                    # 会话、API 配置、模板
├── pages/                     # 列表 / 对话 / 工作台 / IDE / 设置 / 教程
├── services/                  # 云端请求、上下文压缩、本地引擎、备份、设备监控
├── theme/                     # 主题规格、配色、动效常量、玻璃开关
└── widgets/                   # 玻璃面板、星野、水纹、思考条、代码视图、自定义控件
```

## 构建

```bash
# 环境：Flutter 3.47+，Android SDK，JDK 17
flutter pub get
flutter build apk --release
```

本地模型需要原生运行时，首次构建会编译 llama.cpp（耗时较长，建议 `--split-per-abi` 减小体积）。

Windows 桌面版：`flutter build windows --release`（需 VS 2022 C++ 工具链）。

### Windows 桌面端（v1.7.5 新增）

- 三栏原生桌面布局：可拖拽调宽 / 折叠的侧栏与右侧代码面板，最小窗口 1024×680，启动按屏幕居中，深色标题栏
- 重做输入区：`Enter` 发送、`Shift+Enter` 换行（输入法组词时不会误发），附件 / 快捷补充 / 发送按钮随窗口宽度自适应
- 快捷键：`Ctrl+N` 新建对话、`Ctrl+K` 搜索、`Ctrl+B` 侧栏、`Ctrl+Shift+P` 右侧面板、`Ctrl+1` IDE、`Ctrl+,` 设置、`Esc` 停止生成
- 会话列表支持悬停操作与右键菜单（重命名 / 删除），消息悬停复制，模型选择改为居中弹窗
- Windows 设备监控通过 `kernel32` FFI 采样 CPU / 内存；外链与分享使用系统协议处理器，不依赖 share_plus 原生插件

## 使用说明

1. 首次启动走教程页，填写任意一家平台的 API Key（Key 只写本机 `shared_preferences`，不会上传）。
2. 新建对话时选择模式与语言；编程 / 引导模式会绑定模板与语言，普通模式自由对话。
3. 断网场景：设置 → 本地模型 → 下载或导入 `.gguf` → 加载，对话页把模型来源切到「本地」。
4. 手机端无内置编译器：代码可复制、导出，或用 Termux 自行编译；在线执行服务已移除。

## 版本

当前版本 **1.7.5**。逐版变更见 [CHANGELOG.md](CHANGELOG.md)。

## 借物与许可

- 第三方依赖、素材、工具链清单：[CREDITS.md](CREDITS.md)
- 源代码：MIT，见 [LICENSE](LICENSE)
- `assets/themes/` 内的三套 IP 素材**不在 MIT 授权范围内**，仅限个人学习与非商业演示；公开发布前请替换为自有素材


