# Anywhere

`anywhere` 是面向 `herdr-core` 的跨平台移动端客户端，通过直连 SSH 与跳板机管理多台机器上的持久终端与 AI 编程代理。

## Language

### Upstream Runtime

**Core**:
运行在某台 `Machine` 上的无头终端运行时实例，托管持久终端及其进程生命周期。
_Avoid_: Server, Daemon

**Session**:
同一 `Machine` 用户账号下相互隔离的命名 `Core` 运行空间。

**Machine**:
一台运行 `Core` 的目标开发机或远程服务器。
_Avoid_: Host, Node, Server

**Terminal**:
运行在 `Core` 中的持久交互式终端单元，在所属 `Machine` 内拥有永不复用的唯一地址。
_Avoid_: PTY, Shell

**Agent**:
主动上报自身运行状态的 `Terminal`，代表一个 AI 编程代理会话。

**Sub-agent**:
由父 `Agent` 派生并在后台协作的子 `Terminal`，其阻塞与完成状态会汇总至父 `Agent`。
_Avoid_: Helper, Worker

**Status**:
`Agent` 上报的当前工作状态，包括 `idle`、`working`、`done`、`blocked` 与 `error`。

**Turn**:
`Agent` 每次结束一轮 `working` 周期时单调递增的回合序号，用于跨客户端判定已读进度。

**Document**:
存储在某台 `Machine` 的 `Core` 中的共享结构化文档，供多客户端同步工作区结构。

**Template**:
预定义在目标 `Machine` 上的 `Agent` 启动角色模板。

### Client Workspace & Interaction

**Space**:
归属单台 `Machine` 的项目级工作空间，通常对应一个代码仓库或工作目录。
_Avoid_: Workspace, Project

**Tab**:
`Space` 内的命名任务单元，组织一个或多个相关 `Pane`。

**Pane**:
`Tab` 布局树中的单个叶节点视图，绑定到一个具体的 `Terminal`。
_Avoid_: Window, Split

**Inbox**:
跨所有已连接 `Machine` 聚合 `Agent` 的优先级收件箱，按 `Needs you`、`Done`、`Working`、`Idle` 分组。

**Alert**:
面向人类用户的状态提醒事件（`Blocked` 或 `Done`），依据 `Agent` 状态变化与已读进度触发。
_Avoid_: Notification, Note

**Settled**:
客户端本地将仍在后台运行的安静 `Tab` 暂时归档隐藏的状态，需要人类介入时自动唤回。

**Fit Phone**:
手机打开 `Terminal` 时的默认尺寸方式：手机作为交互式客户端，按自己的屏幕行列数接管 `Terminal` 的尺寸，其他客户端再次活跃时会把尺寸拿回去。
_Avoid_: Resize mode, Mobile mode

**Observe**:
只看不抢尺寸的打开方式：手机按 `Terminal` 当前尺寸显示，不改变其他客户端看到的布局。
_Avoid_: Read-only mode, Watch mode

**Key bar**:
终端底部的可横滑快捷按键栏，承载控制键、方向键与常用审批短语宏。

**Compose**:
悬浮于终端之上的多行富文本与附图回复输入面板。

### Anywhere Connectivity

**Jump Host**:
位于客户端与目标 `Machine` 之间的单级中间跳板机（最多 1 跳，不做多级串联），用于转发 SSH 连接。
_Avoid_: Bastion, Proxy Server, Relay

**SSH Profile**:
连接一台目标 `Machine` 的完整接入档案，包含目标主机地址、可选的单个 `Jump Host` 引用以及各跳绑定的 `SSH Credential`。
_Avoid_: Connection Config, Machine Config

**SSH Credential**:
用于 SSH 身份认证的凭据，包括标准 SSH 私钥、由 SSH CA 签发的短期证书及对应私钥，或保存的登录密码。
_Avoid_: Key File, Token
