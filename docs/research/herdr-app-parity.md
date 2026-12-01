# `herdr-app` 与官方移动端（Herdr Mobile）功能清单、截图拆解与通知/交互逻辑调研

> **调研基线日期**：2026-12-01  
> **核验代码基线**：`herdrdev/herdr-app` v0.1.18（commit `950da93`）、`herdrdev/herdr-core` `master`、`https://herdr.dev`（含 `/mobile/`、`/core/`、`/guide/`、`/privacy/`）、Apple App Store（`id6828898364`）与 Google Play（`dev.herdr.app`）官方页面及 `herdrdev/herdr-app` / `herdrdev/herdr-core` 官方 Issue。  
> **目标**：为 `anywhere` 确立「核心工作流与通知逻辑完全对标官方 App、仅剔除桌面文件驱动 UI/Mod、并吸收官网与官方商店移动端交互设计思路」的客观事实基线。

---

## 一、核心结论速览

1. **客户端-运行时解耦与共享状态协议**：桌面端（`herdr-app`）与官方移动端（Herdr Mobile）均作为 `herdr-core` 的瘦客户端运行，终端 PTY 与子 Agent 生命周期完全托管在各台机器的 `herdr-core` 上。多端通过三个标准通道共享状态：
   - **结构共享**：各机器的 Space / Tab / 分屏树存放在该机 `herdr-core` 的 `herdr-app` 文档中（`doc.get` / `doc.set` + `version` CAS），而「当前选中 Space/Tab/Pane、缩放、归档 `settled`、最近关闭」保留为各端私有 `View`（`src/mirror.rs`、`src/mirror_sync.rs`）。
   - **Attention 与置顶共享**：已读进度 `herdr.seen=<turn>` 与置顶 `herdr.pinned=1` 存放在 `herdr-core` 终端标签中，桌面/手机/TUI 双向实时同步（`docs/labels.md`）。
   - **事件流与重绘**：通过 `hc connect` 二进制多路复用协议订阅 `events.subscribe`（通道 0 JSON-RPC + 各终端独立字节流通道），支持断线重连后快照补齐（`missed`）与整屏历史重绘（`src/hc.rs`、`src/terminal.rs`）。
2. **官方移动端闭源且坚持「零中继纯 SSH 直连」**：`herdrdev` 公开仓库仅含桌面端（`herdr-app`）、运行时（`herdr-core`）与旧 TUI（`herdr`），iOS（`dev.herdr.herdr`，要求 iOS 26.0+，底层 SwiftUI + `russh_0.64.1`）与 Android（`dev.herdr.app`）均未开源（`herdr-app#1223`、`#1405`、`#1076`）。移动端不设账号、不经过 Herdr 中继服务器，亦无 APNs/FCM 云端推送（`herdr.dev/mobile/`、`herdr.dev/privacy/`）。
3. **官方通知逻辑（桌面 & 移动）的真实基线**：
   - **状态触发规则**（`src/model.rs:553-573`）：进入 `blocked`/`error` 必提醒（`Blocked`）；由 `working`/`blocked`/`error` 转为非忙碌状态且用户**当前未注视该终端**（`!looking`）时触发 `Done`；子 Agent 默认不单独打扰人，只向父 Agent 汇报。
   - **桌面端**当前（v0.1.18）**仅内置应用内 Toast + 音频提示（`request.mp3`/`done.mp3`）**，尚未合入系统原生通知中心（`#120`、`#180`、`#634` 均在讨论/PR 阶段），官方 Guide 建议用 `ntfy.sh` Mod 实现离线推送（`herdr.dev/guide/`、`src/window.rs:2585-2620`）。
   - **官方移动端**仅明示**前台应用内顶部横幅（`While the app is open, a banner tells you when an agent needs you or is done`）**与底部 `Inbox` 红色角标 + `Done` 蓝点；由于无云端中继，切后台/弱网保活仍是官方痛点——用户反馈后台长连流式拉取耗电（`#1127`）以及蜂窝网络 30–90 秒 Tailscale 切换时 SSH 断开且无法自动重连（`#1349`）。
4. **官网与 App Store 移动端截图提炼的 6 大交互范式**：
   - 双 Tab 极简底栏（悬浮胶囊 `Inbox` + `Spaces`），单屏聚焦单终端，拒绝在小屏强行平铺可拖拽分屏；
   - 终端页顶部为「左回 Inbox + 中标题/所属 Space·Machine/多 Pane 圆点指示器（可左右滑切 Pane）+ 右分屏缩略图按钮（点击展开实时多 Pane 概览）」；
   - 底部常驻「可自定义可横滑 Key bar（支持 `esc`、`^C`、`tab`、方向键乃至 `/new`、`yes`、`1` 宏按键）+ 键盘切换键 + Compose 富输入按钮」；
   - 审批场景直接复用真实终端（含红绿 diff 与 Claude Code `1. Yes / 2. Yes, and switch... / 3. No` 选项），长回复/贴图/语音切入悬浮 Compose 卡片，整段粘贴并发送 Enter；
   - Spaces 列表每行自带微型分屏结构图标，点进 Space 可「全屏实时预览一个 Tab 下的所有 Pane 缩略画面」而不改桌面终端尺寸；
   - 折叠屏/iPad 宽屏自动升级为「左常驻双区侧栏（上 Spaces + 下 Inbox + 底 Settings/+Add machine）+ 右单终端/多 Pane 概览」。
5. **桌面专属剥离边界清晰**：`~/.config/herdr-app/` 下的文件驱动布局树（`layouts/*.json`）、`gpui-kit` JS Mod 引擎（`mods/*`）、本地 `keys.json` / `programs.json` / `AGENTS.md`、桌面自由分屏拖拽/多浮窗/窗口透明模糊、以及 `herdr-app` CLI 窗口控制均属于桌面端独有层，移动端可直接剥离而完全保留与 `herdr-core` 及桌面端的跨端互通性。

---

## 二、信息架构与 `herdr-app` 完整功能矩阵

### 2.1 实体层级与数据归属

依据 `herdrdev/herdr-app` 源码（`src/model.rs`、`src/mirror.rs`、`defaults/AGENTS.md`、`docs/labels.md`），Herdr 的领域模型由五层实体构成：

