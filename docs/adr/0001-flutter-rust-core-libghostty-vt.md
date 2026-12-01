---
status: accepted
---

# Adopt Flutter + Shared Rust Core (`russh` + `libghostty-vt`)

`anywhere` 采用 **Flutter（Dart）+ 共享 Rust Core（`russh v0.65+`、`tokio`、C ABI 封装 `libghostty-vt v1.0.2`）+ `flutter_rust_bridge v2`** 作为跨平台移动端技术栈，整体以 **Apache-2.0** 开源。Rust Core 统一承载 SSH 多跳跳板（ProxyJump）、标准私钥与 OpenSSH CA 证书认证、`herdr-core` Framed OpenRPC/事件流/状态机，以及 VT 仿真、主/备屏与 scrollback 搜索和 Kitty 静/动图解码，确保核心逻辑可 100% 离线 `cargo test`；Flutter 层聚焦跨 Android/iOS 的薄 UI 与自研 `RenderBox` 终端视图（消费 `GhosttyRenderState` 增量脏行与 Rust 解码后的 Kitty 图片帧），不引入独立 Android 前台服务（Foreground Service）后台常驻进程。

## Considered Options

- **纯 Flutter（`dartssh2` + `xterm.dart`）**：淘汰。`vicajilau/dartssh2 v4.2.0` 完全不支持 OpenSSH CA 签名证书（`*-cert-v01@openssh.com`）；`xterm.dart` 停更且无 Kitty 图形协议，并存在未修复的 Android IME 与选区缺陷。
- **KMP / Compose Multiplatform + `Termux`（Android）/ `SwiftTerm`（iOS）**：未选。虽然 Android 原生直调体验优秀，但 `Termux` 全仓为 GPLv3 only 且不支持 Kitty 图形协议，无法满足 Apache-2.0 与 v1 Kitty 静/动图要求；若同样改用自绘 `libghostty-vt`，Flutter 在双端 UI/渲染复用度与 `flutter_rust_bridge v2` 流式推帧成熟度上更有优势。
- **React Native + Rust（UniFFI JSI）**：淘汰。需同时维护 TS/JS、C++ JSI、Rust 与双端原生四层构建链，复杂度最高且无成熟原生高性能终端方案。
- **Go Core（`golang.org/x/crypto/ssh` + `gomobile`）**：淘汰。SSH 协议完备但 `gomobile` 处于 experimental 且无法直接生成 Dart 类型安全绑定，与 Flutter 工具链错配且额外增加 Go Runtime 体积。
- **`libssh`（LGPL-2.1） / `libssh2`**：淘汰。前者有 LGPL 静态链接合规摩擦，后者强绑定 OS Socket FD 且单线程非阻塞轮询，不适合多跳 ProxyJump 与多路并发复用。

## Consequences

- **双轨中文输入**：长段中文与复杂 IME 默认走 Flutter 原生 `TextField` 实现的 `Compose` 浮层；终端直输先采用极简 Flutter `TextInputClient`，若在 Android 官方模拟器（AVD）实测存在中文直输毛刺，则在 Android 侧局部降级为薄原生 `InputConnection` 代理。
- **构建与验证链路**：`libghostty-vt v1.0.2` 通过固定版本 Zig 在容器内交叉编译为多 ABI 静态库（覆盖真机 `arm64-v8a`、AVD 模拟器 `x86_64` 与未来 iOS 目标）留存复用，不依赖 GitHub Actions；所有移动端交互与输入验证统一以 Android 官方模拟器（AVD）为基线。
- **无后台常驻进程**：不引入独立 Android 前台服务，切后台后接受系统回收进程，依赖 Rust Core 的秒级自动重连、事件快照追平与本地草稿持久化保障无感恢复。
- **已知库坑点规避**：`russh` 侧须在 `Handler::check_server_key` 中改用 `ssh_key::known_hosts::KnownHosts`（绕过 `russh` 内置 `known_hosts` 对 `@cert-authority`/`@revoked` 的缺陷）。
