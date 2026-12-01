# 移动跨平台技术栈的终端渲染与 SSH 跳板/证书底层能力调研

> **调研基准日期**：2026-12-01  
> **适用范围**：`anywhere` 移动端客户端（硬约束：Android 优先交付 v1、技术栈原生支持 iOS、纯客户端直连无独立服务端、**SSH 单跳/多跳 ProxyJump + 标准私钥与 OpenSSH CA 签名证书 `*-cert.pub`**、完整高帧率 VT100/ANSI 终端渲染与 OSC 7501 截获）。  
> **核查方法**：全部能力判定均回溯至上游仓库源码、Release Tag、包仓库元数据及官方 Issue/文档，不采信二手博客或过期记忆。

---

## 执行摘要（Executive Summary）

1. **SSH 客户端底层库（最高风险项）仅有两家跨端无硬伤候选：`russh`（Rust）与 `golang.org/x/crypto/ssh`（Go）**。
   - **纯 Dart 路线一票否决**：`vicajilau/dartssh2`（v4.2.0，原 `TerminalStudio/dartssh2` 的活跃继任仓）虽已新增 `direct-streamlocal@openssh.com` 和多跳转发，但源码级核查确认其**完全不支持 OpenSSH CA 签名证书（`*-cert-v01@openssh.com` 全仓匹配为 0）**。
   - **JVM 路线不可跨端且各有缺口**：`hierynomus/sshj`（v0.41.2）和 `apache/mina-sshd`（2.20.1）均不支持 `direct-streamlocal@openssh.com`、仅限 Android（iOS 复用率 0%），且前者长期存在 Android P+ BouncyCastle JCE Provider 冲突，后者官方文档明确声明 Android 非支持目标。
   - **C 路线负担过重**：`libssh`（0.12.2）功能完备但采用 **LGPL-2.1**（静态链接至 iOS 或非 LGPL/GPL 开源项目时存在合规与分发摩擦）；`libssh2`（1.11.1 / `1.11.2_DEV`）虽已有证书方法名剥离与 UDS 转发，但其会话 API 强耦合 OS Socket FD（`ssh2-rs` 要求 `AsRawFd`）且为单线程非阻塞轮询模型，多跳 ProxyJump 与多路并发通道工程复杂度远高于 Rust/Go 方案。
   - **`russh`（v0.65.4, Apache-2.0）** 与 **`golang.org/x/crypto/ssh`（v0.59.0, BSD-3-Clause）** 均源码实证**原生全满足** OpenSSH CA 证书（含 Ed25519 / RSA-SHA2-256/512 / ECDSA）、任意层级 ProxyJump 嵌套（每跳独立凭据）、`direct-streamlocal@openssh.com` UDS 转发、加密私钥（passphrase）、同连接多路复用与 `keepalive@openssh.com`。
2. **移动端终端渲染层正处于代际切换：`xterm.dart` 停滞踩坑多，`libghostty-vt` v1.0.2 已稳定并原生内建 OSC 7501**。
   - `TerminalStudio/xterm.dart`（v4.0.0）已停更近 1.5 年，虽然暴露 `onPrivateOSC` 可截获 OSC 7501，但 Android 中文 IME 组合输入、退格失效、缺少移动端选区手柄以及全屏程序（alt-buffer）选区/滚动失效均是长期未修复 Open Issue。
   - **`libghostty-vt`（tag `vt-1.0.2`, MIT）已正式锁定稳定 C ABI**，不仅支持 Android/iOS 跨平台构建、增量脏行渲染状态（`GhosttyRenderState`）与选区手势，更**源码级原生内置了 OSC 7501 Program Status 协议解析器（`GHOSTTY_OSC_COMMAND_PROGRAM_STATUS`）与通用未知 OSC 回调**。代价是其仅提供 VT 引擎而不含 UI/IME，移动端封装包（如 Flutter 的 `flterm v0.0.6`、Android 的 `SagerNet/libghostty-android`）目前均处早期阶段（需小原型验证中文 IME 与触控选区）。
   - `Termux`（`terminal-emulator` + `terminal-view`, v0.118.3）仍是 Android 中文 IME 与触控选区的事实标杆，但存在三大限制：**仓库为 GPLv3 only**、默认丢弃未知 OSC（截获 OSC 7501 须改造或前置流拦截）、`TerminalSession` 强耦合本地 `forkpty` JNI 且仅限 Android（iOS 需另接 MIT 协议的 `SwiftTerm` v1.99.4）。
3. **推荐进入下一阶段技术选型决策的 3 套候选栈组合**：
   - **主推 1（跨端 UI 与核心复用率最高）**：**Flutter + Rust 核心（`russh` + `flutter_rust_bridge` v2）** + 终端层通过 Prototype 在 **`flterm`/`libghostty-vt`** 与 **自维护修补版 `xterm` 渲染层** 间择优。
   - **主推 2（Android v1 原生 IME/系统保活体验最优，同时保留 iOS 路径）**：**Kotlin Multiplatform / Compose Multiplatform（v1.12+, iOS 已 Stable）+ Rust 核心（`russh` + `UniFFI`/`gobley`）** + 终端层选 **`libghostty-vt` 自绘 Canvas/原生 View**（MIT 干净协议，跨双端）或 **Android `Termux` 剥离版 + 未来 iOS `SwiftTerm`**（需接受 GPLv3 或避免 GPL 传染边界）。
   - **备选 3（零 Rust 维护成本 / Go 偏好）**：**KMP（Android Kotlin + 未来 iOS Swift）+ Go 核心（`golang.org/x/crypto/ssh` + `gomobile bind`）** + 上述原生终端视图（Go 相对更适配 KMP/原生，而不建议硬配 Flutter）。

### Top 5 实证避坑清单