```text
Machine (本机 None / 远端 SSH 名称，来自 `hc machine ls`，自动排除 `--temp` 临时沙箱)
 └─ Space (工作空间，对应一项目/目录；无名时动态跟随首个终端的 git checkout 或 cwd)
     └─ Tab (命名任务单元；无名时编号并跟随活跃 Agent 的实时标题；可本地 `settled` 归档)
         └─ Pane Tree (Row/Column 递归分屏树；叶子为 Terminal 或桌面 Mod 面板)
             └─ Terminal / Agent (归属 herdr-core；携带 OSC 7501 状态、turn、labels)
                 └─ Sub-agent / Helper (由父 Agent 通过 `hc run` 派生，带 `parent` 地址，默认无独立 Pane)
```

| 状态类别 | 存放位置 | 读写机制 | 跨端同步？ | 来源 |
|---|---|---|---|---|
| 终端进程、PTY 屏幕/滚回、OSC 7501 状态、`turn`、`parent` | 各机器 `herdr-core` | `hc connect` 二进制帧流 + JSON-RPC | **是**（权威源） | `src/hc.rs`、`README.md` |
| Spaces、Tabs、Pane 分屏树（不含焦点/缩放） | 各机器 `herdr-core` 文档 `herdr-app` | `doc.get` / `doc.set`（`version` CAS，未知字段通过 `#[serde(flatten)] rest` 透传保留） | **是**（按机器隔离，本机优先，远端按名称排序） | `src/mirror.rs`、`src/mirror_sync.rs` |
| 终端归属绑定 | `herdr-core` 终端标签 | `herdr.space=<local_id>`、`herdr.tab=<local_id>`；带此标签的孤儿终端自动被收编（adoption） | **是** | `src/window.rs:2637-2652`、`defaults/AGENTS.md:146-159` |
| Agent 已读状态 & 置顶 | `herdr-core` 终端标签 | `herdr.seen=<turn>`（只增不减，除非主动标记未读 `turn-1`）、`herdr.pinned=1` | **是**（桌面/手机/TUI 互通） | `docs/labels.md`、`src/window.rs:1898-1930` |
| 当前选中 Space/Tab/Pane、Zoom、Settled、Recent、本地 seen 兜底 | 各客户端本地（桌面为 `view.json`） | 客户端私有持久化 | **否**（防止多端互抢焦点或缩放） | `src/mirror.rs:44-65`、`defaults/AGENTS.md:90` |

### 2.2 完整功能矩阵（桌面端 `herdr-app` vs 官方移动端 Herdr Mobile）

> 注：桌面端条目均核验自 `herdrdev/herdr-app` 源码与 `docs/commands.md`；官方移动端条目核验自 `herdr.dev/mobile/`、App Store / Google Play 官方说明、官方截图及 `herdr-app` 仓库移动端 Issue。

