# anywhere

[English](README.md) | 简体中文

**面向 `herdr-core` 的跨平台移动端客户端** —— 通过直连 SSH 或单级跳板机（`Jump Host`）统一管理多台 `Machine` 上的持久终端与 AI 编程代理（`Agent`），随时查看阻塞状态、阅读执行结果并即时回复。

`anywhere` 采用 Flutter 移动端界面（适配手机竖屏与折叠屏/平板双栏，已预留 iOS 工程骨架）+ Rust 核心引擎，内置 **`libghostty-vt`** 高保真终端仿真、**OpenSSH CA 短期证书**认证，以及“颜色只表示 Agent 状态”的单色墨设计系统（**Signal**）。

---

## 实机截图

| Welcome | Agent 收件箱（Inbox） | Spaces | Space（分屏总览） |
| :---: | :---: | :---: | :---: |
| ![Welcome](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/welcome.png?raw=true) | ![Inbox](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/inbox.png?raw=true) | ![Spaces](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/spaces.png?raw=true) | ![Space](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/overview.png?raw=true) |

| 作答条（Needs you） | 折叠屏双栏 | 远程 Diff 与提交 | 设置 |
| :---: | :---: | :---: | :---: |
| ![Answer strip](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/terminal.png?raw=true) | ![Foldable](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/foldable.png?raw=true) | ![Unified Diff](https://github.com/the-loki/anywhere/blob/verification/spaces-drilldown-screenshots/screenshots/10b_live_remote_diff_commit.png?raw=true) | ![Settings](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/settings.png?raw=true) |


---

## 核心特性

- **跨机 Agent 优先级收件箱（Inbox）**：聚合所有已连接 `Machine` 上的 `Agent`，按 **Needs you / Done / Working / Idle** 四态分组，每个状态只表达一次，按优先级或按 `Space` 排序、内联 `Sub-agent` 展开徽章、置顶与 `Settled` 静音归档。
- **Spaces 三级导航**：按 `Machine` 分组呈现零树形嵌套的平铺 `Space` 行（Space 色块或表情、Git 分支与改动数），`Spaces` → `Space`（带 Tab 胶囊的实时分屏总览）→ `Terminal`，返回键回到来处；折叠屏侧栏保留 `Spaces` → `Tabs` → `Panes` 栏内下钻，右侧终端常驻。
- **实时多分屏总览（Pane Overview）**：按真实分屏比例展示当前 `Tab` 内所有 `Pane` 的实时终端缩略画面，阻塞 `Pane` 带琥珀高亮框，支持一键新建、分屏、重命名与点入全屏终端。
- **`libghostty-vt` 终端引擎**：完整支持真彩色、中文/宽字符、Kitty 图形协议、内置与自定义 Ghostty 主题导入、Observe / Fit Phone 两种挂载模式、终端内搜索、Copy Mode 选区手柄以及可点击文件路径/URL/终端地址。
- **一键作答**：`Agent` 处于 Needs you 时，Key bar 上方浮出琥珀作答条，一键发送 `1` / `2` / `3` / `esc` 或展开 `Compose`；终端标题直接显示任务名与 `程序 · Space`，不再是裸 Pane 名。
- **移动端专属输入体验**：可横滑双页 `Key bar`（支持粘滞 `Ctrl`/`Alt` 与方向键），搭配悬浮 `Compose` 卡片，支持草稿自动保存、图片附件与文字合并送达，以及系统/离线语音听写。
- **直连 SSH、单级跳板机与 OpenSSH CA 证书**：纯 Rust SSH 传输层，支持 0 跳直连与最多 1 跳 `Jump Host` 转发、硬件级凭据保管库（Android Keystore，可存放密钥与登录密码；密码登录同时支持 password 与 PAM keyboard-interactive，MFA 仍会当场询问）、OpenSSH 用户/主机 CA 证书校验、`~/.ssh/config` 导入以及主机就绪诊断（Linux `loginctl` linger / macOS Full Disk Access）。
- **远程文件、Git Diff 与 Worktree 管理**：直接通过 `Core` 浏览远程代码目录、查看带双行号槽与内联 `+N/-M` 统计的统一 Diff、一键暂存并提交，以及创建/打开/移除 Git Worktree。
- **全局跳转与命令面板（Jump & Command Palette）**：支持对 `Terminal`、树状缩进 `Sub-agent`、`Space` 与 `Machine` 的模糊快搜，输入 `>` 即可切换命令面板执行终端缩放、主题切换与工作区操作。
- **跟随系统 / 深色 / 浅色主题**：暖墨配色，彩色只留给 Agent 状态；全部通过 `>= 4.5:1` 对比度验证，零 `BackdropFilter` 开销，并完整尊重系统减弱动态效果设置。
- **简体中文界面**：全部界面文案支持英文与简体中文，默认跟随系统语言，也可在 设置 → 语言 中手动切换。
- **离线演示模式（Demo mode）**：点击 **Try the demo** 即可零配置离线体验 Inbox、Spaces、多分屏总览、终端、Compose、Sub-agent 与远程 Diff 全流程。

---

## 技术架构

```text
app/（Flutter + Dart 移动端界面，Material 3 / LucideIcons300）
  └── flutter_rust_bridge（v2.13）
        └── rust/crates/
              ├── anywhere-ffi       # FRB 边界层与快照 / 终端帧 / 提醒事件流
              ├── anywhere-core      # 状态引擎、SQLite 持久化、Demo 运行时与远程操作
              ├── anywhere-vt        # 基于 libghostty-vt（v1.0.2）的安全 Rust 封装
              ├── anywhere-ssh       # 直连与单跳 Jump Host SSH 传输及 OpenSSH CA 证书
              └── anywhere-protocol  # Plain -> Framed 协议协商与 OpenRPC 1.3.2 编解码
```

### 目录结构

```text
.
├── app/                     # Flutter 移动端应用（lib/、test/、integration_test/、android/、ios/）
├── rust/                    # Rust 工作区（上述 5 个核心 crate）
├── scripts/
│   ├── build-libghostty-vt.sh  # 基于固定版本 Zig 容器构建 libghostty-vt 静态库
│   └── build-android-rust.sh   # 交叉编译 anywhere-ffi 动态库并安装至 jniLibs/
├── docs/
│   ├── design-system.md     # Signal 设计令牌与屏幕规范
│   ├── testing.md           # 测试分层与隔离目录 herdr-core 集成测试规范
│   ├── conventions.md       # 代码与提交约定
│   └── adr/                 # 架构决策记录（ADR）
├── GLOSSARY.md              # 领域统一术语表
└── flutter_rust_bridge.yaml # FRB 桥接代码生成配置
```

---

## 快速开始

### 环境依赖

- **Flutter**（Dart SDK `^3.14.0`）
- **Rust** 工具链（Edition `2024`），构建 Android 需安装 `aarch64-linux-android` 与 `x86_64-linux-android` target
- **Android SDK & NDK**（需配置 `ANDROID_NDK_HOME`）
- **Docker**（仅在需要从源码重建 `libghostty-vt` 静态库时需要）
- 可选：本机安装 **`herdr-core`**（`hc`），用于运行隔离目录集成测试（详见 [docs/testing.md](docs/testing.md)）

### 1. 构建 `libghostty-vt` 与 Android Rust 原生库

```bash
# 构建并缓存 libghostty-vt 静态库（Android arm64-v8a & x86_64）
scripts/build-libghostty-vt.sh

# 交叉编译 anywhere-ffi .so 至 app/android/app/src/main/jniLibs/
scripts/build-android-rust.sh
```

### 2. 运行与打包 Android 应用

```bash
cd app
flutter pub get
flutter run
```

或构建 Debug APK：

```bash
cd app
flutter build apk --debug
```

---

## 运行测试

### Rust 核心测试

```bash
cd rust
cargo test
```

### Flutter 静态检查与单元测试

```bash
(cd app && flutter analyze)
scripts/flutter-test.sh   # flutter test, temp files kept off /tmp
```

### Release APK

Release 构建使用 `app/android/key.properties`（已被 git 忽略，字段为 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`）指定的密钥签名；缺少该文件时退回 debug 密钥。

```bash
ANDROID_NDK_HOME=~/Android/Sdk/ndk/27.2.12479018 scripts/build-android-rust.sh
(cd app && flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64 \
  --obfuscate --split-debug-info=<仓库外的符号目录>)
```

### 本地隔离 `herdr-core` 与 Android AVD 端到端测试

集成与端到端测试在独立临时目录中拉起本机 `herdr-core`（覆写 `HC_SESSION`、`HC_SOCKET` 与 `XDG_*` 环境变量），绝不干扰宿主机默认的 `herdr-core` 会话。完整测试分层与隔离细则见 [docs/testing.md](docs/testing.md)。

---

## 相关文档

- [设计系统规范](docs/design-system.md) —— 配色令牌、微立体光学层次与各视图工艺规范
- [领域术语表](GLOSSARY.md) —— `Machine`、`Core`、`Space`、`Tab`、`Pane`、`Agent`、`Sub-agent` 等统一定义
- [测试指南](docs/testing.md) —— 单元测试、本地隔离 `herdr-core` 集成测试与 AVD 验收规范
- [代码约定](docs/conventions.md) —— 仓库编码与注释规范

---

## 开源协议

本项目基于 [Apache License 2.0](LICENSE) 许可协议开源。