1. **勿在 `russh` 中直接使用内置 `russh::keys::known_hosts` 做主机证书/吊销校验**：源码核查及 [Eugeny/russh#823](https://github.com/Eugeny/russh/issues/823) 证实其仅按空格拆分 `host key`，未强制执行 `@revoked` 且不处理 `@cert-authority`；正确做法是在 `Handler::check_server_key(&PublicKeyOrCertificate)` 中调用 `russh` 已依赖的 `ssh-key` crate 的 `ssh_key::known_hosts::KnownHosts` 自行校验并持久化 TOFU/CA 记录。
2. **勿选用 `dartssh2` 企图走纯 Flutter 方案**：即便活跃分支 `vicajilau/dartssh2` 已升级至 `v4.2.0`，源码中仍完全没有 OpenSSH CA 证书认证路径，强行自实现证书解析、算法协商与签名边界风险极高。
3. **勿直接照搬原版 `xterm.dart` 交付中文 Android 终端**：原仓 `CustomTextEdit` 对 Android IME composing range 与 AOSP 退格处理存在未关缺陷（`#143`、`#164`、`#201`），且无原生移动端文本选择手柄（`#217`）。
4. **Android 15+ 前台保活切勿使用 `foregroundServiceType="dataSync"`**：Android 15（API 35+）起对 `dataSync` 施加了 **24 小时内累计 6 小时** 的硬性超时上限，超时未停服直接触发系统异常；SSH 长连接保活须改用 `specialUse`（配合 `PROPERTY_SPECIAL_USE_FGS_SUBTYPE`）并协同无状态快速重连。
5. **警惕 `Termux`（GPLv3 only）与 `libssh`（LGPL-2.1）的许可证约束**：若 `anywhere` 计划以 MIT/Apache-2.0 开源并兼容未来 iOS App Store 静态链接，须避开 GPLv3/LGPL-2.1 传染路径。

---

## 一、SSH 客户端底层库源码级实证对比（最高风险项）

### 1.1 候选库能力对比矩阵

| 维度 | `russh` (Rust) | `golang.org/x/crypto/ssh` (Go) | `libssh` (C) | `libssh2` (C) + `ssh2-rs` | `vicajilau/dartssh2` (Dart) | `hierynomus/sshj` (JVM) | `apache/mina-sshd` (JVM) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **最新版本与活跃度** | **`v0.65.4`** (2026-11, 极活跃) | **`v0.59.0`** (2026-11, 极活跃) | `0.12.2` (2026, 活跃) | `1.11.1` (2024-10) / `1.11.2_DEV` master 活跃；`ssh2-rs 0.9.7` | **`v4.2.0`** (2026-11, 活跃) | `v0.41.2` (2026-10, 活跃) | `sshd-2.20.1` (2026-10, 活跃) |
| **许可证** | **Apache-2.0** | **BSD-3-Clause** | **LGPL-2.1**（iOS 静态链接风险） | BSD-3-Clause（`ssh2-rs`: MIT/Apache-2.0） | MIT | Apache-2.0 | Apache-2.0 |
| **Android / iOS 复用** | **双端原生复用**（NDK + Xcode） | **双端原生复用**（`gomobile` / `cgo`） | 双端需交叉编译 C + OpenSSL/mbedTLS | 双端需交叉编译 C + OpenSSL/mbedTLS | 双端原生复用（纯 Dart） | **仅 Android**（iOS 0%） | **仅 Android**（iOS 0%，且官方不支持 Android） |
| **OpenSSH CA 用户证书** (`ed25519`/`rsa-sha2-256/512`/`ecdsa-*-cert-v01`) | **原生完整支持**（`authenticate_openssh_cert` + `best_supported_rsa_hash`） | **原生完整支持**（`NewCertSigner` + `MultiAlgorithmSigner`） | **原生完整支持**（`ssh_pki_import_cert_*`） | **支持**（`1.11.1` 已有 `plain_method` 与 RSA-SHA2 证书升级，需传 pubkey/cert blob） | **不支持**（源码 `cert-v01` 为 0 匹配） | **原生支持**（`KeyAlgorithms.java` 全系列） | **原生支持**（`OpenSshCertificate`） |
| **OpenSSH 主机证书校验** | **支持**（PR #641，`Handler::check_server_key` 接收 `PublicKeyOrCertificate`） | **原生完整支持**（`CertChecker` + `knownhosts`） | **支持**（`pki.c` 全系列解析） | **仅未发布 `master`**（PR #2539，1.11.1 未包含） | **不支持** | 支持（`KeyAlgorithms`） | 支持 |
| **单跳/多跳 ProxyJump**（每跳独立私钥/证书） | **原生极简嵌套**（`channel_open_direct_tcpip` → `into_stream()` → `connect_stream`） | **原生极简嵌套**（`client.Dial("tcp", ...)` → `ssh.NewClientConn`） | **内置支持**（`SSH_OPTIONS_PROXYJUMP` + pthread 进程内跳转，见 `socket.c`） | **困难**（`handshake` 绑定 OS FD/`AsRawFd`，需 socketpair/自定义 IO 回调桥接） | 支持（`SSHForwardChannel implements SSHSocket` 可套娃） | 支持（`newDirectConnection` + 自定义 SocketFactory） | 内置支持（`ProxyJump`） |
| **Unix Domain Socket 转发** (`direct-streamlocal@openssh.com`) | **原生支持**（`channel_open_direct_streamlocal`） | **原生支持**（`client.Dial("unix", path)` → `dialStreamLocal`） | **原生支持**（`ssh_channel_open_forward_unix`） | **原生支持**（`libssh2_channel_direct_streamlocal_ex` / `ssh2-rs` 已封装） | **原生支持**（v4.2.0 `_openForwardLocalUnixChannel`） | **无内置支持**（全仓 0 匹配，需自行继承 `AbstractDirectChannel`） | **无内置支持**（全仓 0 匹配） |
| **同连接多路 Channel / Exec 复用** | **原生 Tokio 异步并发**（`Handle` 可安全克隆并发开多通道） | **原生 Goroutine 并发**（`Client.NewSession` / `Dial` 并发安全） | **弱**（单 session 非线程安全，需手写事件循环串行调度） | **弱**（单 session 非线程安全，手工 EAGAIN 状态机） | **支持**（Dart 单线程 Event Loop 异步多路复用） | 支持（多线程阻塞模型） | 支持（NIO2 异步模型） |
| **加密 OpenSSH 私钥（Passphrase）** | **支持**（`ssh-key` + `bcrypt-pbkdf` + `zeroize`） | **支持**（`ParsePrivateKeyWithPassphrase`） | 支持 | 支持（OpenSSL/mbedTLS 解析） | 支持（纯 Dart `bcrypt` KDF，移动端首次解密略慢） | 支持（依赖 BouncyCastle） | 支持（依赖 BouncyCastle） |
| **`known_hosts` 校验** | 内置仅基础匹配（缺 `@cert-authority`/`@revoked`），**推荐改用 `ssh_key::known_hosts`** | **完整支持**（原生支持 `@cert-authority` 与 `@revoked`） | 支持（`ssh_session_is_known_server`） | 支持（`libssh2_knownhost_*`） | 无内置文件解析（仅提供 `onVerifyHostKey` 回调） | 支持（`OpenSSHKnownHosts`） | 支持（`KnownHostsServerKeyVerifier`） |
| **保活与切网重连** | 原生 `keepalive_interval` / `send_keepalive`（`keepalive@openssh.com`）+ 外部重连状态机 | `SendRequest("keepalive@openssh.com", true, nil)` + `DialContext` 外部重连 | `ssh_send_ignore` / 全局请求 + 外部重连 | `libssh2_keepalive_config` / `send` | 原生 `SSHKeepAlive` (`keepAliveInterval`) | `KeepAliveProvider.KEEP_ALIVE` | `ClientSession.setSessionHeartbeat` |

---

### 1.2 逐库源码级核查与实证细节

#### 1. `russh`（Rust，`v0.65.4`，Apache-2.0）— **综合首选**
- **仓库与版本**：[`Eugeny/russh`](https://github.com/Eugeny/russh)（[`crates.io/crates/russh`](https://crates.io/api/v1/crates/russh)），最新稳定版 `v0.65.4`（2026-11-21 发布），采用 `deny(clippy::unwrap_used)` / `deny(clippy::panic)` 安全基线（[README.md#L131-L139](https://github.com/Eugeny/russh/blob/main/README.md#L131-L139)）。
- **OpenSSH CA 证书认证（源码实证）**：
  - `Handle::authenticate_openssh_cert(user, PrivateKeyWithHashAlg, Certificate)` 直接接收私钥与 `ssh_key::Certificate`（[`russh/src/client/mod.rs#L530-L551`](https://github.com/Eugeny/russh/blob/main/russh/src/client/mod.rs#L530-L551)）。
  - 对于 RSA 证书，支持根据 RFC 8308 `server-sig-algs` 协商调用 `Handle::best_supported_rsa_hash()`，并在探测包与签名包中准确编码 `rsa-sha2-512-cert-v01@openssh.com` / `rsa-sha2-256-cert-v01@openssh.com`（[`russh/src/client/encrypted.rs#L465-L486`](https://github.com/Eugeny/russh/blob/main/russh/src/client/encrypted.rs#L465-L486)、[`#L1396-L1405`](https://github.com/Eugeny/russh/blob/main/russh/src/client/encrypted.rs#L1396-L1405)），兼容默认禁用 `ssh-rsa` 的 OpenSSH 8.8+ 服务端。
  - 主机证书校验已由 [PR #641](https://github.com/Eugeny/russh/pull/641) 合入，`Handler::check_server_key(&mut self, server_public_key: &PublicKeyOrCertificate)` 会将服务端下发的主机公钥或主机证书原样递交给调用方做信任判定（[`russh/src/client/mod.rs#L2872-L2877`](https://github.com/Eugeny/russh/blob/main/russh/src/client/mod.rs#L2872-L2877)、[`russh/src/cert.rs#L12-L67`](https://github.com/Eugeny/russh/blob/main/russh/src/cert.rs#L12-L67)）。
- **单跳/多跳 ProxyJump 与 UDS 转发（源码实证）**：
  - 任意层级 ProxyJump：上一跳 `Handle::channel_open_direct_tcpip(host, port, ...)`（[`client/mod.rs#L913-L936`](https://github.com/Eugeny/russh/blob/main/russh/src/client/mod.rs#L913-L936)）拿到 `Channel`，调用 `channel.into_stream()` 转为 `AsyncRead + AsyncWrite` 的 `ChannelStream`（[`russh/src/channels/mod.rs#L663`](https://github.com/Eugeny/russh/blob/main/russh/src/channels/mod.rs#L663)），再直接喂给 `russh::client::connect_stream(config, stream, handler)`（[`client/mod.rs#L1234`](https://github.com/Eugeny/russh/blob/main/russh/src/client/mod.rs#L1234)）。每一跳都是独立 `Handle` 与独立认证流程，天然支持跳板机与目标机使用不同私钥、不同 CA 证书甚至不同认证方式，且零额外本地端口占用。
  - Unix Domain Socket 转发：原生提供 `Handle::channel_open_direct_streamlocal(socket_path)`，底层发送 `direct-streamlocal@openssh.com`（[`client/mod.rs#L938-L955`](https://github.com/Eugeny/russh/blob/main/russh/src/client/mod.rs#L938-L955)、[`client/session.rs#L90-L95`](https://github.com/Eugeny/russh/blob/main/russh/src/client/session.rs#L90-L95)）。
  - 同连接多路复用：基于 Tokio 异步通道，可在同一终跳 `Handle` 上并发打开多个 `exec`（[`client/session.rs#L222`](https://github.com/Eugeny/russh/blob/main/russh/src/client/session.rs#L222)）、`shell/PTY` 及 `direct-streamlocal` / `direct-tcpip` 通道。
- **实证坑点与规避策略**：
  1. **`known_hosts` 缺陷**：`russh/src/keys/known_hosts.rs` 仅解析明文与 `|1|...` HMAC-SHA1 哈希主机名，**不解析 `@cert-authority` 且存在 `@revoked` 绕过缺陷**（[Issue #823](https://github.com/Eugeny/russh/issues/823)，[`known_hosts.rs#L92-L101`](https://github.com/Eugeny/russh/blob/main/russh/src/keys/known_hosts.rs#L92-L101)）。规避方法：直接复用 `russh` 已经引入的 `ssh-key` crate 中的 [`ssh_key::known_hosts::KnownHosts`](https://github.com/RustCrypto/SSH/blob/master/ssh-key/src/known_hosts.rs#L34-L163)（完整支持 `@cert-authority` 与 `@revoked`）在 `Handler::check_server_key` 中自行实现主机指纹/CA 信任逻辑。
  2. **移动端加密后端选择**：`russh/Cargo.toml` 要求在 `aws-lc-rs`（默认）与 `ring` 之间二选一（[`russh/Cargo.toml#L114-L122`](https://github.com/Eugeny/russh/blob/main/russh/Cargo.toml#L114-L122)）。经核查 [`aws-lc-rs/README.md`](https://github.com/aws/aws-lc-rs/blob/main/aws-lc-rs/README.md#L24-L29)，**非 FIPS 模式下 `aws-lc-rs` 永远不需要 CMake 或 bindgen**（仅需 Android NDK / Xcode 的 C 编译器）；若特定 ABI 遇阻，也可一键切换 `default-features = false, features = ["ring", "flate2", "rsa"]`。
  3. **上游 `ssh-key` RC 锁定**：`russh` 0.65.4 工作区当前锁定 `ssh-key = "=0.7.0-rc.12"`（[`Cargo.toml#L21`](https://github.com/Eugeny/russh/blob/main/Cargo.toml#L21)），在业务 crate 中直接引用 `ssh-key` 时应从 `russh::keys::ssh_key` 重导出以避免版本分裂。

#### 2. `golang.org/x/crypto/ssh`（Go，`v0.59.0`，BSD-3-Clause）— **Go 生态标杆**
- **仓库与版本**：[`golang/crypto`](https://github.com/golang/crypto)（module `v0.59.0`，2026-11-11 发布）。
- **协议完备度（源码实证）**：
  - **OpenSSH CA 证书**：[`ssh/certs.go#L24-L49`](https://github.com/golang/crypto/blob/master/ssh/certs.go#L24-L49) 定义完整证书算法集（含 `ssh-ed25519-cert-v01@openssh.com`、`rsa-sha2-256-cert-v01@openssh.com`、`rsa-sha2-512-cert-v01@openssh.com`、`ecdsa-sha2-nistp{256,384,521}-cert-v01@openssh.com`），`NewCertSigner(cert, signer)`（[`certs.go#L276-L294`](https://github.com/golang/crypto/blob/master/ssh/certs.go#L276-L294)）自动透传 `MultiAlgorithmSigner` 完成 RFC 8332 算法协商；`CertChecker` + [`ssh/knownhosts/knownhosts.go#L154-L194`](https://github.com/golang/crypto/blob/master/ssh/knownhosts/knownhosts.go#L154-L194) 原生支持 `@cert-authority` 与 `@revoked` 主机证书校验，是所有候选库中 `known_hosts` 语义最省心的实现。
  - **ProxyJump 嵌套**：`bastionClient.Dial("tcp", targetAddr)` 返回标准 `net.Conn`（[`ssh/tcpip.go#L409-L435`](https://github.com/golang/crypto/blob/master/ssh/tcpip.go#L409-L435)），传入 `ssh.NewClientConn(conn, targetAddr, targetConfig)`（[`ssh/client.go#L74`](https://github.com/golang/crypto/blob/master/ssh/client.go#L74)）即可无限层级嵌套，每跳独立 `ClientConfig`。
  - **UDS 转发**：`client.Dial("unix", socketPath)` 内部直接调用 `dialStreamLocal` 发送 `direct-streamlocal@openssh.com`（[`ssh/tcpip.go#L436-L452`](https://github.com/golang/crypto/blob/master/ssh/tcpip.go#L436-L452)、[`ssh/streamlocal.go#L52-L63`](https://github.com/golang/crypto/blob/master/ssh/streamlocal.go#L52-L63)）。
- **移动端核心限制（并非 SSH 能力，而是跨端桥接层）**：
  - `golang/mobile`（`gomobile bind`）官方 README 仍明确标注 **experimental / 无官方终端支持承诺**（[`golang/mobile/README.md#L14-L16`](https://github.com/golang/mobile/blob/master/README.md#L14-L16)）。
  - `gomobile bind` 仅接受受限类型子集（无泛型、无 Go channel/任意 struct 跨边界，需手写回调接口 + byte slice 编解码），打包进移动端会附带 Go Runtime 与 GC（单 ABI 增加约 6–12 MB 体积）；它能直接产出 Android `.aar`（Java/Kotlin）与 iOS `.xcframework`（ObjC/Swift），但**无法直接给 Flutter/Dart 生成类型安全绑定**（接入 Flutter 需绕道 `MethodChannel` 或 `go build -buildmode=c-shared/c-archive` + 手写 C ABI 与 `dart:ffi`）。

#### 3. `libssh`（C，`0.12.2`，LGPL-2.1）— **功能全但协议与集成负担重**
- **源码实证**：
  - [`src/pki.c#L385-L441`](https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/pki.c#L385-L441) 与 `#L2293-L2334` 完整支持 `ssh_pki_import_cert_*` 及全部 `*-cert-v01@openssh.com` 算法（含 `rsa-sha2-256/512-cert-v01` 与 `ssh-ed25519-cert-v01`）。
  - [`src/channels.c#L1238-L1284`](https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/channels.c#L1238-L1284) 提供 `ssh_channel_open_forward_unix`（发送 `direct-streamlocal@openssh.com`）。
  - [`src/options.c#L907-L920`](https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/options.c#L907-L920)、[`src/client.c#L625-L627`](https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/client.c#L625-L627) 与 [`src/socket.c#L1477-L1545`](https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/socket.c#L1477-L1545) 实现了基于 `pthread` 的进程内原生多跳 `SSH_OPTIONS_PROXYJUMP`（不依赖外部 `ssh` 可执行文件），并通过 `SSH_OPTIONS_PROXYJUMP_CB_LIST_APPEND` 为每一跳配置独立认证回调。
- **否决/降级原因**：
  1. **LGPL-2.1 许可证风险**（[`COPYING#L1-L15`](https://gitlab.com/libssh/libssh-mirror/-/blob/master/COPYING#L1-L15)）：在 iOS 平台（历史上限制动态链接或要求可重链接目标文件）及 MIT/Apache-2.0 开源分发时带来明显法务与打包摩擦。
  2. **并发与构建成本**：单 `ssh_session` 非线程安全，同时跑终端流 + `herdr-core` 控制通道需手写事件泵；且须为 Android 多 ABI 与 iOS 交叉编译 `libssh` + OpenSSL/mbedTLS C 工具链。

#### 4. `libssh2`（C，`1.11.1` / `1.11.2_DEV`）+ `ssh2-rs`（`0.9.7`）— **并发与多跳架构硬伤**
- **源码实证纠偏**：
  - 常见过时结论称 `libssh2` 完全不支持 OpenSSH 证书，但核查 [`libssh2-1.11.1/src/userauth.c#L1259-L1304`](https://github.com/libssh2/libssh2/blob/libssh2-1.11.1/src/userauth.c#L1259-L1304) 及 [`master/src/userauth.c#L1134-L1275`](https://github.com/libssh2/libssh2/blob/master/src/userauth.c#L1134-L1275) 证实：**用户证书认证已可用**（将 `*-cert.pub` 传入 `libssh2_userauth_publickey_frommemory`/`fromfile_ex` 的公钥参数，内部会剥离 `-cert-v01@openssh.com` 后缀匹配私钥类型并按 RFC 8332 升级 `rsa-sha2-256/512-cert-v01@openssh.com`）。
  - 主机证书校验（`hostkey.c`）在 `1.11.1` 中尚未包含，仅在未发布的 `master`（`1.11.2_DEV`）通过 [PR #2539](https://github.com/libssh2/libssh2/pull/2539) 合入。
  - [`src/channel.c#L429-L494`](https://github.com/libssh2/libssh2/blob/master/src/channel.c#L429-L494) 与 [`ssh2-rs/src/session.rs#L824-L835`](https://github.com/rust-lang/ssh2-rs/blob/master/src/session.rs#L824-L835) 原生支持 `direct-streamlocal@openssh.com`。
- **否决原因**：
  1. **多跳 ProxyJump 极不优雅**：`libssh2_session_handshake` 强绑定 OS Socket FD，Rust 封装 `ssh2-rs` 的 `Session::set_tcp_stream` 强制要求 `AsRawFd` / `AsRawSocket`（[`ssh2-rs/src/session.rs#L312-L324`](https://github.com/rust-lang/ssh2-rs/blob/master/src/session.rs#L312-L324)），无法直接将上一跳 `direct-tcpip` Channel 喂入下一跳，只能退回本地 loopback 监听转发或 `socketpair` 代理线程。
  2. **非异步阻塞模型**：单会话下多路通道（PTY + RPC + 心跳）不能真正并发，必须手写 `EAGAIN` 轮询调度器，且叠加 C 加密库交叉编译负担，在 Rust 生态中已被 `russh` 全面取代。

#### 5. `vicajilau/dartssh2`（Dart，`v4.2.0`，MIT）— **缺失 OpenSSH CA 证书，一票否决**
- **仓库演进**：原 `TerminalStudio/dartssh2` 在 pub.dev 上已指向社区维护的 [`vicajilau/dartssh2`](https://github.com/vicajilau/dartssh2)（[`pub.dev/packages/dartssh2`](https://pub.dev/packages/dartssh2) 最新 `v4.2.0`，2026-11-26 发布）。
- **源码核查结论**：
  - 优点：非常活跃，已支持 `strictKex`（CVE-2023-48795 防护）、`server-sig-algs`、`SSHKeepAlive`、带口令 OpenSSH 私钥（`SSHKeyPair.fromPem`）、`SSHForwardChannel implements SSHSocket` 多跳嵌套（[`ssh_forward.dart#L47`](https://github.com/vicajilau/dartssh2/blob/main/lib/src/forward/ssh_forward.dart#L47)）以及 `direct-streamlocal@openssh.com`（[`ssh_client.dart#L560-L567`](https://github.com/vicajilau/dartssh2/blob/main/lib/src/ssh_client.dart#L560-L567)）。
  - **硬伤（一票否决）**：全仓代码检索 `cert-v01` 命中 **0 条**；[`ssh_key_pair.dart#L26-L41`](https://github.com/vicajilau/dartssh2/blob/main/lib/src/ssh_key_pair.dart#L26-L41) 仅解析 `OPENSSH PRIVATE KEY` / `RSA PRIVATE KEY` / `EC PRIVATE KEY`，完全没有 `*-cert.pub` 证书格式解析、证书 blob 序列化与 `*-cert-v01@openssh.com` 公钥认证实现；同时纯 Dart `pointycastle` 在移动端的密钥派生与高吞吐加解密性能弱于原生 Rust/Go 密码库。因此**不可作为 `anywhere` 的 SSH 底座**。

#### 6. `hierynomus/sshj`（JVM，`v0.41.2`，Apache-2.0）与 `apache/mina-sshd`（JVM，`sshd-2.20.1`，Apache-2.0）— **仅限 Android 且 Android 适配多坑**
- **`sshj`**：[`KeyAlgorithms.java#L29-L45`](https://github.com/hierynomus/sshj/blob/master/src/main/java/com/hierynomus/sshj/key/KeyAlgorithms.java#L29-L45) 完整定义了 `ssh-ed25519-cert-v01@openssh.com`、`rsa-sha2-{256,512}-cert-v01@openssh.com` 与 `ecdsa-sha2-nistp*-cert-v01@openssh.com`，支持 `direct-tcpip`（[`DirectTCPIPChannel.java`](https://github.com/hierynomus/sshj/blob/master/src/main/java/net/schmizz/sshj/connection/channel/direct/DirectTCPIPChannel.java)）；但**全仓无 `direct-streamlocal@openssh.com`**，存在 Android P+ 系统内置精简 BouncyCastle 与 `bcprov-jdk18on` 的长期冲突问题（[Issue #540](https://github.com/hierynomus/sshj/issues/540)、[#188](https://github.com/hierynomus/sshj/issues/188)、[#905](https://github.com/hierynomus/sshj/issues/905)），且 **iOS 0% 复用**。
- **`apache/mina-sshd`**：[`docs/standards.md#L39-L118`](https://github.com/apache/mina-sshd/blob/master/docs/standards.md#L39-L118) 确认支持 OpenSSH CA 证书与 `ProxyJump`，但**无 `direct-streamlocal@openssh.com`**；其官方 [`docs/android.md#L3`](https://github.com/apache/mina-sshd/blob/master/docs/android.md#L3) 明确表态 *"The SSHD team has not checked the compatibility and usability of the libraries for the Android O/S. Furthermore, at present it is not a stated goal..."*，在 Android SDK 35 上需要手工覆盖 `user.home`/`user.dir`/`PathUtils`、替换 JCE Provider 与定制 ProGuard 规则（见社区 [PR #882](https://github.com/apache/mina-sshd/pull/882)），且同样 **iOS 0% 复用**。

---

## 二、移动端完整终端仿真与渲染组件实证对比

### 2.1 候选方案能力对比矩阵

| 维度 | `xterm.dart` (`v4.0.0`, 原仓) / `xterm2` (`v5.5.0`) | **`libghostty-vt` (`vt-1.0.2`)** + `flterm` / 自绘 | `Termux` (`terminal-emulator` + `terminal-view`, `v0.118.3`) | `SwiftTerm` (`v1.99.4`) | Rust `alacritty_terminal` (`v0.25.x` / `alacritty 0.17.0`) | `wezterm-term` | WebView + `xterm.js` |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **定位与范围** | 完整 VT 引擎 + Flutter 渲染与输入 Widget | **仅 VT 引擎 + 渲染状态/选区算法（C ABI）**；移动端 UI 靠 `flterm` 或自绘 | 完整 VT 引擎 + Android 原生 Canvas View + IME + 选区 | 完整 VT 引擎 + iOS UIKit/macOS CoreText View | **仅 VT 引擎 + Grid 状态机**（无 UI/渲染/IME） | **仅 VT 引擎**（重 monorepo，未发 crates.io） | 完整 Web 终端（嵌入式浏览器） |
| **许可证** | MIT（`xterm3` 某分叉为 AGPL-3.0 需避开） | **MIT** | **GPLv3 only**（原 `Android-Terminal-Emulator` 派生部分 Apache-2.0，但整个仓为 GPLv3） | **MIT** | **Apache-2.0** | MIT | MIT（依赖系统 WebView） |
| **适用平台** | Android + iOS（Flutter） | **Android + iOS**（C ABI / XCFramework / NDK） | **仅 Android** | **仅 iOS / macOS** | 引擎跨端，UI 需自建 | 引擎跨端，UI 需自建 | Android + iOS |
| **ANSI / 256 / 真彩色** | 完整支持 | **业界最全**（含 Kitty Graphics、SGR 下划线颜色、OSC 8/133/5522 等） | 完整支持（含 Sixel / iTerm2 图像） | 完整支持（含 OSC 52/5522 等） | 完整支持 | 完整支持 | 完整支持 |
| **OSC 7501 自定义序列截获** | **原生支持**（`Terminal.onPrivateOSC(code, args)`） | **原生一等公民支持**（内置 `GHOSTTY_OSC_COMMAND_PROGRAM_STATUS` 专门解析 OSC 7501 + 通用未知 OSC 回调） | **默认静默丢弃**（`doOsc()` `default:` 调用 `unknownParameter` 无回调，须改造或前置流拦截） | **原生支持**（`Terminal.registerOscHandler(code:handler:)`） | **默认丢弃**（`vte::ansi::Processor` 仅打 debug 日志，`Event` 无自定义变体，须外层流拦截或自定义 `vte::Perform`） | 支持（`termwiz` OSC 枚举含 Unspecified） | 原生支持（`registerOscHandler(7501, ...)`） |
| **CJK / Emoji 宽字符** | 基本支持（老版本 Unicode 11 宽字符表，组合 Emoji/VS16 偶发错位） | **业界领先**（完整 Unicode Grapheme Cluster、VS16、CJK 宽字符） | 成熟（内置 `WcWidth` 长期实战验证） | 成熟（偶有窄/宽字体溢出边角，见 #827） | 成熟（`unicode-width`） | 成熟（含 bidi） | 依赖 WebView 字体与 Canvas/WebGL 渲染器 |
| **Android IME 中文拼音输入** | **重灾区**（原仓长期未关 `#143` composing range 破坏按键、`#164` IME 异常、`#201` AOSP 退格失效、`#176` Gboard 纠错冲突） | 依赖外层封装（`flterm` 处于 `v0.0.6`，仍有 `#125`/`#145` 等 Android 输入修复进行中；原生 Android View 封装可控性高） | **Android 事实黄金标准**（`TerminalView.onCreateInputConnection` 针对 Gboard/三星/中文输入法有数年特化适配） | N/A（iOS 端 `UITextInput` 成熟，见 #170） | 需完全从零实现 Android `InputConnection` / Flutter `TextInputClient` | 同左 | **体验最差**（Android WebView `compositionstart`/`end`、退格吞字与软键盘遮挡顽疾） |
| **移动端文本选择与复制** | **原仓缺失**（Open `#217` 无移动端选区手柄/菜单、`#239` 全屏程序选区失效） | `libghostty-vt` 内置选区状态机与手势接口（`ghostty_selection_gesture_event`），UI 手柄需外层绘制 | **原生级成熟**（长按弹出原生放大镜手柄 + ActionMode 复制/粘贴菜单） | 成熟（iOS 原生交互，偶有小缺陷 #274） | 需从零构建移动端选区手柄与手势 | 同左 | 触摸长按选区与终端滚屏冲突严重 |
| **60/120fps 滚动与大吞吐** | 中等（`ParagraphCache` + RenderBox，alt-buffer 滚动存在 Open `#243` bug） | **极高**（`GhosttyRenderState` 增量脏行 + 后台滚动压缩 + 零拷贝行 ID） | **极高**（Android 原生 `Canvas` + `Scroller` 惯性滚动，低内存） | 高（CoreText；iOS Metal 渲染帧循环推进中，见 #878） | 解析极快，渲染帧率取决于自研渲染层 | 体积重、依赖大 | **最差**（DOM/WebGL 内存高、JS↔Native 频繁序列化大日志卡顿） |

---

### 2.2 关键实证发现与源码分析

#### 重大发现 A：`libghostty-vt`（`vt-1.0.2`, MIT）已正式锁定 1.0 C ABI 并原生内建 OSC 7501
- 核查 [`ghostty-org/ghostty`](https://github.com/ghostty-org/ghostty/tree/vt-1.0.2/include/ghostty) `vt-1.0.2` 头文件：
  - **C ABI 稳定承诺**：[`include/ghostty/vt.h#L10`](https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt.h#L10) 明确声明 *"The C ABI is stable from 1.0"*，并通过官方 CI 覆盖 Android 与 iOS。
  - **OSC 7501 原生一等公民支持**：[`include/ghostty/vt/osc.h#L97-L108`](https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt/osc.h#L97-L108) 直接定义了 `GHOSTTY_OSC_COMMAND_PROGRAM_STATUS = 28`（明确注释 *"A program status report or support query (OSC 7501)"*），[`include/ghostty/vt/terminal.h#L1250-L1405`](https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt/terminal.h#L1250-L1405) 提供了完整的 `GhosttyTerminalProgramStatus` 结构体（含 `IDLE / WORKING / DONE / BLOCKED` 状态及 `PERMISSION` 等子类型）和 `GhosttyTerminalProgramStatusFn` 同步回调；同时也提供 `GHOSTTY_OSC_COMMAND_UNKNOWN` / `GhosttyTerminalUnknownOscSequence` 供未来任意自定义 OSC 扩展。
  - **高性能增量渲染与选区**：[`include/ghostty/vt/render.h#L49-L98`](https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt/render.h#L49-L98) 提供 `GhosttyRenderStateDirty`（`FALSE / PARTIAL / FULL`）与不透明行 ID `GhosttyRenderStateRowId`，配合 `selection.h`、`search.h` 和空闲增量回滚压缩（`GHOSTTY_TERMINAL_COMPRESSION_MODE_INCREMENTAL`），大幅降低移动端自绘渲染器的开发难度。
  - **现实边界（必须清醒评估）**：
    1. `terminal.h#L37` 明确写出 *"It doesn't draw and it doesn't talk to a pty. Both of those are yours."*
    2. 移动端上层 UI 封装目前均较年轻：Flutter 生态 [`elias8/libghostty`](https://github.com/elias8/libghostty)（`pub.dev/packages/flterm` `v0.0.6`，31 stars，仍在修 Android 输入同步 PR `#145` 与 `#125`）；Android 生态 [`SagerNet/libghostty-android`](https://github.com/SagerNet/libghostty-android)（5 stars）与参考应用 [`jossephus/chuchu`](https://github.com/jossephus/chuchu)（308 stars，基于 libghostty 的 Android SSH 客户端）；iOS 生态 [`Lakr233/libghostty-spm`](https://github.com/Lakr233/libghostty-spm)（130 stars）；React Native 生态 [`arcboxlabs/expo-libghostty`](https://github.com/arcboxlabs/expo-libghostty)（36 stars）；Rust 绑定 [`Uzaaft/libghostty-rs`](https://github.com/Uzaaft/libghostty-rs)（426 stars）。
    3. 构建链需引入 Zig 编译 `libghostty-vt` 或消费预构建静态库/`.xcframework`。

#### 重大发现 B：`xterm.dart` 原仓停滞与 Android IME/选区顽疾
- 原仓 [`TerminalStudio/xterm.dart`](https://github.com/TerminalStudio/xterm.dart) 最新版本仍停留在 `v4.0.0`（2024-02-27），最近推送为 2025-06-19。
- **OSC 7501 能力尚可**：[`lib/src/core/escape/parser.dart#L1079`](https://github.com/TerminalStudio/xterm.dart/blob/master/lib/src/core/escape/parser.dart#L1079) 会将 `0`/`1`/`2` 以外的所有 OSC 分发至 `handler.unknownOSC`，对应 `Terminal.onPrivateOSC(String code, List<String> args)`（[`lib/src/terminal.dart#L64`](https://github.com/TerminalStudio/xterm.dart/blob/master/lib/src/terminal.dart#L64)、[`#L903`](https://github.com/TerminalStudio/xterm.dart/blob/master/lib/src/terminal.dart#L903)），可直接截获 OSC 7501。
- **移动端实战硬伤（源码与 Open Issue 实证）**：
  - [`lib/src/ui/custom_text_edit.dart#L188-L238`](https://github.com/TerminalStudio/xterm.dart/blob/master/lib/src/ui/custom_text_edit.dart#L188-L238) 通过 `deleteDetection` 预填两个空格哨兵 `'  '` 来猜测退格键，并依赖 `composing.isCollapsed` 一次性提交文本，在 Android 软键盘上导致大量未解问题：[#143 Composing range breaks key input on Android](https://github.com/TerminalStudio/xterm.dart/issues/143)、[#164 IME (Korean) support is not working properly](https://github.com/TerminalStudio/xterm.dart/issues/164)、[#201 Backspace key doesn't work on AOSP-based keyboards](https://github.com/TerminalStudio/xterm.dart/issues/201)、[#176 Gboard auto-correction conflict](https://github.com/TerminalStudio/xterm.dart/issues/176)。
  - 缺少移动端文本选区手柄与上下文菜单（[#217](https://github.com/TerminalStudio/xterm.dart/issues/217)），且全屏 TUI（如 Claude Code / Vim / tmux 所用的 alternate screen）存在选区与滚动失效（[#239](https://github.com/TerminalStudio/xterm.dart/issues/239)、[#243](https://github.com/TerminalStudio/xterm.dart/issues/243)）。
  - 社区出现延续分叉如 [`SoFluffyOS/xterm2`](https://github.com/SoFluffyOS/xterm2)（`v5.5.0`, MIT, 7 stars），但体量极小；若在 Flutter 路线中采用 `xterm` 架构，必须把 **fork/自维护输入与选区层** 或 **直接评估 `flterm` / `libghostty-vt` 自绘** 纳入工期预算。

#### 重大发现 C：`Termux` 的 GPLv3 约束与 `TerminalSession` 耦合边界
- **许可证**：[`termux/termux-app/LICENSE.md`](https://github.com/termux/termux-app/blob/master/LICENSE.md) 明确全仓采用 **GPLv3 only**（仅注明引用了 Apache-2.0 的历史 `jackpal/Android-Terminal-Emulator`），直接以库依赖或拷贝 `terminal-emulator`/`terminal-view` 到项目中将受 GPLv3 约束。
- **OSC 7501 与 SSH 接入改造量**：
  - [`TerminalEmulator.java#L2752-L3004`](https://github.com/termux/termux-app/blob/master/terminal-emulator/src/main/java/com/termux/terminal/TerminalEmulator.java#L2752-L3004) 的 `doOsc()` 中，`default:` 分支调用 `unknownParameter(value)` 丢弃未知 OSC，且 [`TerminalSessionClient.java`](https://github.com/termux/termux-app/blob/master/terminal-emulator/src/main/java/com/termux/terminal/TerminalSessionClient.java) 无自定义 OSC 回调——截获 OSC 7501 需修改 `doOsc()` 或在 Rust/SSH 收到原始字节流时做一层轻量 OSC 7501 旁路解析器（**其实旁路解析器对任何终端渲染器都通用！**）。
  - [`TerminalSession.java#L107`](https://github.com/termux/termux-app/blob/master/terminal-emulator/src/main/java/com/termux/terminal/TerminalSession.java#L107) 调用 `JNI.setPtyWindowSize(mTerminalFileDescriptor, ...)` 强绑定本地 Unix PTY；接入 SSH 时需绕开 `TerminalSession`，通过自定义 `TerminalOutput` 与 `TerminalEmulator.append(byte[], int)`（[`TerminalEmulator.java#L688`](https://github.com/termux/termux-app/blob/master/terminal-emulator/src/main/java/com/termux/terminal/TerminalEmulator.java#L688)）直接驱动渲染视图。
- **iOS 侧对称组件**：[`migueldeicaza/SwiftTerm`](https://github.com/migueldeicaza/SwiftTerm)（`v1.99.4`, MIT, 活跃维护至 2026-12）原生提供 `Terminal.registerOscHandler(code:handler:)`（[`Terminal.swift#L1928`](https://github.com/migueldeicaza/SwiftTerm/blob/main/Sources/SwiftTerm/Terminal.swift#L1928)），与 Android 侧原生视图配对在 KMP / 原生双壳方案中非常自然。

#### 重大发现 D：Rust VT 引擎（`alacritty_terminal` / `wezterm-term`）的取舍
- **`alacritty_terminal`**（Apache-2.0，配合 `alacritty/vte`）：解析器极稳，但 [`vte/src/ansi.rs#L1331-L1344`](https://github.com/alacritty/vte/blob/master/src/ansi.rs#L1331-L1344) 对未识别的 OSC 直接打 `debug!("[unhandled osc_dispatch]")` 并丢弃，[`alacritty_terminal/src/event.rs#L14-L59`](https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/event.rs#L14-L59) 亦无未知 OSC 事件变体；更关键的是，它只提供 Grid 数据结构，**移动端字体排布、GPU/Canvas 渲染、中文 IME 与选区手柄全部需要自研**。若走「自研渲染器 + 共享 VT 内核」路线，如今 `libghostty-vt` v1.0.2（原生 OSC 7501 + `GhosttyRenderState` 脏行 + 选区手势 + 滚动压缩）在能力密度上明显优于 `alacritty_terminal`。
- **`wezterm-term`**（MIT）：**未发布至 crates.io**（API 返回 404），[`term/Cargo.toml`](https://github.com/wezterm/wezterm/blob/main/term/Cargo.toml) 强依赖 monorepo 内大量桌面 crate（`termwiz`、`wezterm-bidi`、`image`、`terminfo`、`csscolorparser` 等），包体积与编译维护成本均不适合移动端。

---

## 三、跨平台移动框架组合综合评估

### 3.1 四大候选技术栈组合对比矩阵

| 评估维度 | 方案 A：Flutter + Rust (`russh` + `flutter_rust_bridge` v2) | 方案 B：KMP / Compose Multiplatform (`1.12+`) + Rust (`russh` + `UniFFI`/`gobley`) | 方案 C：React Native (New Arch/JSI) + Rust (`russh` + `uniffi-bindgen-react-native`) | 方案 D：Flutter + Go (`x/crypto/ssh` + `gomobile`/`cgo`) |
| :--- | :--- | :--- | :--- | :--- |
| **SSH 底层确定性** | **极高**（`russh v0.65.4` + `ssh-key` 全覆盖证书/ProxyJump/UDS） | **极高**（同左，共享同一份 Rust Core） | **极高**（同左，共享同一份 Rust Core） | **高**（`x/crypto/ssh v0.59.0` 协议同样全覆盖） |
| **FFI 桥接成熟度** | **极高**：[`flutter_rust_bridge v2.13.0`](https://github.com/fzyzcjy/flutter_rust_bridge)（Flutter Favorite），原生支持 `async fn`、Tokio、`StreamSink`（零拷贝 `Uint8List` 推终端字节流）、`cargokit` 自动编译 NDK/Xcode | **高**：[`uniffi v0.33.0`](https://github.com/mozilla/uniffi-rs)（支持 async Rust）+ [`gobley`](https://github.com/gobley/gobley) KMP Gradle 插件自动打通 Android JNI/JNA 与 iOS Swift/Kotlin Native cinterop | **中高**：[`uniffi-bindgen-react-native`](https://github.com/jhugman/uniffi-bindgen-react-native) 生成 C++ JSI TurboModule（支持 async 与回调），但须维护 JS/TS + C++ JSI + Rust + Android/iOS 原生四层构建链 | **低（明显错配）**：`gomobile` 官方 experimental 且不直接服务 Dart，Flutter 侧须额外封装 Android Kotlin/iOS Swift MethodChannel 转发，或用 `cgo` `c-shared`/`c-archive` 手写 C ABI + `dart:ffi` |
| **终端渲染落地路径** | (1) 评估 `flterm` (`libghostty-vt` Dart FFI)；(2) 或 fork/修补 `xterm.dart` 的 IME/选区；(3) 或 `libghostty-vt` + 自绘 Flutter `RenderBox`（单份 UI 跨双端） | (1) Android 用 `libghostty-vt` + Compose Canvas / 原生 View（双端可共享 Compose UI，MIT 干净）；(2) 或 Android 剥离嵌入 `Termux` View + 未来 iOS 嵌入 `SwiftTerm`（两端原生质感最佳，需评估 Termux GPLv3） | 无成熟纯 JS 高帧率原生终端（WebView `xterm.js` 体验差），仍需桥接原生视图（`expo-libghostty` 仅 36 stars 或 Android `Termux` + iOS `SwiftTerm`） | 同方案 A（Flutter 侧终端选型不变），但多了一层 Go↔Dart 高吞吐字节流序列化/桥接摩擦 |
| **Android v1 原生能力集成**（前台服务、通知、Keystore、IME） | 需通过 Flutter Platform Channel / 成熟插件（`flutter_foreground_task`、`flutter_secure_storage`）封装；长连接服务进程生命周期需特别小心 Flutter Engine 后台回收 | **一等公民原生直调**：直接写 Kotlin `Service`（`specialUse` FGS）、`NotificationCompat`、`AndroidKeyStore` / `BiometricPrompt`、`ConnectivityManager` 网络切换监听，无引擎后台存活风险 | 需写原生 Kotlin Module 暴露给 JS；Hermes JS 引擎与 Android 前台 Service 生命周期解耦比原生复杂 | 同方案 A，叠加 Go Runtime 在 Android Service 内的线程/内存管理 |
| **未来 iOS 复用率** | **85%–95%**（UI + 状态 + Rust SSH/协议全复用，仅 Keychain / 后台保活 / 推送薄壳分端） | **80%–90%**（Compose Multiplatform for iOS 自 `v1.8.0` 起已 Stable，最新 `v1.12.2` 默认独立线程并发渲染；若终端用 `Termux`+`SwiftTerm` 则仅终端 View 分端） | **70%–80%**（业务 UI 复用，但终端 View、后台保活、密钥库与 JSI 胶水均需双端维护） | **80%–90%**（UI 复用，但 Go 桥接层 Android/iOS 各有一套原生薄壳） |
| **Release 包体积估算**（单 `arm64-v8a` APK） | 约 **15–22 MB**（Flutter Engine ~7MB + Rust `russh` `opt-level=z` + LTO ~3–5MB + 可选 `libghostty-vt` ~1–2MB） | 约 **10–16 MB**（无独立 Flutter Engine；Compose + Rust `russh` ~3–5MB + 终端层 ~1–2MB） | 约 **16–25 MB**（RN Hermes + JSI + Rust + 原生终端库） | 约 **20–30 MB**（Flutter Engine ~7MB + Go Runtime & `x/crypto/ssh` ~8–12MB） |
| **开发与调试体验** | **极佳**（Flutter Sub-second Hot Reload，Dart 单一 UI 语言，Rust 核心可 `cargo test` 纯离线单元测试） | **优秀**（Android Studio 一站式 Kotlin 调试 + Compose Preview，Rust 核心同样 `cargo test` 离线可测；未来 iOS 需 Xcode + Compose Multiplatform 联调） | 中等（JS Fast Refresh 快，但 JSI C++ + Rust + 原生终端三端断点与构建排障成本高） | 较差（Dart + Kotlin/Swift + Go 三语言边界调试割裂，Go stack trace 跨 FFI 难追踪） |

### 3.2 Android 14/15/16 与 iOS 共有平台约束（与框架无关，v1 架构须前置设计）

1. **Android 15+ 前台服务保活红线**：
   - 官方文档（[Android 15 Foreground Service Changes](https://developer.android.com/about/versions/15/changes/foreground-service-types)）规定自 Android 15（API 35）起，`dataSync` 与 `mediaProcessing` 类型前台服务在 **24 小时窗口内最多累计运行 6 小时**，超时触发 `Service.onTimeout()` 并要求数秒内 `stopSelf()`，否则强制崩溃。
   - **架构应对**：SSH 终端/监控会话保活严禁申报 `dataSync`；v1 应申报 `android:foregroundServiceType="specialUse"` 并附 `PROPERTY_SPECIAL_USE_FGS_SUBTYPE` 说明（`connectedDevice` 仅限蓝牙/USB/NFC 外设不适用纯网络 SSH）。同时，由于未来 iOS 在切后台 30 秒后操作系统必然挂起 TCP Socket，**Rust/Go 连接层必须内置「移动切网/锁屏恢复的秒级无感重连状态机 + 跳板链重建」**，不把业务正确性押注在永不断线的 Socket 上。
2. **凭据与私钥安全边界**：
   - Android v1 使用 `AndroidKeyStore`（硬件 TEE / StrongBox 包装 AES-GCM 主密钥，可选 `BiometricPrompt` 解锁）加密存储私钥、证书及口令，运行期仅在 Rust 内存（配合 `zeroize` 擦除）短暂持有解密后的密钥对象；
   - 预留极薄的 `CredentialStore` 平台抽象接口，未来 iOS 直接映射至 `Keychain Services`（`kSecAttrAccessibleWhenUnlockedThisDeviceOnly` + `SecAccessControl`）。

---

## 四、推荐进入决策的 2–3 套候选栈组合

结合 `anywhere`「**Android 优先 dogfooding、技术栈原生支持 iOS、纯客户端直连、SSH CA 证书 + ProxyJump 零妥协、TDD 离线可测核心**」的目标，建议淘汰以下路线：
- **明确淘汰**：纯 Dart（`dartssh2` 缺 OpenSSH CA 证书）、JVM SSH（`sshj`/`mina-sshd` 无法复用至 iOS 且缺 UDS/Android 兼容坑）、`libssh`（LGPL-2.1 负担）/`libssh2`（多跳与多路复用架构差）、React Native（JSI + Rust + 原生终端四层链复杂度最高而无额外收益）、Flutter + Go（`gomobile` 与 Flutter 工具链天然错配）。

推荐以下 **2 套主推 + 1 套备选** 进入下一阶段选型决策，并建议在拍板前用 1–2 天小原型验证唯一不确定项（终端 IME 与选区）：

### 主推组合 1：Flutter + Rust Core（`russh` + `flutter_rust_bridge` v2）+ `libghostty-vt`（`flterm` 或自绘 RenderBox）
- **核心优势**：
  - 双端 UI 与业务代码复用率最高（85%–95%），未来扩 iOS 几乎零重写 UI；
  - `russh v0.65.4` + `flutter_rust_bridge v2.13.0` 是当下移动端 Rust 桥接最丝滑的组合，Rust 侧完全独立承载 SSH（证书/多跳/UDS）、`herdr-core` OpenRPC 客户端、重连状态机与 OSC 7501 旁路解析，支持 100% 离线 `cargo test` TDD；
  - 若 `libghostty-vt` + `flterm` 验证通过，可一步获得最完整 VT/OSC 7501/真彩色/CJK 能力且全栈 MIT/Apache-2.0 无 GPL 污染。
- **核心风险与必做验证（Prototype 聚焦点）**：
  - `flterm`（v0.0.6）尚处早期，必须真机实测 **Android 中文拼音输入法（Gboard / 搜狗 / 微信输入法）组合态、退格、快捷工具栏（Ctrl/Esc/Tab/方向键）与长按文本选区复制**；若 `flterm` IME 仍有毛刺，备选是在 Flutter 内自绘薄 `RenderBox` 消费 `libghostty-vt` `GhosttyRenderState`，或分叉修补 `xterm.dart`。
  - Android 后台前台服务需妥善隔离（推荐把 Rust SSH 长连接直接托管在 Android `ForegroundService` 生命周期内，Flutter UI 仅作可随时 attach/detach 的表现层，避免 Activity 销毁导致 SSH 断连）。

### 主推组合 2：Kotlin Multiplatform / Compose Multiplatform（`v1.12+`）+ Rust Core（`russh` + `UniFFI` / `gobley`）+ 平台最优终端视图
- **核心优势**：
  - **Android v1 交付风险最低、原生质感与稳定性天花板最高**：Foreground Service（`specialUse`）、通知渠道与快捷操作、Android Keystore / BiometricPrompt、`ConnectivityManager` 切网感知、Android `InputConnection` 中文 IME 全部零桥接直调；
  - Compose Multiplatform for iOS 已于 `v1.8.0` 正式 Stable（当前 `v1.12.2`），常规业务页面（会话列表、消息提醒、SSH 配置/跳板链管理）可跨 Android/iOS 共享；
  - 终端视图有两条清晰子路径：
    - **路径 2a（MIT/Apache-2.0 干净跨端）**：`libghostty-vt` + Android 原生 `View` / Compose `Canvas`（参考 [`jossephus/chuchu`](https://github.com/jossephus/chuchu) 架构，独立控制 Android `InputConnection` 与原生选区手柄）；未来 iOS 复用 `libghostty-vt` 或接 `SwiftTerm`（MIT）。
    - **路径 2b（Android IME/选区零自研，需接受 GPLv3）**：直接剥离复写 Termux `terminal-emulator`/`terminal-view`（去掉 `TerminalSession` forkpty 耦合），未来 iOS 对接 `SwiftTerm`（MIT）。
- **核心风险与权衡**：
  - Rust ↔ Kotlin 的 `UniFFI`/`gobley` 跨边界流式数据推送（`StreamSink` 等价物）比 `flutter_rust_bridge` 略繁琐（需通过 UniFFI async callback interface 推字节批次）；
  - 若走路径 2b，项目整体开源协议须兼容 **GPLv3**。

### 备选组合 3：Kotlin Multiplatform / 原生 UI + Go Core（`golang.org/x/crypto/ssh` + `gomobile bind`）
- **适用前提**：仅当维护者显著偏好 Go、不希望引入 Rust + Cargo 工具链时考虑。
- **核心优势**：`golang.org/x/crypto/ssh` 的 OpenSSH CA 证书、`knownhosts`（原生 `@cert-authority`/`@revoked`）、ProxyJump 嵌套与 `Dial("unix", ...)` UDS 转发全部开箱即用且成熟度极高；`gomobile bind` 直接编译为 Android `.aar` 与 iOS `.xcframework`，与 Kotlin/Swift 对接比配 Flutter 顺滑得多。
- **主要劣势**：`gomobile` 处于 experimental 状态、接口受限（无泛型/流式类型生成）、单 ABI 二进制多增 ~8–12 MB Go Runtime 与额外 GC 内存开销。

---

## 五、一手参考资料索引（Primary Sources）

### SSH 底层库
- `russh` (`v0.65.4`, Apache-2.0): https://github.com/Eugeny/russh
  - `russh/Cargo.toml`: https://github.com/Eugeny/russh/blob/main/russh/Cargo.toml
  - `Cargo.toml` (workspace `ssh-key`): https://github.com/Eugeny/russh/blob/main/Cargo.toml#L21-L29
  - `client/mod.rs` (`authenticate_openssh_cert`, `channel_open_direct_tcpip`, `channel_open_direct_streamlocal`, `connect_stream`, `Handler::check_server_key`): https://github.com/Eugeny/russh/blob/main/russh/src/client/mod.rs
  - `client/encrypted.rs` (`rsa-sha2-*-cert-v01@openssh.com`, `server-sig-algs`): https://github.com/Eugeny/russh/blob/main/russh/src/client/encrypted.rs
  - `channels/mod.rs` (`into_stream`): https://github.com/Eugeny/russh/blob/main/russh/src/channels/mod.rs#L663
  - `keys/known_hosts.rs` & Issue `#823` (`@revoked`): https://github.com/Eugeny/russh/blob/main/russh/src/keys/known_hosts.rs , https://github.com/Eugeny/russh/issues/823
  - Host certificate PR `#641`: https://github.com/Eugeny/russh/pull/641
- `ssh-key` (`known_hosts.rs` `@cert-authority` / `@revoked`): https://github.com/RustCrypto/SSH/blob/master/ssh-key/src/known_hosts.rs
- `aws-lc-rs` 交叉编译说明: https://github.com/aws/aws-lc-rs/blob/main/aws-lc-rs/README.md
- `golang.org/x/crypto/ssh` (`v0.59.0`, BSD-3-Clause): https://github.com/golang/crypto
  - `ssh/certs.go`: https://github.com/golang/crypto/blob/master/ssh/certs.go
  - `ssh/tcpip.go`: https://github.com/golang/crypto/blob/master/ssh/tcpip.go
  - `ssh/streamlocal.go`: https://github.com/golang/crypto/blob/master/ssh/streamlocal.go
  - `ssh/knownhosts/knownhosts.go`: https://github.com/golang/crypto/blob/master/ssh/knownhosts/knownhosts.go
- `golang/mobile` (`gomobile`): https://github.com/golang/mobile/blob/master/README.md
- `libssh` (`0.12.2`, LGPL-2.1): https://gitlab.com/libssh/libssh-mirror
  - `COPYING`: https://gitlab.com/libssh/libssh-mirror/-/blob/master/COPYING
  - `src/pki.c`: https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/pki.c
  - `src/channels.c`: https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/channels.c
  - `src/options.c` / `src/client.c` / `src/socket.c`: https://gitlab.com/libssh/libssh-mirror/-/blob/master/src/socket.c
- `libssh2` (`1.11.1` / `1.11.2_DEV`, BSD-3-Clause) & `ssh2-rs` (`0.9.7`):
  - `libssh2` `userauth.c` (`1.11.1` & `master`): https://github.com/libssh2/libssh2/blob/libssh2-1.11.1/src/userauth.c , https://github.com/libssh2/libssh2/blob/master/src/userauth.c
  - `libssh2` host cert PR `#2539`: https://github.com/libssh2/libssh2/pull/2539
  - `libssh2` `channel.c` (`direct-streamlocal@openssh.com`): https://github.com/libssh2/libssh2/blob/master/src/channel.c
  - `ssh2-rs` `session.rs`: https://github.com/rust-lang/ssh2-rs/blob/master/src/session.rs
- `vicajilau/dartssh2` (`v4.2.0`, MIT): https://github.com/vicajilau/dartssh2 , https://pub.dev/packages/dartssh2
  - `ssh_key_pair.dart`: https://github.com/vicajilau/dartssh2/blob/main/lib/src/ssh_key_pair.dart
  - `ssh_client.dart`: https://github.com/vicajilau/dartssh2/blob/main/lib/src/ssh_client.dart
  - `forward/ssh_forward.dart`: https://github.com/vicajilau/dartssh2/blob/main/lib/src/forward/ssh_forward.dart
- `hierynomus/sshj` (`v0.41.2`, Apache-2.0): https://github.com/hierynomus/sshj
  - `KeyAlgorithms.java`: https://github.com/hierynomus/sshj/blob/master/src/main/java/com/hierynomus/sshj/key/KeyAlgorithms.java
  - Android BouncyCastle Issues: https://github.com/hierynomus/sshj/issues/540 , https://github.com/hierynomus/sshj/issues/188 , https://github.com/hierynomus/sshj/issues/905
- `apache/mina-sshd` (`sshd-2.20.1`, Apache-2.0): https://github.com/apache/mina-sshd
  - `docs/standards.md`: https://github.com/apache/mina-sshd/blob/master/docs/standards.md
  - `docs/android.md`: https://github.com/apache/mina-sshd/blob/master/docs/android.md
  - Android PR `#882`: https://github.com/apache/mina-sshd/pull/882

### 终端仿真与渲染组件
- `libghostty-vt` (`vt-1.0.2`, MIT): https://github.com/ghostty-org/ghostty/tree/vt-1.0.2/include/ghostty
  - `vt.h`: https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt.h
  - `vt/osc.h` (OSC 7501 & Unknown OSC): https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt/osc.h#L90-L109
  - `vt/terminal.h` (`GhosttyTerminalProgramStatus`): https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt/terminal.h
  - `vt/render.h` (`GhosttyRenderStateDirty`): https://github.com/ghostty-org/ghostty/blob/vt-1.0.2/include/ghostty/vt/render.h
  - 生态绑定：`elias8/libghostty` (`flterm v0.0.6`): https://github.com/elias8/libghostty ; `SagerNet/libghostty-android`: https://github.com/SagerNet/libghostty-android ; `jossephus/chuchu`: https://github.com/jossephus/chuchu ; `Lakr233/libghostty-spm`: https://github.com/Lakr233/libghostty-spm ; `arcboxlabs/expo-libghostty`: https://github.com/arcboxlabs/expo-libghostty ; `Uzaaft/libghostty-rs`: https://github.com/Uzaaft/libghostty-rs
- `TerminalStudio/xterm.dart` (`v4.0.0`, MIT): https://github.com/TerminalStudio/xterm.dart
  - `terminal.dart` (`onPrivateOSC`): https://github.com/TerminalStudio/xterm.dart/blob/master/lib/src/terminal.dart#L62-L65
  - `custom_text_edit.dart`: https://github.com/TerminalStudio/xterm.dart/blob/master/lib/src/ui/custom_text_edit.dart
  - Open IME/选区/滚动 Issues: https://github.com/TerminalStudio/xterm.dart/issues/143 , https://github.com/TerminalStudio/xterm.dart/issues/164 , https://github.com/TerminalStudio/xterm.dart/issues/176 , https://github.com/TerminalStudio/xterm.dart/issues/201 , https://github.com/TerminalStudio/xterm.dart/issues/217 , https://github.com/TerminalStudio/xterm.dart/issues/239 , https://github.com/TerminalStudio/xterm.dart/issues/243
  - 社区分叉 `SoFluffyOS/xterm2` (`v5.5.0`): https://github.com/SoFluffyOS/xterm2
- `termux/termux-app` (`v0.118.3`, GPLv3 only): https://github.com/termux/termux-app
  - `LICENSE.md`: https://github.com/termux/termux-app/blob/master/LICENSE.md
  - `TerminalEmulator.java` (`append`, `doOsc`): https://github.com/termux/termux-app/blob/master/terminal-emulator/src/main/java/com/termux/terminal/TerminalEmulator.java
  - `TerminalSession.java` (PTY JNI 耦合): https://github.com/termux/termux-app/blob/master/terminal-emulator/src/main/java/com/termux/terminal/TerminalSession.java
  - `TerminalView.java` (`onCreateInputConnection`): https://github.com/termux/termux-app/blob/master/terminal-view/src/main/java/com/termux/view/TerminalView.java
- `SwiftTerm` (`v1.99.4`, MIT): https://github.com/migueldeicaza/SwiftTerm
  - `Terminal.swift` (`registerOscHandler`): https://github.com/migueldeicaza/SwiftTerm/blob/main/Sources/SwiftTerm/Terminal.swift#L1928
- `alacritty_terminal` (`v0.17.0`, Apache-2.0) & `alacritty/vte`:
  - `event.rs`: https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/event.rs
  - `vte/src/ansi.rs` (`osc_dispatch`): https://github.com/alacritty/vte/blob/master/src/ansi.rs#L1331
- `wezterm-term` (MIT): https://github.com/wezterm/wezterm/blob/main/term/Cargo.toml

### 跨平台框架、FFI 与移动系统规范
- `flutter_rust_bridge` (`v2.13.0`, MIT): https://github.com/fzyzcjy/flutter_rust_bridge , https://pub.dev/packages/flutter_rust_bridge
- `uniffi-rs` (`v0.33.0`, MPL-2.0): https://github.com/mozilla/uniffi-rs , https://crates.io/crates/uniffi
- `gobley` (KMP + Rust UniFFI): https://github.com/gobley/gobley
- `Compose Multiplatform` (`v1.12.2`, iOS Stable since `v1.8.0`): https://github.com/JetBrains/compose-multiplatform/releases/tag/v1.12.2
- `uniffi-bindgen-react-native`: https://github.com/jhugman/uniffi-bindgen-react-native
- Android 15 Foreground Service Types (`dataSync` 6 小时超时 / `specialUse`): https://developer.android.com/about/versions/15/changes/foreground-service-types