| 模块 | 桌面端 `herdr-app`（v0.1.18） | 官方移动端（iOS / Android） | 核心实现与一手来源 |
|---|---|---|---|
| **Machine（多机管理）** | 本机 + 远端 SSH；解析 `~/.ssh/config`（含 `Include` 递归 16 层）一键 `hc machine add`；支持 `user@host:port`；检测远端 core 重建（`rebuilt · Connect` 一键重连）；检测 Linux 缺少 `loginctl enable-linger` 告警；提示 macOS 远端授予 Full Disk Access；Windows 支持选择 WSL 发行版作为本机环境。 | 纯 SSH 直连 `herdr-core`（iOS 用 `russh`）；手机端生成专属 SSH 密钥，或走 **Tailscale SSH** 免配密钥；连上一台机器后自动发现该机已连机器、`~/.ssh/config` 主机与 Tailscale 设备；首次打开提供 **Try the demo**（双虚拟机器演示）；支持手动添加机器（地址/用户名/端口）。已知限制：尚不支持 `ProxyJump`（`#870`）、Windows 主机目录浏览存在兼容问题（`#1616`、`#914`）。 | `defaults/mods/machine-add/main.js`、`defaults/mods/sheet-side/spaces.js:217-250`、`defaults/frame/settings/main.js:940-960`、`herdr.dev/mobile/`、App Store 说明、`#1405` |
| **Space（工作空间）** | 创建/关闭（带确认框并记入 `recent` 最近 20 个）/重命名/同机内拖拽重排；空间色标（6 色稳定分配或自定义色）+ 首字母或完整 Leading Emoji 头像；按机器分组折叠；展示 Git 分支与 ahead/behind；自动将 Git Worktree 嵌套在主仓库之下。 | 同步展示桌面端所有 Space（按机器分组，如 `studio` / `laptop`）；每行带彩色首字母方形头像 + **每个 Tab 的微型分屏布局小地图** + 未处理计数/加载动画；支持新建 Space（选择机器与浏览目录，无 `herdr-app` 纯 `herdr-core` 主机浏览目录有已知 bug `#1260`）；iPad/折叠屏左侧栏常驻展示。 | `src/model.rs:32-46,271-280`、`defaults/mods/sheet-side/spaces.js`、App Store `04-spaces.png`、`w3-space.png`、`#1260`、`#1282` |
| **Git Worktree** | 完整内置工作流（`worktree` Mod）：① `New worktree` 创建新分支或已有分支 checkout 至 `~/.herdr/worktrees/<repo>/<slug>`（可配 `worktrees.directory`）并自动建新 Space（可附带启动 Agent）；② `Open worktree` 检索已有 checkout 并跳转或建 Space；③ `Remove worktree` 先停 Space 进程再删除，前置检查脏工作区、未推送 submodule、locked 状态。 | 桌面端已创建的 Worktree Space 作为普通 Space 同步显示；官方移动端说明与截图中**未暴露独立 Worktree 创建/删除向导**。 | `defaults/mods/worktree/main.js`、`CHANGELOG.md` (0.1.16/0.1.18) |
| **Tab（标签页）** | `tab.new`（含 `+` 菜单自动探测本机/远端已装 Agent，数字键 `1-9` 快捷启动、`programs.json` 内置 25+ Agent 与 100+ CLI 图标）、`tab.close`、`tab.rename`（双击重命名，未命名时跟随 Agent 实时会话标题并剥离 spinner 前缀）、`tab.move`（拖拽/命令重排）、`tab.select`、`tab.next`/`prev`、`tab.settle`/`unsettle`（归档仍在运行的 Tab，需人介入时自动唤回）；状态汇总（`blocked > done > working > idle`）。 | 进入 Space 后顶部胶囊切换各 Tab（带状态圆点，如 `agents •` / `docs` / `+`）；支持**新建 Tab/终端（`+ Terminal`）**、**重命名 Tab（`Rename`）**及更多操作（`...`）；Tab 名称同步共享。 | `src/model.rs:13-28,668-704`、`defaults/mods/sheet-tabs/main.js`、`defaults/mods/new-menu/main.js`、`defaults/programs.json`、App Store `05-space.png` |
| **Pane（分屏窗格）** | 任意递归 `right`/`down` 分屏、关闭、单 Pane `zoom`/`unzoom`（仅多 Pane 时生效，切焦点同步跟随 zoom）、重命名、方向聚焦 `pane.go`、键盘调大小 `pane.resize`、拖拽边界、拖拽四边重组/互换 `pane.swap`、非聚焦窗格淡出遮罩 `veil`；窗格头显示程序图标、名称、cwd、Git 分支、状态与悬停快捷按钮；除终端外还可承载任意 **Mod 面板**。 | 手机端单屏全屏显示 1 个真实终端；**左右滑动顶部 Header** 切换同一 Tab 下的相邻 Pane（Header 下方显示圆点分页器 `• • •`）；**点击右上角分屏小地图图标**进入该 Tab 的**实时多 Pane 缩略概览**（每个 Pane 实时渲染缩略画面，阻塞 Pane 亮琥珀边框 + `Needs you` 徽章），点选即切入。观看不改变桌面尺寸（observer），但直接输入会接管 PTY 宽度（`herdr-core#266`）。 | `src/model.rs:331-514`、`defaults/mods/sheet-pane/main.js`、`herdr.dev/mobile/`、App Store `05-space.png`、`w3-space.png`、`herdr-core#266` |
| **Agent 状态视图 / Inbox** | 聚合所有 Space 的 Agent（依赖 OSC 7501 报告状态）：四态分级 **`Needs you` (`blocked`/`error`) > `Done` (`turn > herdr.seen`) > `Working` > `Idle`**；支持「按优先级」与「按 Space 分组」两种排序；支持置顶（`herdr.pinned=1`）、状态持续时长、分组折叠（`Idle` 折叠态持久化）；Sub-agent 树形展示在父 Agent 下，支持折叠及状态向上冒泡（子 `blocked` 提升父优先级，子 `done` 不拉低父 `working`）；无 Pane 的 Sub-agent 点击打开 **Peek** 浮层，可 `Keep` 转为正式 Tab/Pane 或 `Park` 退回后台。 | 独立的一级 **Inbox** 视图，强制按优先级分 4 组：`Needs you` / `Done` / `Working` / `Idle`；每条卡片显示彩色 Space 字母头像、Space 名、Agent 任务标题、机器名、Helper 摘要（如 `2 helpers · 1 working · studio`）、状态标识（琥珀胶囊 `Needs you` / 蓝点未读 `●` / 旋转菊花 / 静默）与相对时间；**右滑**置顶或标为已读/未读，**左滑**直接向 Agent 发送 `Esc`；支持置顶。 | `src/model.rs:530-626`、`docs/labels.md`、`defaults/mods/agents/main.js`、`defaults/mods/sheet-side/agents.js`、`defaults/mods/peek/main.js`、`herdr.dev/mobile/`、`inbox.webp`、`01-inbox.png` |
| **搜索与快速跳转** | ① **Quick Picker**（`Ctrl+Shift+K` / `picker` Mod）：按 Space 分组列出所有 Tab 与 Agent（阻塞优先，无 Agent 的安静 Space 折叠为 `earlier`），模糊过滤，`Ctrl+D` 关闭 Tab，底部直接新建 Tab/Space；② **Command Palette**（`Ctrl+Shift+P`）：模糊搜索所有内置命令、布局、主题及 Mod 注册的 `palette` 项；③ **终端内搜索**（`Cmd+F` / `Ctrl+Shift+F`）：搜索屏幕与 scrollback 历史。 | Inbox 顶部搜索框 + 下拉手势唤起全局 **Jump to a terminal...** 弹层；模糊匹配任意机器上的 Space、Tab、Agent 及**树形展开的 Sub-agent / Helper**（如 `tidepool main` 下缩进展示 `Integration tests on staging` 和 `Clippy`），直达对应终端。 | `defaults/mods/picker/main.js`、`defaults/frame/palette/main.js`、`src/terminal.rs:460-462`、`herdr.dev/mobile/`、App Store `06-jump.png` |
| **终端渲染与输入交互** | `libghostty-vt` 内核；完整 Ghostty 主题/行高/字宽/连字/最小对比度；Kitty 图形协议（支持静态图与动图）；弯曲/虚线/双下划线；宽字符/CJK IME 光标跟随/彩色 Emoji/Nerd Font；鼠标与触摸板滚动协议；选区复制（双击词/三击行/Shift+点击扩展/`Cmd+A` 全选/键盘 Copy mode/`copy_on_select`/OSC 52）；剪贴板图片与拖拽文件/macOS 悬浮截图自动经 `hc put` 上传远端并键入路径；`Cmd/Ctrl+Click` 点击 URL、文件路径（含行号/`#L`）或终端地址（`t7`/`vps/t7` 打开 Peek）。 | 与桌面一致的真实终端渲染（支持 Ghostty 主题与深/浅色切换、显示 Agent 打印的终端图片、文本选择与复制）；输入分两条路径：① **直输模式** + 底部可定制 **Key bar**（默认 `esc`、`ctrl`、`alt`、`tab`、`⇧tab`、十字方向键、`^C`，可自定义 `/new`、`yes`、`1` 等快捷文本与按键）；② **Compose 富回复框**（多行编辑、粘贴文本/截图、相册/相机附图自动上传至远端机器并键入路径、端侧语音听写——支持 Apple/Google 引擎或一次性下载本地 Parakeet/Whisper 160MB–1GB 模型，整段作为一次粘贴+回车发送）。 | `src/terminal.rs`、`src/vt.rs`、`herdr.dev/mobile/`、App Store 说明及 `02-approve.png`、`03-compose.png`、`07-light.png` |
| **文件与 Git Diff 辅助面板** | 默认布局右侧可折叠面板栈：`files`（懒加载文件树 + 只读预览，支持远端 Linux/Windows/Unicode）与 `changes`（Git 变更列表 + 语法 diff 视图），共享单次 git 扫描且窗口失焦时暂停以省 CPU；支持拖拽文件路径进终端。 | 官方移动端**不含**内置 Files/Changes 侧栏（社区在 `#1577` 提过 SSH 打开 Markdown 预览需求，尚未实现）。 | `defaults/layouts/main.json:372-413`、`defaults/mods/files/main.js`、`defaults/mods/changes/main.js`、`CHANGELOG.md` (0.1.18)、`#1577` |
| **设置与主题** | Settings 六大分区：`Look`（布局选择、布局选项、明暗外观、4 个预设主题 `graphite`/`ink`/`moss`/`paper` + `themes/*.json`、终端字体/字号/字重/连字/行高/字宽/滚动速度/对比度/滚条、UI 字体、缩放）、`Keyboard`（macOS Option-as-Alt）、`Machines`、`Alerts`（声音开关与自定义 MP3 试听）、`Updates`（App 与 `herdr-core` 无感热更新 + What's New）、`Privacy`（遥测开关与数据查看）。 | 设置页包含机器连接管理、终端 Ghostty 主题与浅/深色切换、Key bar 快捷键自定义、语音听写引擎与离线模型管理（含 Wi-Fi 仅下载开关）、反馈表单（附设备与版本信息）；无遥测设置（移动端零遥测）。 | `src/settings.rs`、`defaults/frame/settings/main.js`、`herdr.dev/privacy/`、App Store 说明、`07-light.png` |
| **文件驱动 UI / Mod 扩展系统** | 整个窗口 UI 由 `~/.config/herdr-app/` 下的 JSON 布局与 JS Mod 驱动（`gpui-kit` 热重载），内置 `main`/`terminals`/`win98` 三套布局、20+ 默认 Mod、自定义 `keys.json`、`programs.json`、`AGENTS.md` 供 Agent 自改界面，以及 `herdr-app do/ls/status/shot/check` CLI。 | **不支持**桌面 Mod 与布局 JSON 执行（社区在 `#1100`、`#1345` 询问同步布局/Mod 元数据，官方明确移动端使用原生固定 UI）。 | `defaults/AGENTS.md`、`docs/mods.md`、`#1100`、`#1345` |

