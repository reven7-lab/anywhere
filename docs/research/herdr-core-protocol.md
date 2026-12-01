# `herdr-core` 通信协议、OpenRPC 接口与 SSH 接入机制调研报告

> **调研范围与一手基线**：本报告全部事实均直接核实自官方源码、OpenRPC Schema 与官方文档，未依赖二手文章。
> - **`herdrdev/herdr-core`（新一代无头终端运行时，`hc`）**：版本 `0.1.22`（协议代际 `generation: 1`），源码提交 [`9b1208b5`](https://github.com/herdrdev/herdr-core/tree/9b1208b513ec9390d7007a186767121cdbe996fb)
> - **`herdrdev/herdr-app`（新一代官方桌面客户端，GPUI）**：源码提交 [`950da937`](https://github.com/herdrdev/herdr-app/tree/950da9372f072295030df897a7f3222c2c051854)（最低依赖 `herdr-core >= 0.1.11`）
> - **`herdrdev/herdr`（旧版 Herdr 1 单二进制终端复用器）**：`master` 分支官方文档，仅用于代际边界与术语对照。

---

## 核心结论摘要（TL;DR）

1. **传输层与 SSH 接入**：`herdr-core` 在本地仅监听 Unix Domain Socket（Unix）或 Named Pipe（Windows），**无内置 TCP / WebSocket 服务，也无独立加密或鉴权层**。官方跨机接入（包括 `herdr-core` 多机互连与 `herdr-app` 客户端）统一采用**在无 PTY 的 SSH `exec` 通道上执行 `herdr-core connect`（即 `hc connect`）进行 stdin/stdout 原始字节桥接**，而非 `direct-streamlocal`（Unix Socket 转发）。该方式天然解决动态 socket 路径探测、守护进程自动拉起与登录环境采集、Windows Named Pipe 兼容以及绕过堡垒机 `AllowStreamLocalForwarding` 限制。
2. **控制面与数据面复用**：单条连接以 **Plain Mode（JSON-RPC 2.0 NDJSON）** 启动；发送 `hello {"framed": true, "generation": 1}` 后原地切换为 **Framed Mode（9 字节小端定长二进制帧头 `[channel:u32][kind:u8][len:u32]`，单帧上限 16 MiB）**。**单条 SSH `exec` 通道即可同时复用**：Channel 0 的并发 OpenRPC 1.3.2 控制面（36 个方法）、独立 Channel 的 `events.subscribe` 实时事件流，以及多个并发 `terminal.attach` PTY 双向字节流，并通过每通道 256 KiB 信用窗口（`CREDIT`）保证慢流绝不阻塞控制面或键盘输入。
3. **代际术语与领域边界**：新一代架构中，`herdr-core` 是纯粹的无头终端运行时，**没有 `Space` / `Workspace` / `Tab` / `Pane` / `Notification` 概念**，核心实体仅包括 `Core`、`Holder`、`Terminal`、`Status`（纯 OSC 7501 事实）、`Template`、`Document`、`Machine` 与 `Peer`。桌面端 `herdr-app` 的 **`Space` / `Tab` / `Pane` 布局树**（对应旧版 Herdr 1 的 `Workspace / Tab / Pane`）持久化在各目标机 `herdr-core` 的不透明文档 `doc.get/set("herdr-app")` 中，跨客户端已读与置顶态共享在终端标签 `herdr.seen=<turn>` 与 `herdr.pinned=1` 中，面向人类的通知则完全由客户端根据 `events.subscribe` 本地计算触发。
4. **多机拓扑与移动端策略**：`herdr-core` 在收到不含 `hello.core` 字段的普通客户端连接时，既返回本机终端也透明聚合本机通过 `hc machine add` 接入的下一跳机器（单跳防环）。对于 `anywhere`（纯移动客户端 + SSH ProxyJump + 私钥/OpenSSH CA 证书直连），**主拓扑应采用客户端直接扇出连接各目标机（每台目标机仅需 1 条 SSH `exec` 通道）**，避免单点 Hub 与短期 CA 证书托管问题，同时兼容读取/写入各目标机的 `herdr-app` 布局文档与 `herdr.seen`/`herdr.pinned` 标签，实现与官方桌面端无缝共享状态；若某目标机本身配置了 `hc machine`，客户端可按 `core.id` 去重或将其作为可选 Hub 聚合能力。

---

## 一、代际演进与组件边界：Herdr 1 vs Herdr 2（`herdr-core` / `herdr-app`）

理解协议前必须严格区分 `herdrdev` 组织下三个并存仓库的职责，避免将旧版 Herdr 1 或桌面端 `herdr-app` 的概念误归给 `herdr-core`：

| 维度 | 旧版 Herdr 1 (`herdrdev/herdr`) | 新一代运行时 (`herdrdev/herdr-core` / `hc`) | 新一代桌面客户端 (`herdrdev/herdr-app`) |
| --- | --- | --- | --- |
| **定位** | 单二进制终端工作区复用器（自带 TUI 渲染 + 后台 server） | **无头终端运行时**（"Core draws nothing; Core is a runtime, not a multiplexer"） | 原生 GPUI 桌面客户端 + 文件驱动布局/Mod 系统 |
| **源码关系** | 一代独立代码库 | 全新重写代码，不拷贝 Herdr 1；内嵌上游 `libghostty-vt` | 通过 `hc connect` 消费 `herdr-core` 公开协议 |
| **顶层容器术语** | `Workspace` → `Tab` → `Pane` | **无布局容器**，只有扁平的 `Terminal`（可带 `parent` 与自由 `labels`） | `Space` → `Tab` → `Pane`（以 JSON 存入各机 `doc` `"herdr-app"`） |
| **Agent 状态来源** | 进程识别 + 屏幕启发式规则 + 集成插件（含 `unknown` 状态） | **仅信 OSC 7501（Program Status Protocol）**，绝不从屏幕文本猜状态、无厂商注册表 | 消费 `herdr-core` 的 OSC 7501 状态 + `turn` + `herdr.seen` 标签映射 UI 态 |
| **控制协议** | 私有本地 Socket JSON Schema API（`herdr api schema`） | **OpenRPC 1.3.2** over JSON-RPC 2.0（Plain / Framed） | 消费 `herdr-core` OpenRPC + 自身窗口控制命令 |
| **一手来源** | [`herdr/docs/next/.../concepts.mdx`](https://github.com/herdrdev/herdr/blob/master/docs/next/website/src/content/docs/concepts.mdx), [`socket-api.mdx`](https://github.com/herdrdev/herdr/blob/master/docs/next/website/src/content/docs/socket-api.mdx) | [`herdr-core/AGENTS.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/AGENTS.md), [`README.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/README.md) | [`herdr-app/AGENTS.md`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/AGENTS.md), [`defaults/AGENTS.md`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/defaults/AGENTS.md) |

### 官方核心术语对照表（供 `GLOSSARY.md` 对齐）

| 官方术语 | 所属层 | 准确定义与说明 | 一手来源 |
| --- | --- | --- | --- |
| **`Core`** (`CoreInfo`) | `herdr-core` | 一个命名 `Session` 下运行的后台守护进程（`herdr-core serve`），拥有永久随机 `id`（存于 `core.json`，检测磁盘克隆 `machine_id` 变化时会重置）与显示名 `name`（默认主机名）。 | [`src/api/types.rs#L12-L18`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api/types.rs#L12-L18), [`src/server.rs#L123-L169`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/server.rs#L123-L169) |
| **`Session`** (`HC_SESSION`) | `herdr-core` | 同一用户账号下隔离的 `herdr-core` 实例命名空间（默认为 `default`），拥有独立的状态目录与 socket/pipe；**不是安全边界**，仅用于隔离多组终端或测试。 | [`docs/security.md#L33-L45`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/security.md#L33-L45), [`src/paths.rs#L85-L95`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/paths.rs#L85-L95) |
| **`Holder`** (`HolderInfo`) | `herdr-core` | 实际持有 PTY 与子进程树的独立进程（`herdr-core hold`）。`Core` 升级或计划重启（`server.restart`）时，`Holder` 保持终端进程存活，由新 `Core` 接管（handover）。 | [`docs/security.md#L10-L12`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/security.md#L10-L12), [`src/holder_proto.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/holder_proto.rs) |
| **`Terminal`** (`Terminal`) | `herdr-core` | 核心运行单元：一个持久 PTY 及其 `libghostty-vt` 屏幕状态机与元数据。拥有不可复用的永久地址 `address`（如 `t1`..`t9z`，跨机写作 `machine/t7`）、可选活跃唯一 `name`、自由 `labels`、父终端 `parent`、OSC 7501 `status`/`records`、`turn`、`foreground` 等。 | [`src/terminals.rs#L13-L144`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/terminals.rs#L13-L144) |
| **`Machine`** (`Machine` / `MachineView`) | `herdr-core` | 一个 `Core` 通过 `hc machine add` 添加的远端 `Core` 配置及其连接状态（`connecting` / `connected` / `needs_login` / `needs_update` / `unreachable`）。含 `temporary` 标记用于区分短期沙箱。 | [`src/machines.rs#L13-L41`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs#L13-L41), [`src/remote.rs#L197-L236`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote.rs#L197-L236) |
| **`Peer`** | `herdr-core` | 拨入本 `Core` 的另一个 `Core`（握手时带 `hello.core`），用于支持远端父子 Agent 反向回传报告与笔记，持久化于 `peers.json`。普通应用客户端**不是** `Peer`。 | [`src/remote.rs#L670-L754`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote.rs#L670-L754) |
| **`Document`** (`doc.*`) | `herdr-core` | 存储在 `Core` 状态目录 `docs.json` 中的不透明 JSON 文档（单文档上限 1 MiB，带单调 `version` 乐观锁 CAS），`Core` 不解析其内容，供上层客户端共享状态（如 `herdr-app` 布局）。 | [`schema/README.md#L181-L219`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/README.md#L181-L219), [`src/api/doc.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api/doc.rs) |
| **`Template`** | `herdr-core` | `~/.config/herdr-core/templates/<name>.md` 中的角色模板文件（命令行 + 开场指令 + 可选 `ready`/`submit`/`stop`/`paste_gap_ms` 覆盖），在目标机本地解析执行。 | [`docs/templates.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/templates.md) |
| **`Status`** (OSC 7501) | `herdr-core` | 程序通过 OSC 7501 主动上报的根状态（`status`）及多任务子记录（`records`）。包含 `state` / `kind` / `progress` / `app` / `title` / `msg`。 | [`src/status.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/status.rs) |
| **`Note`** (`<hc>...</hc>`) | `herdr-core` | **仅限 Agent 之间**：子终端 `blocked`/`error`/退出时，`Core` 在父 Agent 终端空闲后自动键入 `<hc>...</hc>` 文本提示；**并非**面向人类的移动端推送通知。 | [`src/notes.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/notes.rs) |
| **`Space` / `Tab` / `Pane`** | `herdr-app`（客户端层） | **准确命名是 `Space`（不再叫 Herdr 1 的 `Workspace`）**。每个 `Space` 归属一台机器，包含多个 `Tab`，每个 `Tab` 是一棵布局树（`Row`/`Column`/`Stack`/`Block`），叶子节点 `Pane` 指向 `Terminal` 地址（或桌面端 Mod）。序列化存于各机 `doc` `"herdr-app"`。 | [`herdr-app/defaults/AGENTS.md#L100-L120`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/defaults/AGENTS.md#L100-L120), [`herdr-app/src/mirror.rs`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/mirror.rs) |
| **`Agent` & `Alert`（通知）** | `herdr-app`（客户端层） | 任何曾通过 OSC 7501 上报过状态的 `Terminal`（`reported: true`）在客户端视图中呈现为 `Agent`；客户端依据 `status` 转换与 `herdr.seen=<turn>` 标签计算 `Alert::Blocked` / `Alert::Done` 并触发提醒。 | [`herdr-app/docs/labels.md`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/docs/labels.md), [`herdr-app/src/model.rs#L551-L606`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/model.rs#L551-L606) |

---

## 二、传输层与 SSH 接入机制

### 2.1 本地端点与安全信任边界

`herdr-core` **绝不监听 TCP、UDP 或 WebSocket 端口**，也不提供独立的 API 密码、Token 或二次加密层，完全依赖操作系统账号权限与外部 SSH 传输安全（[`docs/security.md#L18-L57`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/security.md#L18-L57)）：

- **Unix（Linux / macOS）**：监听 Unix Domain Socket，状态目录与 socket 目录创建时权限 `0700`（[`src/platform/unix.rs#L155-L168`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/platform/unix.rs#L155-L168)）。路径解析优先级（[`src/paths.rs#L17-L48`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/paths.rs#L17-L48)）：
  1. 环境变量 `HC_SOCKET`；
  2. 配置文件 `~/.config/herdr-core/config.toml`（或 `$XDG_CONFIG_HOME/herdr-core/config.toml`）中的 `socket` 字段；
  3. `$XDG_RUNTIME_DIR/herdr-core/<session>.sock`；
  4. 若无 `XDG_RUNTIME_DIR`（常见于非 PAM/精简 SSH 环境），检查 `/run/user/<uid>` 是否存在，存在则用 `/run/user/<uid>/herdr-core/<session>.sock`；
  5. 回退到状态目录 `~/.local/state/herdr-core/<session>/<session>.sock`（支持 `XDG_STATE_HOME` 覆盖）。
  - 注意：`sockaddr_un.sun_path` 长度硬上限在 macOS 为 103 字节、Linux 为 107 字节，且需要给 `<session>.holder.<8hex>.sock` 留出余量（[`src/paths.rs#L36-L47`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/paths.rs#L36-L47)）。
- **Windows**：监听 Named Pipe `\\.\pipe\herdr-core-<user>-<session>.sock`（`reject_remote_clients(true)`，ACL 仅允许当前用户与 `SYSTEM`，带完整性级别保护；[`src/platform/windows.rs#L193-L380`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/platform/windows.rs#L193-L380)）。

### 2.2 官方远端 SSH 接入通道：`hc connect`（stdio 桥接）

无论是官方 `herdr-core` 的跨机互连（[`src/machines.rs#L246-L268`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs#L246-L268)）还是官方桌面端 `herdr-app`（[`herdr-app/src/hc.rs#L358-L365`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/hc.rs#L358-L365)），对外暴露的**唯一官方协议桥接入口都是 `herdr-core connect`（别名 `hc connect`）**：

- **`hc connect` 的内部行为**（[`src/cli.rs#L526-L537`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/cli.rs#L526-L537), [`#L720-L794`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/cli.rs#L720-L794)）：
  1. 支持 `--session <name>` 或 `HC_SESSION=<name>`；
  2. 调用 `platform::connect_for_app(&paths)` → 在 Linux/Windows 上等价于 `client::connect_or_start`（在 macOS 上还会校验 GUI login session），若目标 `herdr-core` 未启动，则自动以脱离子进程 / `systemd` / `launchd` 拉起并等待最多 15 秒至 socket 就绪（[`src/client.rs#L77-L142, L251`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/client.rs#L77-L142)）；
  3. 之后进入纯字节双向透传：把 `stdin` 转发给本地 socket/pipe，把本地 socket/pipe 原样无缓冲写入 `stdout`（Plain Mode 按行计数确保 Windows 半关闭前收齐响应，发送 framed `hello` 或 `events.subscribe` 后立即进入纯原始字节泵 `pump`）。
- **官方 SSH 拨号命令**（[`src/machines.rs#L75-L86, L246-L268`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs#L246-L268)）：
  - **SSH 通道要求**：**必须使用无 PTY 的 `exec` 通道（等效 OpenSSH `-T`）**，禁止分配远端 PTY，否则行规程（CRLF 转换、回显、流控字符）会破坏二进制帧协议（[`docs/machines.md#L161-L162`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/machines.md#L161-L162)）。
  - **官方推荐 SSH 保活参数**：`BatchMode=yes`、`ConnectTimeout=10`、`ServerAliveInterval=15`、`ServerAliveCountMax=4`（约 60 秒死连接检测，与 15 秒应用层心跳互补）。
  - **Unix 远端引导命令**（兼容 `PATH` 缺失 `~/.local/bin` 的非登录 SSH 环境，[`src/machines.rs#L258-L261`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs#L258-L261)）：
    ```sh
    sh -c 'p=$(command -v herdr-core) || p=$HOME/.local/bin/herdr-core; [ -x "$p" ] || { echo "herdr-core is not installed here" >&2; exit 127; }; [HC_SESSION=<session> ]exec "$p" connect'
    ```
  - **Windows 远端引导命令**（同时兼容默认 shell 为 `cmd` 或 PowerShell，[`src/machines.rs#L252-L256`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs#L252-L256)）：
    ```cmd
    cmd /d /c "if exist .\AppData\Local\Programs\herdr-core\herdr-core.exe (.\AppData\Local\Programs\herdr-core\herdr-core.exe connect [--session <session>]) else (echo herdr-core is not installed here 1>&2 & exit /b 127)"
    ```
  - **登录 Banner 容错**：远端 shell profile 若在握手前向 stdout 打印多余文本，`machines::dial_once`（[`src/machines.rs#L339-L354`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs#L339-L354)）在发送首条 `hello`（`id: 1`）后按行跳过非匹配 JSON 行直到收到 `id == 1` 的合法 JSON 响应（超时 20 秒），之后立即切入二进制帧读取。`anywhere` 移动端客户端应复刻该首行容错，并同时把 stderr 缓冲用于诊断 `herdr-core is not installed here`（`exit 127`）或权限/路径错误。

### 2.3 为什么采用 SSH `exec`（`hc connect`）而非 `direct-streamlocal`（Unix Socket 转发）？

| 对比维度 | SSH `exec` 执行 `hc connect`（官方路径） | SSH `direct-streamlocal@openssh.com` 直连 UDS |
| --- | --- | --- |
| **动态 Socket 路径解析** | 自动按 `HC_SOCKET` → `config.toml` → `XDG_RUNTIME_DIR` → `/run/user/<uid>` → `XDG_STATE_HOME` 解析，客户端零猜测 | 客户端无法预先知道远端实际 socket 路径（需额外 exec 探测） |
| **Core 自动拉起与环境加载** | 目标机重启或 Core 未启动时自动 `connect_or_start`，并自动加载远端登录 shell 环境（`PATH`、`.zprofile` 等） | 若远端 Core 未运行直接 `ECONNREFUSED`，无法拉起 |
| **Windows 目标机支持** | 原生支持，透明桥接 Windows Named Pipe | **完全不支持**（Windows 无 Unix Domain Socket 端点） |
| **跳板机 / 企业 sshd 兼容性** | 标准 SSH `exec` 通道（`-T`），只要允许 SSH 登录几乎都放行 | 依赖远端 `sshd_config` 开启 `AllowStreamLocalForwarding`，企业安全基线常关闭 |
| **多会话切换** | 直接传 `HC_SESSION=<name>` 或 `--session <name>` | 需拼接并维护不同 session 路径与长度限制 |
| **协议一致性与长期维护** | `herdr-core` 与 `herdr-app` 唯一官方消费路径，自动受 CI 回归保障 | 绕过 `connect_for_app`（如 macOS 登录会话检查与 Windows 提权检测） |

**结论**：`anywhere` 应**坚定采用 SSH `exec`（无 PTY）执行 `herdr-core connect`**，不走 `direct-streamlocal`。

### 2.4 远端运行环境约束与诊断字段

- **Linux `systemd` 登出保活（Linger）**：若远端 Linux 开启了 `systemd-logind` 且未启用用户 lingering，当用户最后一个 SSH 连接断开时，systemd 可能会杀掉该用户后台的 `herdr-core` 与所有终端进程。`herdr-core` 启动时会尝试自动启用 linger，并在 `hello`、`server.status` 与 `MachineView` 中返回：
  - `keeps_running_after_logout: bool | null`（`false` 表示登出会停机；`true` 表示已保活；`null` 表示非 Linux/不适用或尚在首轮检测中）
  - `logout_linger_user: string | null`（用于提示用户执行 `sudo loginctl enable-linger -- <user>`）
  - 来源：[`docs/machines.md#L4-L16`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/machines.md#L4-L16), [`src/api/types.rs#L126-L130`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api/types.rs#L126-L130)。
  - **对移动端价值**：移动端随时断网/切后台，`anywhere` 应在 `hello` 返回 `keeps_running_after_logout === false` 时在机器详情页给出明确横幅提醒！
- **Windows 提权 SSH 启动限制**：若 Windows 目标机的 SSH 会话是管理员提权会话而同账号有普通桌面会话，直接通过 SSH 自动拉起 Core 会导致桌面进程无法访问其高完整性管道（[`src/SKILL.md#L217-L220`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/SKILL.md#L217-L220)）。

---

## 三、OpenRPC 控制面接口、领域模型、错误模型与版本策略

### 3.1 OpenRPC 1.3.2 元信息

`herdr-core` 采用**单一方法表宏（`methods!`）同时驱动 RPC 分发、`hello.methods` 列表与 OpenRPC 文档生成**（[`src/rpc.rs#L170-L202`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/rpc.rs#L170-L202), [`src/api.rs#L45-L177`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api.rs#L45-L177)）：
- 规范版本：`openrpc: "1.3.2"`（JSON Schema Draft 2020-12，参数按名称传递 `paramStructure: "by-name"`）
- 静态制品：[`schema/hc.openrpc.json`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/hc.openrpc.json)（共 **36 个方法**、**39 个共享 Schema**；CI 测试强制校验其与源码同步）
- 运行时自省：调用 `rpc.discover` 或命令行 `hc schema` 返回完全一致的 OpenRPC 文档。

### 3.2 完整 OpenRPC 方法清单（36 个方法）

> 标记说明：参数带 `?` 为可选；`[Framed 必需]` 表示仅允许在 `hello {framed: true}` 后的 Framed Mode 下调用，否则返回 `needs_framed`。

#### 1. 握手、自省与服务端生命周期（5 个）

| 方法名 | 参数 | 返回类型 | 说明与要点 |
| --- | --- | --- | --- |
| `hello` | `generation?`, `framed?`, `core?`, `calls_you?`, `features?` | `HelloResult` | 协议握手；`framed: true` 在响应发出后立即切换 Framed Mode。**普通客户端切勿传 `core`**（仅 Core-to-Core 互连使用）。 |
| `rpc.discover` | *(空)* | OpenRPC Document | 返回当前运行 Core 的完整 OpenRPC 1.3.2 文档。 |
| `server.status` | *(空)* | `StatusResult` | 返回 `core` 身份、`version`、`pid`、`uptime_ms`、`holder`/`holders`、活跃/已结束终端计数、`installed_by`、`keeps_running_after_logout`。 |
| `server.restart` | `environment?` | `StopResult` | 计划重启：保存屏幕快照，Holder 保持终端存活由新 Core 接管。 |
| `server.stop` | *(空)* | `StopResult` | 停止 Core 及其程序；`keep: true` 终端保持挂起待下次启动恢复。 |

#### 2. 终端生命周期、模板与元数据（8 个）

| 方法名 | 参数 | 返回类型 | 说明与要点 |
| --- | --- | --- | --- |
| `terminal.run` | `argv?`, `line?`, `cwd?`, `on?`, `env?`, `size?`, `display?`, `name?`, `labels?`, `parent?`, `no_parent?`, `no_notify?`, `outlive_parent?`, `die_with_parent?`, `rm?`, `keep?`, `wait?`, `timeout?`, `caller?` | `RunResult` | 启动命令/默认 shell/角色模板。支持在启动前预设 `size`（否则用 headless 默认 200×120）与 `display`（颜色与像素单元尺寸），避免程序启动初期查询尺寸闪烁。 |
| `templates.list` | *(空)* | `TemplatesResult` | 列出该机 `~/.config/herdr-core/templates/*.md` 模板名称、描述与命令。 |
| `terminal.list` | `all?`, `labels?` | `ListResult` | 列出活跃终端（`all: true` 含已结束），返回 `terminals`、`hidden_finished`、`machines`（并行向已添加机器汇总，单机超时 3s）。 |
| `terminal.get` | `terminal`, `caller?` | `Terminal` | 查询单个终端快照（支持 `t7`、`name`、`machine/t7`）。 |
| `terminal.kill` | `terminal`, `caller?` | `Terminal` | 终止程序（SIGHUP → SIGTERM → SIGKILL 逐级升级），返回观测到的最终状态。 |
| `terminal.rm` | `terminal`, `caller?` | `RemoveResult` | 删除已结束（`finished`）的终端记录；运行中返回 `live`。 |
| `terminal.keep` | `terminal`, `keep` | `Terminal` | 开启/关闭异常丢失后的就地恢复（优先 OSC 7577 恢复命令，否则起新 shell）。 |
| `terminal.label` | `terminal`, `labels` | `Terminal` | 设置或移除自由 `key=value` 标签（空字符串删除 key）。客户端用其读写 `herdr.seen` 与 `herdr.pinned`。 |

#### 3. 终端交互、读取、挂载与文件投递（10 个）

| 方法名 | 参数 | 返回类型 | 说明与要点 |
| --- | --- | --- | --- |
| `terminal.attach` `[Framed 必需]` | `terminal`, `cols`, `rows`, `observe?`, `resize_notifications?`, `history?`, `display?`, `resumed?`, `caller?` | `AttachResult` | 打开实时 PTY 双向流，返回独立 `channel`、`terminal` 及协商结果 `resize_notifications` / `automatic_input`。 |
| `terminal.read` | `terminal`, `lines?`, `caller?` | `ReadResult` | 读取纯文本屏幕及 `lines` 行历史；全屏 TUI 在非 `working`/`blocked`/`error` 时自动滚屏拼接（`how: "stitched"`）。 |
| `terminal.send` | `terminal`, `text`, `force?`, `if?`, `wait?`, `timeout?`, `caller?` | `SendResult` | 粘贴文本并回车；会避让人类未发完的输入草稿（默认最长等 60s，`notes_quiet` 3s）；若处于 `blocked` 默认拒绝除非 `force: true`。支持 `$/cancelRequest` 取消等待期。 |
| `terminal.keys` | `terminal`, `keys`, `caller?` | `KeysResult` | 按当前终端键盘模式（含 kitty keyboard / modifyOtherKeys）编码并发送命名按键（`enter`, `esc`, `ctrl+c`, `up` 等）。 |
| `terminal.interrupt` | `terminal`, `timeout?` | `InterruptResult` | 发送停止键（报过 OSC 7501 发 `esc`，否则发 `ctrl+c`），观测结果（`stopped` / `exited` / `still_working` / `unknown`），绝不升级强杀。 |
| `terminal.wait` | `terminal?`, `children?`, `output?`, `timeout?`, `caller?` | `WaitResult` | 等待程序停止 `working` / 退出 / 输出匹配文本 / 子 Agent 状态变更（默认 180s check-in）。 |
| `terminal.put` | `terminal`, `name`, `data` | `PutResult` | 将 Base64 文件（原始 ≤ 8 MiB）写入终端专属暂存目录（如粘贴截图），随终端删除自动清理。 |
| `terminal.put_begin` `[Framed 必需]` | `terminal`, `name`, `bytes`, `transfer` | `PutBeginResult` | 分片上传握手（`transfer` 为 16-64 位十六进制句柄，单机最多 16 路并发，需 `put_chunks` 特性）。 |
| `terminal.put_chunk` `[Framed 必需]` | `transfer`, `offset`, `data` | `PutPieceResult` | 顺序写入分片（单片 ≤ 1 MiB 原始字节，必须严格接续 `offset`）。 |
| `terminal.put_finish` / `terminal.put_abort` `[Framed 必需]` | `transfer` | `PutResult` / `Empty` | 原子落盘发布文件，或中止并清理临时分片（连接断开时服务端自动清理）。 |

#### 4. 无终端远端命令执行与文件操作（4 个）

| 方法名 | 参数 | 返回类型 | 说明与要点 |
| --- | --- | --- | --- |
| `machine.exec` | `argv?`, `line?`, `on?`, `cwd?`, `env?`, `timeout?`, `input?` | `ExecResult` | 不建终端执行一次性命令（默认超时 60s、上限 600s，并发上限 16；stdin/stdout ≤ 8 MiB，stderr ≤ 1 MiB，均 Base64）。调用方断开或发 `$/cancelRequest` 时立即终止整个进程组。 |
| `file.read` | `path`, `on?`, `cwd?`, `offset?`, `limit?` | `FileReadResult` | 读取文本文件行片段（单次上限 8 MiB，目标文件上限 64 MiB，拒绝二进制与管道）。 |
| `file.write` | `path`, `data`, `on?`, `cwd?` | `FileResult` | 原子替换写文件（Base64，≤ 8 MiB，自动建父目录，保留原权限并跟随软链）。 |
| `file.edit` | `path`, `edits`, `on?`, `cwd?` | `FileResult` | 原子多段精确查找替换（每段 `old` 须唯一匹配且不重叠，全成功或全回滚）。 |

#### 5. 文档存储、实时事件与多机管理（8 个）

| 方法名 | 参数 | 返回类型 | 说明与要点 |
| --- | --- | --- | --- |
| `doc.get` | `name`, `on?` | `DocGetResult` | 读取不透明 JSON 文档与 `version`（未写过返回 `{value: null, version: 0}`）；纯 API 无 CLI 命令。 |
| `doc.set` | `name`, `value`, `version`, `on?` | `DocSetResult` | 乐观锁 CAS 写入（序列化后 ≤ 1 MiB），版本不匹配返回 `conflict`；写入 `null` 删除值但保留版本号防回滚；写入成功原子持久化到 `docs.json` 并派发 `doc` 事件。 |
| `events.subscribe` | `terminal?`, `children_of?`, `labels?`, `docs?` | `SubscribeResult` | 返回初始 `seq`、匹配 `terminals` 快照与（Framed 模式下）独立事件流 `channel`；Plain 模式下该连接随后只推送通知。 |
| `machine.add` | `target?` / `via?`, `name?`, `session?`, `temporary?` | `Machine` | 通过 SSH 或自定义 `--via` 命令连接远端 Core，校验握手并持久化至 `machines.json` 后后台保活。 |
| `machine.list` | *(空)* | `MachineListResult` | 列出本 Core 添加的所有远端机器配置及实时连接状态 `MachineView`。 |
| `machine.connect` | `machine` | `MachineView` | 立即触发一次重连拨号（用于解决 `needs_login` 退避等待）并返回当前状态。 |
| `machine.rename` | `machine`, `new_name` | `Machine` | 修改本 Core 对该机器的本地别名，并向事件订阅者以 `removed` + `created` 同步改名后的镜像终端。 |
| `machine.rm` | `machine` | `RemoveResult` | 移除本 Core 的机器连接并清理镜像（不影响远端正在运行的终端）。 |

> **内部保留通知（不在 36 个公开 OpenRPC 方法表中，但存在于线协议中）**：
> - `$/cancelRequest`（`{"id": <req_id>}`）：客户端/Peer 发给 Core，取消正在执行的 `machine.exec`、`terminal.put` 或处于草稿等待期的 `terminal.send`（[`src/server.rs#L387-L392`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/server.rs#L387-L392)）。
> - `$/orphaned` 与 `notes`：仅限 Core-to-Core Peer 链路内部使用的父子级联终止与笔记投递（[`src/remote.rs#L633-L648, L774-L806`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote.rs#L633-L648)）。

### 3.3 核心领域数据模型细节

1. **`Terminal` 公开模型**（[`src/terminals.rs#L13-L144, L424-L476`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/terminals.rs#L13-L144)）：
   - **地址与命名规则**（[`src/addr.rs#L6-L15`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/addr.rs#L6-L15), [`src/terminals.rs#L170-L209`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/terminals.rs#L170-L209)）：
     - `address` 永远采用 `t` + 首数字 `1-9` + Base-30 字符集（`0123456789bcdfghjkmnpqrstvwxyz`，无元音无 `l`）单调递增生成（`t1`..`t9`, `t10`..`t9z`, `t100`...），永不复用；跨机表示为 `<machine>/<address>`。
     - `name` / 机器名 / Session 名 / Document 名共用同一规则：1–32 字符，仅允许小写字母、数字、`-`、`_`、`.`，以字母或数字开头，且不能撞形 `t<id>`。
   - **生命周期字段**：
     - `state`：`"live"` | `"finished"`
     - `reason`：`null` | `"exited"` | `"killed"` | `"server_stop"` | `"host_shutdown"` | `"holder_lost"` | `"stopped_by_restart"` | `"signaled"`（仅 `keep` 终端等待重启期间）| `"spawn_pending"`（初次 spawn 超时仍被 holder 占坑）
     - `screen`：`"exact"` | `"inexact"`（Core 崩溃恢复后历史可能缺失）
     - `cols` / `rows`、`pid`、`exit_code`、`signal`、`created_ms`、`finished_ms`、`cwd`、`argv`、`identity`（默认 `TERM_PROGRAM=ghostty` + bundled version）、`title`、`keep`、`rm`、`parent`、`notify`、`die_with_parent`、`template`、`first_message`、`submit`/`stop`/`paste_gap_ms`、`labels`
   - **状态与前台进程字段**：
     - `status: Status | null`（OSC 7501 根记录）、`status_ms: u64 | null`（根 `state` 词最近变更的 epoch ms）、`records: Map<string, Status>`（带 `id` 的多任务子记录）、`reported: bool`（是否曾发送过 7501）、`turn: u64`（每次根记录离开 `working` 时 +1）
     - `foreground: {pid, name, argv, cwd} | null`（约每 500ms 采样一次当前前台进程组 leader 及其 OS 实时工作目录；[`src/foreground.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/foreground.rs)）
   - **保留策略**：已结束终端默认保留 **24 小时**且每机最多 **500 条**（若仍有活跃父终端未查看其消息则暂不淘汰；[`src/terminals.rs#L9-L10, L391-L421`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/terminals.rs#L391-L421)）。
2. **与官方桌面端 `herdr-app` 共享的客户端层协议约定**：
   - **布局文档 `doc` `"herdr-app"`**（[`herdr-app/src/mirror.rs#L9-L42, L320-L343`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/mirror.rs#L9-L42)）：每台机器在自身 `herdr-core` 的 `"herdr-app"` 文档中存储 `{ "spaces": [ { "id", "name", "folder", "tabs": [ { "id", "name", "root": <NodeTree>, ... } ], ... } ] }`。**重要前向兼容要求**：`SharedSpace` 与 `SharedTab` 均使用 `#[serde(flatten)] rest` 保留未知字段（如桌面端新增的 `color`、`floating`），`anywhere` 若写回该文档**必须原样透传未知字段**，防止覆盖破坏桌面端扩展属性！同时，聚焦态、缩放、未读本地视角等设备私有视图绝不写入共享文档。
   - **跨客户端共享标签**（[`herdr-app/docs/labels.md`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/docs/labels.md)）：
     - `herdr.seen=<turn>`：用户最近查看过的 `turn` 编号。新建终端写入 `herdr.seen=0`；真正展示在前景屏幕时仅向上抬升至当前 `turn`（标记未读是唯一向下写 `turn - 1` 的操作）；无该标签时不得视作 `0`，应回退客户端本地已读逻辑。
     - `herdr.pinned=1`：非空即置顶；写 `herdr.pinned=` 取消置顶。

### 3.4 错误模型

所有 RPC 错误遵循标准 JSON-RPC 2.0 包装，并以 `data.kind` 作为程序判定的稳定枚举键，`data.hint` 作为可操作建议（[`src/rpc.rs#L6-L71`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/rpc.rs#L6-L71)）：

```json
{
  "jsonrpc": "2.0",
  "id": 1,
  "error": {
    "code": -32000,
    "message": "no terminal \"t9\"",
    "data": { "kind": "not_found", "hint": "see `hc ls --all`" }
  }
}
```

- **协议级错误码**：`-32700` (`parse_error`)、`-32600` (`invalid_request`)、`-32601` (`unknown_method`)、`-32602` (`invalid_params`)、`-32603` (`internal`)。
- **应用级错误码统一为 `-32000`**，按 `data.kind` 区分（OpenRPC 声明 26 种 + 源码额外产生 9 种运行时/CLI 错误）：
  - **连接与版本**：`unsupported_generation`、`needs_framed`、`unavailable`、`unreachable`、`needs_login`、`needs_update`、`hc_missing`、`incompatible`、`install_failed`
  - **终端与状态**：`not_found`、`finished`、`live`、`blocked`、`status_mismatch`、`name_taken`、`spawn_failed`、`invalid_template`、`needs_target`、`cancelled`
  - **文档/文件/机器/权限**：`conflict`（`doc.set` CAS 版本冲突）、`machine_unknown`、`already_added`、`edit_failed`、`not_text`、`io`、`config`、`refused`（如终端自我 attach）、`denied`（Peer 越权回调）、`busy`、`usage`
- **稳定 CLI 退出码映射**（`RpcError::exit_code`，[`src/rpc.rs#L54-L70`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/rpc.rs#L54-L70)）：`usage=2`, `not_found=3`, `machine_unknown=4`, `unavailable=5`, `invalid_params=6`, `needs_target=7`, `config=8`, `blocked=9`, `status_mismatch=10`, `finished=11`, `cancelled=130`, 其余 `1`。

### 3.5 版本协商与兼容性策略

1. **只增不减契约（Additive-Only Compatibility）**：
   - `herdr-core` 在仓库中锁定上一次发布快照 [`schema/released.openrpc.json`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/released.openrpc.json)，CI 集成测试 [`tests/compat.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/tests/compat.rs) 严格拦截任何破坏性变更：删除方法/参数/返回字段、新增必填参数、收窄输入类型或枚举、扩宽输出类型或使原必填输出字段变可选。
   - 真正的破坏性演进必须显式递增 `GENERATION`（当前为 `1`），旧 Core 收到不匹配的 `hello.generation` 时立即返回 `unsupported_generation`（[`src/api.rs#L194-L201`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api.rs#L194-L201)）。
2. **三层运行时能力协商**（参考官方桌面端 [`herdr-app/src/hc.rs#L236-L297`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/hc.rs#L236-L297)）：
   - **第一层（Generation）**：校验 `hello.generation === 1`（`> 1` 提示升级移动端 App；`< 1` 提示升级远端 `herdr-core`）。
   - **第二层（Methods / Min Version）**：检查 `hello.methods` 包含客户端必需的方法集合（如 `terminal.run`, `terminal.list`, `terminal.kill`, `terminal.label`, `terminal.attach`, `terminal.keep`, `doc.get`, `doc.set`, `events.subscribe`），并结合 `hello.version` 做最低语义化版本兜底。
   - **第三层（Features 细粒度特性探测）**：当前 `herdr-core 0.1.22` 在 `hello.features` 中通告 **9 项特性**（[`src/api.rs#L17-L27`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api.rs#L17-L27)）：
     `framed`、`attach`、`events`、`status`、`shell`、`resize_notifications`、`automatic_input`、`restart_environment`、`put_chunks`。
     客户端必须按特性位渐进降级（例如仅当 `hello.features` 与 `AttachResult.automatic_input` 双双确认时才发送 Frame Kind 6，否则老版本 Core 会静默忽略未知帧导致输入丢失！[`schema/README.md#L80-L85`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/README.md#L80-L85)）。

---

## 四、线协议：控制面/数据面复用、PTY 双向流与实时事件订阅

### 4.1 连接模式切换与二进制帧格式

所有连接（无论本地 socket/pipe 还是远端 `hc connect`）均从 **Plain Mode** 开始，每行一条 UTF-8 JSON-RPC 2.0 消息（`\n` 分隔）。发送：

```json
{"jsonrpc":"2.0","id":0,"method":"hello","params":{"framed":true,"generation":1}}
```

收到成功的 Plain JSON 响应行之后，**下一字节起双方立即切换为 Framed Mode**（[`src/server.rs#L244-L255`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/server.rs#L244-L255), [`src/wire.rs#L1-L63`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/wire.rs#L1-L63)）：

```text
+-------------------+---------+-------------------+--------------------+
| channel (4 bytes) | kind(1) | length (4 bytes)  | payload (length B) |
|     u32 LE        |   u8    |      u32 LE       |  <= 16 MiB (1<<24) |
+-------------------+---------+-------------------+--------------------+
```

| `kind` | 名称 | 方向 | 载荷语义 |
| --- | --- | --- | --- |
| `0` | `DATA` | 双向 | Channel `0`：单条完整 JSON-RPC 消息（无需换行）；非 0 Channel：PTY 原始字节流或 NDJSON 事件流分片 |
| `1` | `CREDIT` | 接收方 → 发送方 | `u32 LE`：接收方已消费字节数，补充该 Channel 的发送信用窗口 |
| `2` | `CLOSE` | 双向 | 结束该 Channel。Core → 客户端携带 JSON 原因（如 `{"reason":"exited","exit_code":0,"signal":null}`）；客户端 → Core 发空载荷主动 detach，Core 回空 `CLOSE` |
| `3` | `RESIZE` | 双向 | `u16 LE cols` + `u16 LE rows`（4 字节）。普通 Viewer → Core 请求改变 PTY 尺寸；Core → 启用 `resize_notifications` 的 Observer 通告新网格尺寸 |
| `4` | `FOCUS` | 客户端 → Core | 1 字节：`1` 获得焦点（同时触发活跃仲裁与 `DEC 1004` `\x1b[I` 转发），`0` 失去焦点（仅在程序开启 `DEC 1004` 时转发 `\x1b[O`） |
| `5` | `FACTS` | 客户端 → Core | JSON 序列化的 `Display`（`fg`, `bg`, `cursor` 为 `#rrggbb`，`cell` 为 `[w, h]` 像素），用于代答程序颜色/像素查询并在 `DEC 2031` 开启时推送明暗主题变更 |
| `6` | `AUTOMATIC_INPUT` | 客户端 → Core | 终端仿真器自动产生的应答字节（如 mode 2048 尺寸报告、Kitty 图像应答、XTGETTCAP 应答）；透传给 PTY，但**不抢占尺寸/显示所有权、不重置人类静默期** |

### 4.2 控制面与数据面的单连接复用与背压流控

`herdr-core` 在 [`src/wire.rs#L167-L342`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/wire.rs#L167-L342) 实现了一套高度适合弱网/移动端的单连接多路复用调度器：

1. **严格控制面优先**：`Outbox::next_frame` 每次永远优先排空 `control` 队列（Channel 0 RPC 响应与立即 `CLOSE` 帧），再服务数据流 Channel，确保高吞吐日志输出绝不会阻塞点击/列表/输入等控制 RPC。
2. **Channel 0 并发执行**：`read_frames` 为每个 Channel 0 RPC 请求 `tokio::spawn` 独立任务（仅 `terminal.put_abort` 内联保序），`terminal.wait`、`terminal.kill`、`machine.exec` 等慢调用互不阻塞（[`src/server.rs#L377-L424`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/server.rs#L377-L424)）。
3. **流间公平轮询（Round-Robin）与每通道独立信用窗口**：
   - 每个数据流（`terminal.attach` 或 `events.subscribe`）打开时获得初始信用 **`WINDOW = 256 KiB`**，单帧最大切片 **`CHUNK = 16 KiB`**；多条流按 Channel ID 轮询交替发帧，防止单条刷屏终端饿死其他终端或事件流。
   - **客户端必须及时回送 `CREDIT`**：每消费一块 `DATA` 就回送对应字节数的 `CREDIT`（包括 `events.subscribe` 通道！注意 `herdr-app` 在订阅后立即预授 `1 MiB` 并在每次消费后归还，[`herdr-app/src/hc.rs#L524`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/hc.rs#L524)）。
   - **慢消费者自愈阈值（`MAX_PENDING = 4 MiB`）**：
     - 对 PTY Attach 流：若单流积压超 4 MiB，Core 自动丢弃积压字节并生成一次全新的 **`first_paint(history=0)` 全屏重绘**（带 `0x18 CAN` 复位未完转义序列）替代积压，**绝不断开整条连接**（[`src/viewers.rs#L207-L224`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/viewers.rs#L207-L224)）。
     - 对 Events 流：若积压超 4 MiB，`data_lines` 截断至行边界并发送一条 `missed` 全量快照替换积压（[`src/wire.rs#L288-L297`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/wire.rs#L288-L297), [`src/events.rs#L220-L227`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/events.rs#L220-L227)）。
   - **控制面溢出熔断（`MAX_CONTROL = 64 MiB`）**：若客户端完全停止读取导致控制面待发队列超 64 MiB，服务端主动断开该连接（[`src/wire.rs#L30, L181-L191`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/wire.rs#L181-L191)）。
4. **首帧保序（`open_paused` → `resume`）**：`terminal.attach` 会先以暂停态注册通道并排入首屏 `RESIZE` + `first_paint`，直到 Channel 0 发出 `terminal.attach` 的 RPC 响应后才调用 `out.resume(channel)`，保证客户端一定先拿到 `channel` 编号再收到流数据帧（即便跨机中继也如此；[`src/server.rs#L400-L405`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/server.rs#L400-L405), [`src/wire.rs#L217-L227`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/wire.rs#L217-L227)）。

### 4.3 `terminal.attach` PTY 双向流深度细节

1. **首屏渲染 `first_paint` 字节结构**（[`src/viewers.rs#L497-L519`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/viewers.rs#L497-L519), [`crates/ghostty-vt/src/lib.rs#L707-L753`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/ghostty-vt/src/lib.rs#L707-L753)）：
   - 前导 `0x18`（CAN）：强制中断客户端仿真器可能残留的半截转义序列；
   - 软复位 `CSI !p` + 关闭所有鼠标/焦点/粘贴/同步输出(`2026`)/Kitty 键盘模式 + 清屏；
   - 若请求 `history > 0`（如 `herdr-app` 默认 `2000`）且主屏有滚动历史，输出带样式的 VT 历史行并推入客户端 scrollback（即使当前处于备用屏 `1049h`，也会在临时快照切回主屏补发主屏与历史，再切回 `1049h` 重绘备用屏）；
   - 当前活跃屏完整 VT 状态（含光标、样式、超链接、滚动区、模式，剔除 `2026h` 防冻屏）+ `OSC 2` 窗口标题；
   - `CSI ?9001h` 或 `CSI ?9001l`（透传 Windows ConPTY 的 win32-input-mode 需求，Core 不编码按键，由支持的客户端自行编码，[`schema/README.md#L66-L71`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/README.md#L66-L71)）；
   - 所有当前 OSC 7501 根/子记录的重新编码重放；
   - `continuation`：若挂接瞬间程序正输出半个多字节 UTF-8 字符（如中文）或半截转义序列，补发未完状态字节，无缝衔接后续实时输出（若未完序列超过 64 KiB 追踪上限，进入 `recovering` 模式，待回归 ground 状态时自动补发一次干净重绘）。
2. **服务端查询代理与 Kitty 图像保序**（[`src/relay.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/relay.rs)）：
   - `Core` 为每个终端维护一个 `libghostty-vt` 实例（默认每终端 5 MiB scrollback，[`src/config.rs#L28-L29, L73-L75`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/config.rs#L28-L29)）。
   - **已代答查询剥离**：程序发出的 `DA1` (`CSI c`)、`DA2` (`CSI >c`)、`CPR` (`CSI 6n`)、`XTVERSION` (`CSI >q`)、`OSC 10/11/12;?`、`CSI 16t/18t`、`DEC 996n`（明暗查询）、`OSC 7501;?` 均由 `Core` 利用当前活跃 Viewer 的 `Display` 事实直接代答，并从发给 Viewer 的流中剥离，避免多 Viewer 重复应答污染 PTY。
   - **未代答查询透传**：`XTGETTCAP`、`DEC 2048`（in-band resize 报告）、Kitty Graphics APC (`ESC _ G ... ESC \`) 透传给 Viewer；其中针对 Kitty 图像查询后的 `DA1`，Core 会挂起 `DA1` 最多 `100 ms`（`HC_IMAGE_ANSWER_MS`）等待 Viewer 返回图像应答，再按序送入 PTY。
3. **多 Viewer 尺寸仲裁与移动端关键规避点**（[`src/viewers.rs#L289-L417`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/viewers.rs#L289-L417)）：
   - **规则**：最近一次**活跃（active）的非 observe Viewer** 决定 PTY 的 `(cols, rows)` 与 `Display` 事实；无任何输入型 Viewer 时回落至 `headless` 尺寸（默认 `200×120`）。
   - 触发活跃的操作：普通 `terminal.attach`（除非传 `resumed: true`）、发送 `DATA`、发送 `RESIZE`、发送 `FOCUS(1)`。
   - **对移动端的核心意义**：
     - **预览 / 卡片只读观摩**：务必传 `observe: true` + `resize_notifications: true`（按协商结果），既绝不把桌面端大终端压窄成手机宽度，又能准确在每次 `RESIZE` 帧后按新网格同步重绘；
     - **弱网/后台重连**：恢复已有挂接时务必传 `resumed: true`（且 `history: 0`），避免后台重连默默抢走桌面端或其他设备的 PTY 尺寸所有权；
     - **终端仿真器自动回复**：在收到 `hello.features` 含 `"automatic_input"` 且 `AttachResult.automatic_input == true` 时，务必把仿真器自动回包通过 `AUTOMATIC_INPUT`（kind 6）发送，避免仅浏览就意外夺取尺寸或打断人类输入静默窗口。

### 4.4 `events.subscribe` 实时状态事件流

调用 `events.subscribe` 后，先返回初始快照 `{seq, terminals, channel}`，随后持续推送无 `id` 的 JSON-RPC 2.0 通知（Framed 模式下以 NDJSON 写入指定 `channel` 的 `DATA` 帧，需按字节回送 `CREDIT`，单帧边界**可能落在 JSON 行中间**，客户端必须按 `\n` 做行缓冲拼接；[`herdr-app/src/hc.rs#L43-L157`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/hc.rs#L43-L157)）：

- **三种通知方法**（[`schema/README.md#L115-L180`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/README.md#L115-L180), [`src/events.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/events.rs)）：
  1. `event`：`{"jsonrpc":"2.0","method":"event","params":{"seq":42,"type":"<type>","terminal":"t7","data":{...}}}`（`doc` 事件无 `terminal`，来自远端机器时带 `"machine": "rohan"`）。
  2. `heartbeat`：`{"jsonrpc":"2.0","method":"heartbeat","params":{"seq":42}}`——每 **15 秒**发送一次（`HC_HEARTBEAT_MS` 可调，Framed 模式仅当队列为空时注入），可用于移动端检测假死 SSH 连接！
  3. `missed`：`{"jsonrpc":"2.0","method":"missed","params":{"seq":57,"terminals":[...]}}`——当订阅者落后超阈值（Framed `4 MiB` / Plain `1024` 条）或远端机器事件流重连/重建时发送；客户端须丢弃所有 `seq <= snapshot.seq` 的旧事件、用 `terminals` 替换快照，并重新 `doc.get` 拉取关注文档（快照不含文档内容）。
- **全部 13 种 `event.type` 完整清单**（核实自源码所有 `emit`/`emit_from`/`deliver`/`doc_event` 调用点与 [`schema/README.md#L129-L143, L200`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/README.md#L129-L143)）：

| `type` | `data` 载荷结构 | 客户端状态合并规则 |
| --- | --- | --- |
| `created` | 完整 `Terminal` 对象 | 新增（若地址已存在则替换，例如远端重连差量同步） |
| `lost` | `{reason, exit_code, signal, finished_ms: null}` | `keep` 终端维持 `state: "live"`，置 `pid: null`、清除 `foreground`，等待 `restarted` 后再重连流 |
| `restarted` | 完整 `Terminal` 对象 | 替换整条记录；客户端可重新 `terminal.attach` 到恢复后的新进程 |
| `keep` | `{keep: bool}` | 更新 `keep` 标记 |
| `finished` | `{reason, exit_code, signal, finished_ms}` | 置 `state: "finished"`、更新结束字段、清除 `foreground`（紧邻前一条 `status` 事件已清状态） |
| `removed` | `{}` | 从快照列表删除该终端 |
| `status` | `{status, records, reported, status_ms}` | 替换存在字段（兼容旧 Core 省略 `status_ms` 时保留客户端上次已知时间戳） |
| `turn` | `{turn, state}` | 更新 `turn`（回合结束时总是先到 `status` 再到 `turn`，客户端应以 `turn` 事件触发已读/未读判定） |
| `title` | `{title}` | 更新 `title` |
| `labels` | `{labels, record?}` | 替换整张 `labels` 映射；若带 label 过滤器且新匹配则附完整 `record` |
| `size` | `{cols, rows}` | 更新终端宽高 |
| `foreground` | `{pid, name, argv, cwd}` 或 `null` | 更新当前前台进程与实时 `cwd`（约 2 Hz 采样；注：`api.rs` OpenRPC 方法描述遗漏列举此项，但 `schema/README.md` 与 `src/foreground.rs#L207` 明确发出） |
| `doc` | `{name, version}`（无 `terminal`，远端带 `machine`） | 仅通知版本变更不含正文；客户端按需调用 `doc.get` 拉取新版本 |

- **过滤规则**（[`src/events.rs#L22-L75`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/events.rs#L22-L75)）：
  - 全空参数 `{}` 订阅所有终端事件 + 所有文档事件；
  - 仅传 `docs: ["herdr-app"]`（支持尾部 `*` 前缀匹配）时只收文档事件、初始快照 `terminals` 为空；
  - 仅传终端过滤（`terminal`/`children_of`/`labels`）时不收文档事件；同时指定终端与 `docs` 则两者兼收。
  - 注意：`seq` 在每次 `herdr-core` 进程重启时归零，断线重连必须重新订阅并采用新快照。

### 4.5 OSC 7501 Program Status Protocol 与 OSC 7577 Resume Protocol

#### OSC 7501（Program Status Protocol）

由 Ghostty / `libghostty-vt` 原生解析，是 `herdr-core` 判定 Agent 状态的**唯一数据源**（[`src/status.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/status.rs), [`crates/ghostty-vt/src/lib.rs#L286-L346`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/ghostty-vt/src/lib.rs#L286-L346), [`crates/ghostty-vt/src/tests.rs#L204-L224`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/ghostty-vt/src/tests.rs#L204-L224)）：

- **线格式**：`ESC ] 7501 ; <key>=<value>:<key>=<value>... (ST 或 BEL)`（其中 `ST = ESC \`, `BEL = 0x07`）。
- **能力探测**：程序发送 `ESC ] 7501 ; ? ST`，`libghostty-vt` 由 Core 代答 `ESC ] 7501 ; ?:states=... ST`（并从 Viewer 流中剥离）。
- **字段枚举与载荷格式**：
  - `state`（必填，6 种合法值，非法值直接忽略）：
    - `idle`：空闲待命
    - `working`：正在执行任务
    - `done`：刚完成一轮工作
    - `blocked`：阻塞等待人工介入
    - `error`：发生错误停摆
    - `clear`：清除状态（无 `id` 时清空根状态与全部 `records`；带 `id` 时清除该 `id` 及所有 `<id>/*` 子记录）
  - `kind`（仅 `blocked` 时有效，3 种枚举）：`permission`（权限审批）、`question`（提问）、`auth`（鉴权/登录）
  - `progress`（可选，`working` 或 `blocked` 时有效）：整数 `0..=100`
  - `id`（可选，默认空字符串表示根记录）：分层子任务标识（如 `a/b`），存入 `Terminal.records`，单终端上限 **256 条**记录（`MAX_RECORDS = 256`）
  - `app`（可选）：纯文本程序标识（如 `claude-code`）
  - `title`、`msg`（可选）：在线传输时为 **Standard Base64 编码的 UTF-8**；经 `libghostty-vt` 解码后在 OpenRPC JSON 中以明文字符串暴露
- **核心衍生语义**：
  - **`turn` 计数器**：仅当**根记录**从 `working` 离开为任何其他态（`done`/`idle`/`blocked`/`error`/`clear`/进程退出）时 `+1`；子记录变化不递增 `turn`。
  - **`status_ms` 时间戳**：仅当根记录的 `state` 词发生变化（或退出清空）时刷新，重复上报同一 `state` 或子记录更新不刷新。
  - **回到根交互式 Shell 自动清状态**：在 Unix 上当 Agent 退出回到终端的根交互式 shell（bash/zsh/fish）前台时，`herdr-core` 自动清除残留的 7501 状态（[`src/SKILL.md#L247-L250`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/SKILL.md#L247-L250)）。

#### OSC 7577（受鉴权恢复命令协议，供 `keep` 终端恢复使用）

`herdr-core` 还内置了用于 `keep: true` 终端灾备恢复的私有协议 **OSC 7577**（[`src/resume/protocol.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/resume/protocol.rs)）：程序可向终端输出 `ESC ] 7577 ; pid=...:time=...:argv=<b64,...>[:cwd=<b64>]:mac=<sha256> ST`（带每个终端独享随机 token 的 SHA-256 校验及 ±60s 时间窗防重放），在主机重启/holder 丢失后用该命令替代默认 shell 恢复会话。对客户端透明，客户端只需正确处理 `lost` → `restarted` 事件并在 `restarted` 后重新 `terminal.attach`。

---

## 五、多机聚合、通知机制与对 `anywhere` 移动端的约束与利好

### 5.1 `herdr-core` 的 `hc machine` 多机模型运作机制

1. **连接维持**：每个 `herdr-core` 在 `machines.json` 中记录其添加的机器。后台任务 `remote::supervise` 为每台机器维持**一条长驻 Framed SSH 管道**（执行前述 `herdr-core connect`），断线按 `250ms` 指数退避至 `30s` 自动重连；若 SSH 鉴权失败标记为 `needs_login` 并切慢退避 **`2min → 5min → 10min`**（防触发 fail2ban / CrowdSec；[`src/remote.rs#L280-L343`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote.rs#L280-L343)）。
2. **心跳静默超时与流自动续接**：链路通过 `wire::Heard` 监控任意入站字节；若超过 `machine_timeout (默认 30s) + heartbeat_every (默认 15s) = 45s` 无任何字节，主动拆链重拨（[`src/remote.rs#L387-L405`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote.rs#L387-L405)）。断链期间，已挂接的远端 Viewer 通道不会被关闭，而是收到一条带 `CAN` 前缀的 `[line to <machine> lost; reconnecting...]` 提示，链路恢复后自动带 `resumed: true, history: 0` 在同一本地通道上无感重挂（[`src/remote/viewers.rs#L24-L107`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote/viewers.rs#L24-L107)）。
3. **关键不对称路由（`Peer` vs 普通客户端）与单跳防环**：
   - Core A 拨号 Core B 时，在 `hello` 中携带 `"core": A.info`。Core B 识别其为 **`Peer`**（`is_peer == true`，即 `from_afar == true`），因此对 Core A 的 `terminal.list`、`events.subscribe`（`here_only: true`）和 `doc` 事件**仅返回 Core B 本机资源**，绝不再展开 Core B 挂载的 Core C，彻底杜绝环路（[`src/api.rs#L279, L534, L589`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api.rs#L534-L536), [`src/events.rs#L33-L36, L123, L212`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/events.rs#L33-L36)）。
   - **反之**，普通客户端（如 `herdr-app` 或 `anywhere`）在 `hello` 中**不传 `core`**，`is_peer == false`：连接 Core A 时，会同时收到 Core A 本机终端 **以及** Core A 镜像的所有一级远端机器终端（`B/t7`）和远端 `doc` 事件（带 `machine: "B"`），且所有带 `B/t7` 或 `on: "B"` 的 RPC（含 `terminal.attach`、`doc.get/set`）都会由 Core A 透明中继到 Core B。
4. **已知协议缺口（无 `machine` 状态变更推送事件）**：`events.subscribe` **不会**推送 `MachineView.state`（`connecting`/`connected`/`needs_login`/`needs_update`/`unreachable`）变化事件。官方桌面端 `herdr-app` 需通过周期或触发式调用 `machine.list` 刷新子机器在线态（[`herdr-app/src/window.rs#L845`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/window.rs#L845)）。

### 5.2 通知与提醒机制分层

在 Herdr 2 体系中，**"通知"严格分为两套完全不同的机制**，切勿混淆：

1. **Agent-to-Agent 父子笔记（`herdr-core` 内建，`src/notes.rs`）**：
   - 当子终端 `notify: true`（默认开启，除非 `--no-notify`）且进入 `blocked`、`error` 或退出，而父 Agent 尚未看过该消息时，`herdr-core` 等待父终端空闲并避开人类草稿后，直接向父终端的 PTY 粘贴 `<hc>t1 reviewer is blocked (permission). See: hc read t1</hc>` 并回车（跨机子终端通过 Peer 反向 `notes` 通知投递，离线时暂存 `peers.json` 的 `outbox`）。
   - 这是给**父 Agent 看的终端输入**，不是给人看的移动推送。
2. **面向人类的客户端提醒与已读同步（客户端层，`herdr-app/src/model.rs` + `docs/labels.md`）**：
   - `herdr-core` **没有**独立 `Notification` 实体或推送接口；客户端通过订阅 `events.subscribe` 获取实时 `status` / `turn` / `labels` 事件自行触发本地通知（震动/声音/系统通知栏）。
   - **官方提醒触发判定规则**（[`herdr-app/src/model.rs#L551-L573`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/model.rs#L551-L573)）：
     - 子 Agent（`parent != null`）或不属于任何 `Space` 的终端不向人类弹提醒（子 Agent 汇报给父 Agent）；
     - 任一状态首次进入 `blocked` 或 `error` → **总是触发 `Alert::Blocked`**（即使人正看着）；
     - 从 `working`/`blocked`/`error` 转为 `done`/`idle`（非空且非忙）且**用户当前未在前台注视该终端** → **触发 `Alert::Done`**。
   - **UI 展示态归并规则**（[`herdr-app/docs/labels.md#L20-L28`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/docs/labels.md#L20-L28), [`herdr-app/src/model.rs#L597-L606`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/model.rs#L597-L606)）：
     1. `blocked` / `error` → **Needs You（`blocked`）**
     2. `working` → **Working（`working`）**
     3. 其他（`done` / `idle` 等）：若 `turn > herdr.seen`（无标签则用本地未读）→ **Done（未读完成）**；否则 → **Idle**。
   - **跨端消红点**：在手机 `anywhere` 打开某个已完成的 Agent 页面并真正在前台可见时，调用 `terminal.label` 写入 `herdr.seen=<turn>`，桌面 `herdr-app` 毫秒级收到 `labels` 事件同步消除 "Done" 徽标；反之亦然。

### 5.3 移动端多机拓扑决策对比：独立直连 vs 复用主控机聚合

| 比较维度 | 方案 A：移动端独立直连各目标机（Direct Fan-out，**推荐默认**） | 方案 B：经由某台主控机（Hub）复用 `hc machine` 聚合（**可选兼容**） |
| --- | --- | --- |
| **SSH ProxyJump 与 OpenSSH CA 证书适配** | **完美匹配**：跳板链与短期 CA 证书（`*-cert.pub` + 私钥）仅存于手机安全存储，目标机之间无需互信或部署 SSH 私钥 | **严重受限**：主控机必须持有访问所有下游机的有效 SSH 凭据/CA 证书，且短期 CA 证书过期需登主控机续签或跑 `hc machine login` |
| **可用性与单点故障（SPOF）** | **无单点**：手机直连每台目标机，任意一台离线互不影响 | **存在单点**：主控机休眠/断网则所有下游机全部失联 |
| **连接开销与时延** | 每目标机仅 **1 条 SSH `exec` 通道**复用全部 RPC + 事件 + 多路 PTY 流，最低一跳延迟，且支持直连分片上传 `put_chunks` | 手机→跳板→主控机→目标机双层 SSH 嵌套；跨跳 `terminal.put` 退化为整包发送（[`src/remote/put.rs#L34`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote/put.rs#L34)） |
| **机器在线状态感知** | **实时精准**：App 直接掌握每台目标机的 TCP/SSH 连接与心跳状态，无需轮询 `machine.list` | 需轮询 `machine.list` 感知子机 `state` |
| **与桌面 `herdr-app` 数据互通** | **完全互通**：每台目标机独立保存自己的 `"herdr-app"` 布局文档与终端 `herdr.seen`/`herdr.pinned` 标签，直连 B 与通过 A 转发访问 B 读写的是同一份数据 | 完全互通（仅限一级子机，无法穿透 A→B→C） |
| **重叠去重注意点** | 若用户直连的工作站 A 自身也用 `hc machine add` 挂了服务器 B，且手机也直连了 B，A 的事件流会带 `B/t7` 导致重复 | 无重叠，但仅能看到单台主控机视野 |

**推荐架构落地策略**：
- **默认采用「客户端独立直连各目标机」为主模型**：每台目标机对应一个 SSH Profile（含单跳/多跳 ProxyJump、私钥或 OpenSSH CA 证书、可选 `HC_SESSION`），建连后复用单条 Framed `hc connect` 通道。
- **内置防重与可选 Hub 兼容**：客户端**绝不伪造 `hello.core`**（避免污染远端 `peers.json`）。默认模式下可按 Profile 配置决定「仅展示本机资源（过滤 `address` 含 `/` 的镜像终端与带 `machine` 的 `doc` 事件）」或「启用该机作为 Hub 展开其一级 `hc machine` 列表」，并在多连接并发时使用永久 `hello.core.id` 与 `MachineView.id` 自动识别去重（直连优先于中继）。

### 5.4 对「纯移动客户端 + SSH ProxyJump + 私钥/OpenSSH CA 证书直连」的具体利好与约束

#### 核心利好
1. **单通道极致复用**：Framed Mode 将控制面、实时事件流、多路 PTY 流合并在每台目标机**唯一 1 条** SSH `exec` 通道内，大幅降低移动网络多跳 ProxyJump 建连握手成本与电量消耗。
2. **原生流控与断线自愈**：256 KiB 信用窗口 + 4 MiB 自动全屏重绘替换 + 15 秒服务端 `heartbeat`，天然适合 4G/5G 弱网抖动、高刷编译日志以及切后台后快速恢复，无需引入任何服务端中继网关。
3. **无须修改 `herdr-core` 即可与官方桌面端完全互通**：只要遵守 `doc` `"herdr-app"` 未知字段保留规则与 `herdr.seen` / `herdr.pinned` 标签协议，手机纯客户端就能与桌面 `herdr-app` 实时共享 Space/Tab/Pane、未读红点与置顶状态。
4. **纯客户端本地提醒闭环**：通过 Android 前台保活服务维护 SSH 长连接与 `events.subscribe`，即可在零后端推送服务器前提下，以与官方 `herdr-app` 一致的 OSC 7501 状态机触发 `Blocked` / `Done` 通知。

#### 关键约束与工程注意点
1. **SSH 通道严禁 PTY & 需滤除登录 Banner**：SSH `exec` 必须关闭 PTY 分配；握手首响应需按行跳过非 JSON 的 shell banner 噪声，同时捕获 stderr 区分 `hc_missing`（退出码 127）、认证失败与网络不可达。
2. **SSH 客户端层必须自行处理 ProxyJump 与 OpenSSH CA 证书**：`herdr-core` 本身不做任何 SSH 认证或跳板逻辑（桌面端依赖本机 `ssh` CLI + `~/.ssh/config` + `ControlMaster`），移动端必须依赖原生 SSH 库实现多跳 `direct-tcpip` 隧道、口令保护私钥（Ed25519/RSA/ECDSA）及 OpenSSH 证书认证（`ssh-ed25519-cert-v01@openssh.com` 等）。
3. **移动端窄屏防抢占桌面 PTY 尺寸**：必须善用 `observe: true` + `resize_notifications: true`（列表预览/只读看屏）、`resumed: true`（后台断线重连）与 `AUTOMATIC_INPUT` kind 6（仿真器自动应答），仅当用户在手机上主动进入交互输入时才接管 PTY 尺寸。
4. **无离线推送能力（纯客户端架构的固有边界）**：一旦手机网络完全中断或 OS 强制杀掉前台服务，无法在后台收到 `events.subscribe` 推送；恢复连接后须立即重建 `events.subscribe` 快照、比对 `turn > herdr.seen` 及当前 `blocked`/`error` 补发汇总提醒，并在 Linux 目标机 `keeps_running_after_logout === false` 时主动引导开启 `loginctl enable-linger`。
5. **前端需内建现代终端仿真器**：`herdr-core` 的 `terminal.attach` 传输的是**原始 VT/ANSI 字节流**（`libghostty-vt` 仅在服务端维护镜像用于 `first_paint` 与查询代答，不向客户端传输渲染后的 cell 网格）。客户端终端渲染器需兼容 `xterm-256color` / truecolor、UTF-8 宽字符（CJK/Emoji，注意 Core 默认开启 DEC mode 2027 grapheme clustering）、备用屏 `1049h`、同步输出 `2026`、可选 Kitty keyboard 协议，并能在收到 `CAN (0x18)` 时干净重置解析器状态。

---

## 六、一手参考来源索引

- **`herdrdev/herdr-core`（commit `9b1208b513ec9390d7007a186767121cdbe996fb`, v0.1.22）**
  - OpenRPC 规范与协议文档：[`schema/hc.openrpc.json`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/hc.openrpc.json)、[`schema/released.openrpc.json`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/released.openrpc.json)、[`schema/README.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/schema/README.md)
  - 官方运维与架构文档：[`README.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/README.md)、[`AGENTS.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/AGENTS.md)、[`docs/machines.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/machines.md)、[`docs/security.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/security.md)、[`docs/templates.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/docs/templates.md)、[`crates/herdr-core/src/SKILL.md`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/SKILL.md)
  - 线协议、RPC、流控与兼容测试源码：[`src/wire.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/wire.rs)、[`src/rpc.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/rpc.rs)、[`src/server.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/server.rs)、[`src/api.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api.rs)、[`src/api/types.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api/types.rs)、[`src/api/doc.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api/doc.rs)、[`src/api/put.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/api/put.rs)、[`tests/compat.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/tests/compat.rs)
  - SSH 接入、多机路由与中继源码：[`src/cli.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/cli.rs)、[`src/client.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/client.rs)、[`src/paths.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/paths.rs)、[`src/machines.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/machines.rs)、[`src/remote.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote.rs)、[`src/remote/viewers.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote/viewers.rs)、[`src/remote/put.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/remote/put.rs)
  - PTY、Viewer、事件、状态、笔记与恢复源码：[`src/viewers.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/viewers.rs)、[`src/relay.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/relay.rs)、[`src/events.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/events.rs)、[`src/status.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/status.rs)、[`src/notes.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/notes.rs)、[`src/terminals.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/terminals.rs)、[`src/foreground.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/foreground.rs)、[`src/resume/protocol.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/herdr-core/src/resume/protocol.rs)、[`crates/ghostty-vt/src/lib.rs`](https://github.com/herdrdev/herdr-core/blob/9b1208b513ec9390d7007a186767121cdbe996fb/crates/ghostty-vt/src/lib.rs)
- **`herdrdev/herdr-app`（commit `950da9372f072295030df897a7f3222c2c051854`，官方客户端实证）**
  - [`src/hc.rs`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/hc.rs)、[`src/mirror.rs`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/mirror.rs)、[`src/mirror_sync.rs`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/mirror_sync.rs)、[`src/model.rs`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/src/model.rs)、[`docs/labels.md`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/docs/labels.md)、[`defaults/AGENTS.md`](https://github.com/herdrdev/herdr-app/blob/950da9372f072295030df897a7f3222c2c051854/defaults/AGENTS.md)
- **`herdrdev/herdr`（旧版 Herdr 1，代际对照）**
  - [`docs/next/website/src/content/docs/concepts.mdx`](https://github.com/herdrdev/herdr/blob/master/docs/next/website/src/content/docs/concepts.mdx)、[`socket-api.mdx`](https://github.com/herdrdev/herdr/blob/master/docs/next/website/src/content/docs/socket-api.mdx)、[`connecting-machines.mdx`](https://github.com/herdrdev/herdr/blob/master/docs/next/website/src/content/docs/connecting-machines.mdx)