---

## 三、官网与官方商店手机端截图逐张拆解（重点）

本次调研直接抓取并逐张人工检视了 `https://herdr.dev/mobile/` 展示的 **3 张核心截图**，以及 Apple App Store 官方页面（`https://apps.apple.com/us/app/id6828898364`）补充的 **11 张一手官方截图**（覆盖官网文字提及但未贴图的 Compose、通知横幅、Spaces、实时多 Pane 概览、全局搜索、浅色自定义按键栏与 iPad 宽屏）。

### 3.1 官网 `https://herdr.dev/mobile/` 三张核心截图拆解

#### 截图 1：iPhone 收件箱视图（Inbox）
- **官方原图 URL**：`https://herdr.dev/mobile/inbox.webp`（603×1311，对应 App Store `01-inbox.png`：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/59/48/57/59485717-2643-57b6-7b58-5021c70f4122/01-inbox.png/600x1300bb.png`）
- **视觉层级与整体氛围**：
  - 极深炭黑底色（接近 `#0e0f11`）+ 微亮深灰圆角分组容器（类似 iOS Grouped Inset List 卡片），视觉噪音极低，所有色彩饱和度严格收敛到**Space 头像**和**状态信号**上。
- **顶部区域**：
  - 右上角单个悬浮圆形毛玻璃设置按钮（齿轮图标，iOS 26 Liquid Glass 风格）；
  - 左侧大标题 `Inbox`（白色粗体）；
  - 标题下方紧贴全宽胶囊搜索框 `🔍 Jump to a terminal...`（同时支持下拉手势唤起）。
- **主体列表与卡片信息密度**：
  - 严格按四级紧迫度分节，小号灰色节标题：`Needs you` → `Done` → `Working` → `Idle`；同节多项收拢在同一圆角深灰分组卡片内，以极细水平线分隔。
  - **单行 2 排高密度信息结构**：
    - 左侧：`32–36pt` 圆角方形色块头像，内嵌 Space 首字母（如青绿 `L` = `lumen-api`、橙色 `T` = `tidepool`、蓝色 `F` = `fernweh`），瞬间完成项目归属识别；
    - 中间第 1 行：**粗体白色 Space 名** + 紧随其后的**灰色截断任务/会话标题**（如 `lumen-api  RetryPo...`、`tidepool  Nightly compaction...`）；
    - 中间第 2 行：小号暗灰元数据，只放机器名（`studio` / `laptop`）；若有子 Agent，前置聚合摘要 `2 helpers · 1 working · studio`，避免把树状层级直接摊开撑爆小屏高度；
    - 右侧状态区 + 相对时间：
      - `Needs you`：琥珀底棕黄字圆角胶囊徽章 `Needs you` + `now`（对比度最高，视觉第一落点）；
      - `Done`：亮蓝色未读实心圆点 `●` + `now`（直接映射 `turn > herdr.seen`）；
      - `Working`：蓝灰静态/旋转菊花 spinner + `2h`；
      - `Idle`：无状态图标，仅显示暗灰时长 `1m` / `2h`。
- **底部导航栏**：
  - 居中悬浮双段胶囊 Tab Bar（Liquid Glass 风格），**仅 2 个一级入口**：`Inbox`（选中态蓝色高亮 + 右上角红色数字角标 `1`）与 `Spaces`（四格方块图标）。

#### 截图 2：iPhone 真实终端与回复视图（Terminal）
- **官方原图 URL**：`https://herdr.dev/mobile/terminal.webp`（603×1311）
- **顶部导航栏（单行紧凑 3 栏）**：
  - 左侧：收件箱图标按钮（一键退回 Inbox；从 Spaces 进入时则为圆形 `<` 返回键，见 `03-compose.png`）；
  - 中间：3 层垂直居中微排版——第 1 行白色粗体任务标题 `Flaky billing retry test`，第 2 行小灰副标 `lumen-api · studio`，第 3 行微型分页圆点 `• · ·`（指示当前 Tab 有 3 个 Pane，且**左右滑动 Header 即可直接切 Pane**）；
  - 右侧：**实时分屏小地图图标**（形似当前 Tab 的真实 1+2 网格布局，当前所在左 Pane 亮蓝色高亮，右上格带琥珀小点提示该邻居 Pane 处于 `Needs you` 状态！点击此图标即可拉起该 Tab 的多 Pane 实时缩略总览）。
- **中间主终端区**：
  - 占比超过 78% 屏高，深灰蓝底（Ghostty 主题色），等宽字体，完整渲染 Claude Code 原生输出：工具调用摘要（`Ran 1 shell command`）、Markdown 列表与高亮标识符（`test_retries_then_succeeds`、`tests/test_retry.py`）、耗时完成行（`* Cooked for 15s · done 9:46 AM`）、底部分隔线间的输入提示符 `> █` 与模式提示（`▶▶ accept edits on (shift+tab to cycle)`）。
  - **关键观察**：官方没有把终端强行改造成聊天气泡，而是保留 100% 真实 PTY 渲染，借此兼容任意 Agent（Claude Code / Codex / Amp / OpenCode / Pi / 任意 shell）的复杂 TUI 交互（如 diff 预览、权限菜单、快捷键切换模式）。
- **底部辅助操作条（无软键盘收起态）**：
  - 左侧主胶囊（占 ~70% 宽）：横向 Key bar，展示 `esc` `ctrl` `alt` `tab` `⇧tab` `✥(十字方向键)` `^C`，底部带微弱双点分页指示（`• ·`），支持横滑翻页与自定义按键；
  - 右侧 2 个圆形独立按钮：**键盘图标**（切换系统软键盘直接打字到 PTY）与 **Compose 纸笔图标**（拉起多行富输入面板）。

#### 截图 3：Android 折叠屏展开态（Big Screens / Foldable）
- **官方原图 URL**：`https://herdr.dev/mobile/foldable.webp`（848×880）
- **双栏响应式布局（左 ~31% 固定侧栏 + 右 ~69% 实时终端）**：
  - **左侧栏（完整复刻桌面端 `sheet-side` 信息架构）**：
    - 顶部品牌头：`Herdr` Logo（羊头剪影）+ `Herdr` 字样；
    - 搜索栏：`🔍 Jump to a terminal...`；
    - 上半区 `Spaces`（右上 `+` 新建空间）：按机器分组（`💻 studio`），展开 `lumen-api`（带琥珀计数 badge `1`），直接列出其 Tab（`agents`）下属各 Pane（带 Claude 机器人小图标与终端图标：`Flaky billing retry test`、`RetryPolic... [Needs you]` 高亮选中、`zsh`）；
    - 下半区 `Inbox`：按优先级平铺所有跨机器 Agent（`lumen-api` 琥珀 `Needs you`、`tidepool` 蓝点未读、`fernweh` 蓝色进度环、`lumen-api` `2m`），实现「目录树 + 跨机收件箱」同屏双视角；
    - 底部固定入口：`⚙ Settings` 与 `+ Add machine`。
  - **右侧主终端（阻塞审批场景）**：
    - 顶部左侧为「折叠/展开侧边栏」图标，中间为 `RetryPolicy optional jitter` / `lumen-api · studio` / `· • ·`（已切到第 2 个 Pane），右侧分屏地图图标亮起右上角格；
    - 终端内容直接呈现 Claude Code 代码 Diff（红底删行 / 绿底增行，带行号）与权限确认菜单：`Do you want to make this edit to retry.py? > 1. Yes / 2. Yes, and switch to accept edits... / 3. No` + `Esc to cancel · Tab to amend`；
    - 底部仍保留完整 Key bar + 键盘 + Compose 按钮（按 `1`/回车或点方向键即可极速审批）。

---

### 3.2 Apple App Store 补充官方截图拆解（补齐其余 5 个关键界面）

以下 5 个关键界面在官网仅以文字描述，在 Apple App Store 官方页面提供了完整一手截图，已逐张检视确认：

1. **前台通知横幅 & 审批场景（`02-approve.png`）**  
   - 原图：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/34/48/15/34481512-ae7f-cf28-76c3-4ec8fbb146a5/02-approve.png/600x1300bb.png`
   - **细节**：顶部安全区下方悬浮全宽毛玻璃胶囊通知条：`[浅蓝铃铛] lumen-api · Fix CI needs you`（其中 `needs you` 为琥珀粗体），覆盖在终端 Header 之上而不挤动终端高度；用户可点击直达对应阻塞 Agent。
2. **Compose 富输入与语音听写面板（`03-compose.png`、`w2-compose.png`）**  
   - 原图：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/a3/ba/d4/a3bad4c8-e0b0-4a49-863b-f37f39ae90fe/03-compose.png/600x1300bb.png`
   - **细节**：浮于 Key bar 上方的圆角深灰卡片（保留上方约 55% 终端输出可见，方便对照 diff 回复）：
     - 顶部附件预览行：圆角图片缩略图（右上带 `×` 删除键）；
     - 中间多行文本输入区：`yes, and add a regression test for the clock`；
     - 底部工具行：左起「剪贴板粘贴图标」「回形针附图图标」「琥珀色 `Listening...` 听写状态提示」；右侧为「橙色圆形停止录音键（`■`）」与「蓝色圆形发送键（`↵`）」。
   - **已知痛点参考**：社区反馈 Android/iOS Compose 框目前缺失自动纠错与句首大写（`#1498`），iOS 听写未结束时按回车/退格会触发 `NSUndoManager` 崩溃（`#1076`），Android 平板上软键盘+Compose 框叠加占屏过高（`#1168`）。
3. **Spaces 列表与微型分屏地图（`04-spaces.png`）**  
   - 原图：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/21/8e/c6/218ec6b3-95df-b8f9-3dfd-2d9829db8df0/04-spaces.png/600x1300bb.png`
   - **细节**：右上角悬浮胶囊合并 `+`（新建 Space）与 `⚙`（设置）；列表按机器分组（`💻 studio` / `💻 laptop`）；每个 Space 行下展示多个小圆角矩形——**每个矩形是一个 Tab 的真实分屏拓扑缩略图**（带亮蓝当前焦块、琥珀阻塞点），右侧展示阻塞数字徽章（琥珀 `1`）或运行菊花。
4. **Space 内实时多 Pane 缩略概览（`05-space.png`、`w3-space.png`、`w4-spaces.png`）**  
   - 原图：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/fe/23/b7/fe23b7d5-d8fc-8b85-8757-7fb1a81f9886/05-space.png/600x1300bb.png`
   - **细节**：标题栏显示 Space 名 `lumen-api`；次级横排胶囊 Tab 栏 `agents •`、`docs`、`+`；主体按桌面端真实 `Row/Column` 权重比例渲染 **所有 Pane 的实时微型画面**（左高格 `Fix CI` 琥珀高亮外框 + `Needs you` 徽章，右上 `Add retry jitter` 带旋转菊花，右下 `zsh`）；卡片下方提供 3 个便捷操作按钮：`+ Terminal`、`✎ Rename`、`...`；点击任一缩略 Pane 即全屏进入该终端。
5. **全局搜索（`06-jump.png`）与浅色主题 + 自定义宏 Key bar（`07-light.png`）**  
   - `06-jump.png` 原图：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/62/ea/cb/62eacbf3-2695-625f-5221-3625d63cbf4f/06-jump.png/600x1300bb.png`  
     底部 Sheet 弹出搜索框（带顶部拖动手柄），输入 `tide` 立即展示 `Matches` 卡片：主项 `tidepool main`（副标 `Speed up compaction · studio`，蓝点未读）下方用细树线缩进挂载两个子 Agent（`Integration tests on staging` 运行中、`Clippy` 已完成蓝点）。
   - `07-light.png` 原图：`https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/c5/c2/d6/c5c2d662-17ff-65ff-46cc-3fba1e7159b0/07-light.png/600x1300bb.png`  
     浅色 Paper 主题（白底深墨字 + 柔和红绿 diff 高亮），底部 Key bar 展示用户自定义内容：`esc` `^C` `tab` `/new` `yes` `1` `✥`——证明官方 Key bar 不仅支持控制键，还支持**常用短语/命令宏**一键上屏（极适配手机审批 `1` / `yes` / `/new`）。

### 3.3 提炼给 `anywhere` 的移动端 UX 设计原则

1. **「Inbox 优先 + Spaces 辅之」双入口结构**：手机上 80% 的高频动作是「谁需要我 → 点进去看 Diff → 审批/回复 → 切下一个」，用底部 2-Tab 胶囊（`Inbox` 带阻塞角标 + `Spaces`）替代桌面复杂侧栏；平板/折叠屏再展开双栏。
2. **用「单终端全屏 + 实时多 Pane 地图」破解小屏分屏悖论**：绝不在手机竖屏强行塞可操作多窗格；改为 Header 滑切邻居 Pane + 右上角分屏小地图一键看全 Tab 实时缩略图（且保持 observer 不破坏桌面宽度）。
3. **真实 PTY 为主、Compose 为辅的双模输入**：简单审批/中断用定制 Key bar（支持内置 `1`/`yes`/`Esc`/`Ctrl+C`/`Shift+Tab`/方向键/Enter——注意弥补官方 `#1168` 缺少独立 Enter 键的痛点）；长段中文/英文回复、图片/截图上传与语音输入走浮层 Compose 框，一次性 bracketed paste + Enter 发送，并支持点击终端区域收起键盘（弥补 `#1173`）和正常启用 IME 自动纠错/大写（弥补 `#1498`）。
4. **低噪音语义色板**：界面底色克制中性，色彩仅赋予 Space 头像与 3 个状态（琥珀 = `Needs you`、亮蓝 = `Done` 未读、动态菊花 = `Working`），`Idle` 去色降噪。
5. **收件箱手势直操**：参考官方左滑发 `Esc`（紧急打断失控 Agent）、右滑置顶/标已读未读，无需点进终端即可高频分诊。
6. **Sub-agent 折叠摘要 + 搜索直达**：Inbox 卡片用一行 `N helpers · M working` 保持高扫描密度，同时在全局搜索与展开详情中支持直达任意 Helper 终端。

---

## 四、官方移动端连接、通知、保活、断线恢复与草稿逻辑

### 4.1 连接模式（零中继纯 SSH 直连）

- **架构事实**（`herdr.dev/mobile/`、`herdr.dev/privacy/`、App Store 说明）：
  - 手机通过 SSH 直连各台目标主机上的 `herdr-core`（无 Herdr 账号、无云端中继服务器、无追踪与遥测）。
  - iOS 实测底层使用 Rust `russh`（`russh_0.64.1`，见 `herdr-app#1405` 服务端 `sshd -ddd` 日志）。
  - **密钥与认证**：App 在手机本地自动生成 SSH 密钥对，用户将公钥加入目标主机一次即可；若使用 **Tailscale SSH**，可跳过手动配密钥步骤（App Store 说明）。
  - **多机级联发现**：连上第一台机器后，Herdr Mobile 自动读取并提示添加：① 该主机 `herdr-core` 已配置的远端机器；② 该主机 `~/.ssh/config` 里的主机；③ Tailscale 设备列表（`herdr.dev/mobile/`）。
  - **已知工程坑点**（来自官方 Issue，可供 `anywhere` 规避）：
    - 未暴露 SSH 握手失败阶段诊断，统一报 `"Couldn't reach this machine"`（`#1092`、`#1405`）；
    - `russh` 与 Ubuntu 24.04 OpenSSH 9.6p1 在 `strict KEX` 交互存在卡死案例（`#1405`）；
    - 尚未支持 `ProxyJump` 跳板机（`#870`）；
    - Windows 主机仅从 POSIX shell 或固定路径探测 `herdr-core`，易在 `cmd.exe` / Scoop / mise 环境下失败（`#914`、`#933`、`#953`、`#1628`）。

### 4.2 状态检测、跨端已读同步与通知提醒机制

1. **状态判定与告警条件**（权威定义在 `herdr-app/src/model.rs:530-606` 与 `docs/labels.md`）：
   - Agent 通过 **OSC 7501** 上报原始状态词（`working` / `idle` / `done` / `blocked` / `error`），`herdr-core` 每次在终端结束 `working` 时递增 `turn` 计数器，并通过 `events.subscribe` 依次下发 `status` 与 `turn` 事件。
   - **展示状态计算**：
     1. `blocked` 或 `error` → **`Needs you`**（优先级 4）
     2. `working` → **`Working`**（优先级 2）
     3. 其他状态，当 `turn > herdr.seen`（或无标签时本地 `!seen`）→ **`Done`**（优先级 3，移动端显蓝点）
     4. 否则 → **`Idle`**（优先级 1）
   - **已读写入规则（防多端打架）**：仅当 App 处于前台且该终端真实绘制在屏幕上（`looking == true`）时，才写一次 `terminal.label { "herdr.seen": "<turn>" }`；只升不降（手动「标记未读」是唯一降低写入：`herdr.seen = turn - 1`）；新开终端初始写 `herdr.seen = "0"`。
   - **告警触发条件**（`Model::alert`）：
     - 新状态进入 `blocked`/`error`（且之前非 `blocked`/`error`）→ 触发 **`Blocked`** 提醒；
     - 从 `working`/`blocked`/`error` 离开且 `!looking` → 触发 **`Done`** 提醒；
     - Sub-agent（有 `parent`）或不在任何 Space 里的孤立终端不触发个人告警（桌面端 `alert_for` 规则）。
2. **官方桌面端提醒方式**（`src/window.rs:2585-2620`、`src/sound.rs`、`src/badge.rs`）：
   - 播放内置 MP3（`request.mp3` / `done.mp3`）或自定义 MP3（`sounds.enabled` 可关）；
   - 若 `!looking`，弹出应用内 `toast` Mod 浮层（点击执行 `agent.focus`）；
   - 自动唤回处于 `settled` 状态的 Tab；
   - **不含**内置系统原生 Notification Center（`#120`/`#180`/`#634` 未合入，Dock badge 仅暴露给 Mod 的 `setBadge` API）。
3. **官方移动端提醒方式与后台边界**：
   - **前台提醒**（已证实）：`herdr.dev/mobile/` 明确描述为 *"While the app is open, a banner tells you when an agent needs you or is done."* —— 即应用内顶部悬浮横幅（`02-approve.png`：`🔔 lumen-api · Fix CI needs you`）+ 底部 `Inbox` 红色计数角标 + `Done` 蓝点。
   - **后台推送与保活局限**（关键基线事实）：
     - 因坚持「零账号、零中继服务器」（`herdr.dev/mobile/`、`herdr.dev/privacy/`），官方 App **不具备**服务端 APNs / FCM 远端推送能力；
     - 官方全部公开文档与商店介绍**均未宣称**切后台后可持久推送本地系统通知；
     - 由于移动端闭源（`#1223`），其具体 iOS/Android 后台 socket 生命周期不可直接查阅源码，但官方仓库中两则一手用户 Issue 暴露了现实边界：
       - `herdr-app#1127`：用户报告移动端在非活跃/后台期间持续维持实时流连接导致明显耗电，请求切后台暂停流式传输并改由通知/告警唤醒；
       - `herdr-app#1349`：iOS 1.0.7 用户在蜂窝网络经 Tailscale 连 Mac 时，30–90 秒的直连↔DERP 路径抖动会导致手机端 SSH 主动断开且**不会自动重连**，终端黑屏直到重新打开。
     - 对于需要「手机锁屏离线收通知」的场景，官方在 `herdr.dev/guide/` 给出的标准方案是在桌面端用小 Mod 监听 Agent 状态并推送到第三方 `ntfy.sh`。

### 4.3 切后台 / 断线重连后的状态同步与草稿保留

1. **断线恢复链路**（核验自 `src/hc.rs`、`src/window.rs:880-1008`、`src/terminal.rs:434-505`、`src/mirror_sync.rs`）：
   - **终端零丢失**：所有进程与 PTY 归属远端 `herdr-core`，客户端切后台、杀进程或断网绝不中断 Agent 运行。
   - **事件流快照追平**：重连后重新调用 `events.subscribe`（或流中收到 `method: "missed"`），`herdr-core` 下发全量 `seq` + `terminals` 快照（含最新 `status`、`turn`、`labels`、`title`、`parent`），Inbox 与未读状态一步对齐。
   - **Space/Tab 结构追平**：各机器 `Slot::connection(true, new_since)` 将缓存置脏并重新 `doc.get("herdr-app")`，拉取最新 Space/Tab/分屏树；客户端私有焦点与选区按存活节点安全回退（`View::apply`）。
   - **终端画面重绘**：重连触发 `terminal.attach`，`herdr-core` 将完整当前屏幕与 scrollback 历史重新推送到客户端 VT 引擎重绘（`src/terminal.rs:456`），并可携带 `resumed: true` / `--observe` 避免无意抢占桌面 PTY 尺寸（`herdr-core#456`、`#69`）。
2. **未发送输入草稿保留（区分两层事实）**：
   - **`herdr-core` 服务端 Draft Wait（已核实）**：`herdr-core` 在主机侧提供 `draft_wait = 60`（秒）与 `notes_quiet = 3`（秒）配置（`herdr-core/README.md`）。当用户在终端命令行输入了未发送草稿时，`hc send` 和子 Agent 汇报（parent notes）会自动等待最多 60 秒，避免把系统消息拼进用户的半截命令里。
   - **官方移动端 Compose 盒本地草稿持久化（未见公开证据）**：`herdr.dev/mobile/`、App Store / Google Play 官方说明与 `herdr-app` 公开 Issue 中**均未提及**官方移动端 Compose 盒在切换终端、切后台或断线重连后是否持久化未发送草稿（且因移动端闭源无法查证源码）。同时 `#1076` 表明 iOS 端在回车/语音听写状态切换清空输入框时甚至存在 `NSUndoManager` 异常崩溃。因此，**按 `machine/terminal` 键本地持久化未发送 Compose 草稿（含待发送图片引用）** 是 `anywhere` 值得明确纳入、且体验优于官方基线的关键特性。

---

## 五、桌面专属特性边界（精确剥离清单）

为落实「核心工作流与通知逻辑完全对标官方 App、仅剔除桌面文件驱动 UI/Mod」的范围约束，下表基于 `herdr-app` 源码将所有功能精确切分为三层：

### 5.1 明确剥离项（Desktop-Only Out-of-Scope）

| 类别 | 具体特性与文件/代码证据 | 剥离理由 |
|---|---|---|
| **文件驱动 UI 与布局引擎** | `~/.config/herdr-app/layouts/*.json`、`layouts/.state/`、`layout.switch`/`clone`/`set`/`toggle`/`show`/`hide`/`resize`/`select`/`reset`、内置 `terminals` / `win98` 趣味布局、`window_blur`、透明背景与壁纸、自定义 `corners` 裁切（`src/layout.rs`、`src/layout_sync.rs`、`defaults/layouts/`） | 移动端无本地文件编辑器供 Agent 热改窗口树，应采用原生响应式固定信息架构（手机双 Tab + 平板双栏）。 |
| **JS Mod 运行时与脚本生态** | `gpui-kit` JS VM、`mods/<name>/main.js`、`mod.json`、`mod.open`/`clone`、`herdr-app check`、Mod 侧栏/浮窗/自绘 Toast/自定义 `link_handlers`、`AGENTS.md` & `AGENTS.local.md`、`shared.json`、`frame/` 覆盖层（`src/mods.rs`、`defaults/AGENTS.md`） | 桌面端以无沙箱本地 JS 脚本赋能个性化改造；移动端受系统审核、安全边界与原生性能约束，且官方 Herdr Mobile 同样不支持桌面 Mod（`#1100`、`#1345`）。 |
| **自由多窗格平铺与鼠标桌面交互** | 任意多 Pane 拖拽边框调宽、Pane 四边拖放重组/交换（`pane.resize`/`swap`/`move_pane`）、将 Mod 面板作为 Pane 与终端并排、右键上下文菜单与 `terminal.right_click` 切换、鼠标悬停显示 Pane 按钮、窗口最小化/最大化/macOS 菜单栏/Dock badge（`src/window/pane_drag.rs`、`defaults/mods/menu/main.js`、`src/badge.rs`） | 小屏触摸交互不适配桌面平铺与悬停；改为单终端全屏 + 实时多 Pane 缩略概览（与官方 Herdr Mobile 一致）。 |
| **本地文件与系统托管能力** | 本机 `herdr-core` 安装/热更新托管（`src/core_bin.rs`、`src/update.rs`）、Windows WSL 发行版切换（`src/wsl.rs`）、本地 `keys.json` 全局桌面键位映射、桌面内置 `files` / `changes` 本地目录监听面板（`watchFolder`）、`herdr-app do/ls/status/shot` CLI 控制面、每日匿名遥测（`src/telemetry.rs`） | 手机端不运行本机 `herdr-core` 与本地代码仓库；远端代码浏览/Diff 若未来需要，应作为独立后续需求按需评估而非默认绑入 MVP。 |

### 5.2 必须完整对标项（Core Parity）

1. **协议与状态完全互通**：完整对接 `herdr-core` 的 `hc connect` 帧流协议、`events.subscribe`（含 `missed` 快照追平）、`doc.get`/`doc.set`（`herdr-app` 文档读写并保留未知字段 `rest`）、`herdr.seen=<turn>` 与 `herdr.pinned=1` 标签规范（`docs/labels.md`）、`herdr.space`/`herdr.tab` 归属标签、`hc put` 远端图片上传。
2. **多机纯 SSH 直连**：零中继、零账号；支持本地生成 SSH 密钥、SSH 配置/Tailscale 发现、连上一机级联发现已知远端机，以及明确的分阶段连接错误诊断（避免官方 `#1092` 黑盒报错）。
3. **统一 Agent 状态机与 Inbox**：严格实现 `Needs you` (`blocked`/`error`) > `Done` (`turn > herdr.seen`) > `Working` > `Idle` 四态与置顶排序；Sub-agent 树形归属、计数摘要与状态冒泡规则；支持滑动快捷操作（标已读/未读、置顶、发送 `Esc`）。
4. **Spaces / Tabs / 实时多 Pane 地图**：完整镜像桌面端 Space/Tab/Split 结构，支持新建终端/Space、重命名 Tab、Header 滑切 Pane 与点击查看实时多 Pane 缩略视图；观看使用 observer 模式不改变桌面 PTY 尺寸。
5. **真实终端渲染 + 双模移动输入**：完整 VT 渲染（含主题/深浅色、色彩/Diff、滚回历史、文本选择复制、终端图片）、可定制 Key bar（含控制键 + 常用审批短语宏 + 独立 Enter）、Compose 浮层（多行文本 + 粘贴/相册附图上传 + 语音听写）。
6. **通知与断线恢复基线（并补齐官方短板）**：
   - 对标官方：前台应用内顶部横幅 + Inbox 红色角标 + 声音提示开关 + `herdr.seen` 精确防误消；
   - 补齐官方痛点：强韧的蜂窝网络自动重连与状态追平（解决 `#1349`）、前台/后台连接能耗治理与平台允许范围内的本地通知策略（回应 `#1127`）、以及按终端持久化的 Compose 本地草稿保留。

---

## 六、一手信息源索引

- **官方桌面端仓库**：`https://github.com/herdrdev/herdr-app`（v0.1.18，commit `950da9372f072295030df897a7f3222c2c051854`）
  - `README.md`、`CHANGELOG.md`、`docs/commands.md`、`docs/labels.md`、`docs/mods.md`、`defaults/AGENTS.md`、`defaults/programs.json`、`defaults/keys.json`、`defaults/layouts/main.json`
  - `src/model.rs`、`src/mirror.rs`、`src/mirror_sync.rs`、`src/hc.rs`、`src/window.rs`、`src/terminal.rs`、`src/vt.rs`、`src/settings.rs`、`src/sound.rs`、`src/badge.rs`
  - `defaults/mods/{agents,sheet-side,sheet-tabs,sheet-pane,new-menu,picker,peek,worktree,machine-add,toast,files,changes,menu}/`、`defaults/frame/{settings,palette}/`
- **官方运行时仓库**：`https://github.com/herdrdev/herdr-core`（`README.md`、`#69`、`#266`、`#421`、`#456`）
- **官方网站**：
  - 首页：`https://herdr.dev/`
  - 移动端专页：`https://herdr.dev/mobile/`（截图：`inbox.webp`、`terminal.webp`、`foldable.webp`）
  - 核心运行时页：`https://herdr.dev/core/`
  - 使用指南：`https://herdr.dev/guide/`
  - 隐私声明：`https://herdr.dev/privacy/`
  - 博客：`https://herdr.dev/blog/connecting-the-machines/`、`https://herdr.dev/blog/herdr-0-6-3/`
- **官方应用商店**：
  - Apple App Store：`https://apps.apple.com/us/app/id6828898364`（`dev.herdr.herdr`，含官方 iPhone 7 张 + iPad 4 张截图）
  - Google Play：`https://play.google.com/store/apps/details?id=dev.herdr.app`（`dev.herdr.app`）
- **官方 GitHub Issue 佐证**：`herdrdev/herdr-app` `#120`、`#180`、`#430`、`#634`、`#832`、`#870`、`#914`、`#932`、`#933`、`#953`、`#1076`、`#1092`、`#1096`、`#1100`、`#1127`、`#1168`、`#1173`、`#1223`、`#1232`、`#1260`、`#1282`、`#1311`、`#1345`、`#1349`、`#1405`、`#1454`、`#1498`、`#1577`、`#1616`、`#1628`。
