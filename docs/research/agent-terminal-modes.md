# 真实 agent 的终端屏幕与鼠标模式

问题：在全屏程序里，手机上的竖向滑动应该发送滚轮事件还是方向键？

调查日期：2026-12-02。对象版本：`pi` 1.7.0、`codex-cli` 0.171.0、`herdr-core` 0.1.22。Claude Code 没有启动，只查了官方文档。

## 结论

- **pi 和 codex 的默认界面都是"备用屏幕 + 鼠标跟踪 + SGR 编码"**，都不切换 DECCKM。两者都用**滚轮**滚动对话记录；**方向键 ↑/↓ 交给输入框**（翻历史提示词或移动光标），不会滚动对话记录。所以如果把滑动翻译成方向键，就会把历史提示词翻进输入框。
- Claude Code 的 fullscreen 渲染器（新用户默认使用）也是备用屏幕 + 鼠标捕获，滚轮滚动对话；classic 渲染器不使用备用屏幕。
- 三者都支持用 `PgUp` / `PgDn` 滚动对话记录。
- 建议**按终端当前模式决定发什么，不按 agent 区分**（见文末"建议"）。

## 判定方法

1. **原始字节（已验证）**：用 Python `pty` 直接启动 agent（`TERM=xterm-256color`，100×30，回应 DSR / DA1 / OSC 10/11 查询），记录它写出的全部字节，然后用 grep 找 `CSI ? … h/l`。约 8 秒后发 SIGTERM，不提交任何提示词。
2. **herdr-core 内实测（已验证）**：按 `docs/testing.md` 搭一个隔离的 `herdr-core`（`/tmp/anywhere-test-*` 下独立的 `HC_SESSION`、`HC_SOCKET`、`XDG_*`），执行 `hc run --bg <agent>`，在 100×20 的 pty 里用 `hc attach` 接上。接着输入 `!seq 1 150`，这是本地 shell 命令，不调用模型，作用是造出一段长对话记录。然后依次发送 SGR 滚轮上/下各 3 次、`CSI A`/`CSI B`、`PgUp`/`PgDn`，每步之后用 `hc read` 截屏对比。结束后执行 `hc kill`、`server stop`，并删除临时目录。
3. **源码（已核对）**：pi 读本机安装的 `@earendil-works/pi-tui` 1.7.0 `dist/`；codex 读 [openai/codex `rust-v0.171.0`](https://github.com/openai/codex/tree/rust-v0.171.0/codex-rs/tui/src)。
4. **文档**：Claude Code 依据官方 [Fullscreen rendering](https://code.claude.com/docs/en/fullscreen) 页面。

## pi 1.7.0（默认 `tuiMode: "fullscreen"`）

| 模式 | 结果 | 依据 | 状态 |
| :- | :- | :- | :- |
| 备用屏幕 | `?1049h`（不使用 1047/47），退出时 `?1049l` | 原始字节第 0 字节就是 `ESC[?1049h`；`pi-tui/dist/tui-alt-screen.js` 中 `ENTER_ALT_SCREEN = "\x1b[?1049h"` | 已验证 |
| 鼠标跟踪 | `?1000h ?1002h ?1003h`，另有 `?1004h`（焦点事件） | 原始字节；`ENABLE_ALL_MOTION_MOUSE`。检测到 `TMUX`/`ZELLIJ`/`STY` 或 `TERM=tmux*/screen*` 时改用不含 1003 的 `ENABLE_BUTTON_MOTION_MOUSE` | 已验证 |
| SGR 编码 | `?1006h` | 原始字节；`parseWheelEvent` 同时接受 SGR（`CSI < b;x;y M`）和旧式 X10（`CSI M`）滚轮 | 已验证 |
| alternate scroll 1007 | 不设置也不重置 | 原始字节中没有出现 1007；源码中也没有 | 已验证 |
| DECCKM `?1h` | 不切换 | 原始字节中没有 `?1h` 或 `ESC =`；按键表 `up: ["\x1b[A", "\x1bOA"]`，两种编码都接受 | 已验证 |
| 其他 | `?2004h` 括号粘贴、`?7l` 关自动换行、kitty 键盘 `CSI >7u`、`CSI >4;2m`（modifyOtherKeys 兜底）、`?2026` 同步输出 | 原始字节 | 已验证 |
| 滚轮 | 滚动对话视口。上滚 3 次后视口上移，并出现 `↓ Jump to latest message`；下滚 3 次后回到底部 | herdr-core 截屏；`routeWheel` → `ScrollView.scrollBy` | 已验证 |
| ↑/↓ | 交给输入框：第一次 ↑ 把上一条 `!seq 1 150` 调回输入框，对话视口不动；↓ 清回空输入 | herdr-core 截屏；`tui.editor.cursorUp` 默认绑定 `up`；`tui.altScreen.lineUp/lineDown` 默认没有绑定按键 | 已验证 |
| PgUp/PgDn | 每次滚动一页减 4 行 | herdr-core 截屏；`tui.altScreen.pageUp/pageDown` | 已验证 |
| 不使用全屏的模式 | `--tui-mode regular`（或设置 `tuiMode: "regular"`）：没有 1049，也没有任何鼠标模式 | 原始字节 | 已验证 |

## codex 0.171.0（默认 `tui.alternate_screen = "auto"`）

| 模式 | 结果 | 依据 | 状态 |
| :- | :- | :- | :- |
| 备用屏幕 | `?1049h`（不使用 1047/47） | 原始字节；`tui/alternate_screen.rs` 使用 crossterm 的 `EnterAlternateScreen`。`lib.rs` 的 `determine_alt_screen_mode`：`--no-alt-screen` 或 `never` 时关闭；`auto` 下只有"Terminal.app 经 SSH"时关闭 | 已验证 |
| 鼠标跟踪 | `?1000h ?1002h ?1003h`，另有 `?1004h` | 原始字节；`EnablePointerCapture` 写 `\x1b[?1000h\x1b[?1002h\x1b[?1003h` | 已验证 |
| SGR 编码 | `?1006h` | 原始字节；`configure_input` 中写 `\x1b[?1006h` | 已验证 |
| alternate scroll 1007 | 启动时先用 `CSI ?1007$p`（DECRQM）查询；开启鼠标捕获时**显式 `?1007l`**；在备用屏幕里关闭鼠标捕获时**改为 `?1007h`**；离开时恢复查询到的初始值 | 原始字节中依次出现 `?1007$p` 和 `?1007l`；`tui.rs` 的 `EnableAlternateScroll`/`DisableAlternateScroll`；`alternate_screen.rs` 的 `configure_input`/`restore_scroll` | 已验证（`?1007h` 分支只核对了源码） |
| 什么时候不捕获鼠标 | 默认跟随"是否占用屏幕"。Static 类覆盖层、引导页、部分提问框会设为 `MouseCapture::Disabled`；tmux 禁用鼠标时也不捕获。这些情况下 codex 在备用屏幕里开启 1007，由终端把滚轮转换成方向键 | `pager_overlay.rs`（`Overlay::Static(_) => MouseCapture::Disabled`）、`onboarding/onboarding_screen.rs`、`chatwidget/questions.rs`、`tui/tmux.rs` | 源码 |
| DECCKM `?1h` | 不切换 | 原始字节中没有 `?1h` 或 `ESC =` | 已验证 |
| 其他 | `?2004h`、`?1004h`、kitty 键盘 `CSI >7u` / `CSI =5;1u`、`CSI >4;0m`、DSR `CSI 6n`、DA1/DA2 | 原始字节 | 已验证 |
| 滚轮 | 滚动对话记录。上滚后出现 `↓ Back to bottom · esc`；下滚后回到底部 | herdr-core 截屏 | 已验证 |
| ↑/↓ | 交给输入框：↑ 调出上一条 `! seq 1 150`（进入 Shell mode），继续按 ↑ 会翻到更早的历史提示词；对话视口不动 | herdr-core 截屏 | 已验证 |
| PgUp/PgDn | 滚动对话记录一页 | herdr-core 截屏；`app/owned_transcript.rs` 对没有修饰键的 `PageUp`/`PageDown` 的处理 | 已验证 |
| Ctrl+T 对话记录覆盖层 | 在覆盖层里，`↑/↓`、`k/j` 按行滚动，`PgUp/PgDn`、`Space`、`Ctrl+B/F` 按页滚动，`Home/End` 跳到首/尾；覆盖层仍然捕获鼠标 | `keymap.rs` 的 `PagerKeymap` 默认值；`pager_overlay.rs`（`Overlay::Transcript(_) => MouseCapture::Enabled`） | 源码 |
| 不使用全屏的模式 | `--no-alt-screen`（或 `tui.alternate_screen = "never"`）：没有 1049，也没有任何鼠标模式，只有 `?1007$p` 查询 | 原始字节 | 已验证 |

测试注意：codex 启动时可能先弹出"有新版本"的选择框，这时按 Enter 会直接开始自我更新。自动化测试启动 codex 时要加 `-c check_for_update_on_startup=false`。

## Claude Code（只查文档，没有启动）

| 模式 | 结果 | 依据 | 置信度 |
| :- | :- | :- | :- |
| 备用屏幕 | fullscreen 渲染器使用备用屏幕（"draws the interface on the terminal's alternate screen buffer, like `vim` or `htop`"）；classic 渲染器不使用，对话留在原生回滚区 | [Fullscreen rendering](https://code.claude.com/docs/en/fullscreen) | 高 |
| 默认使用哪个渲染器 | 2026-05-06 之后首次使用、并且会拉取 feature flag 的用户默认 fullscreen；其他情况多为 classic。`CLAUDE_CODE_NO_FLICKER=1` 强制 fullscreen；`CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN=1` 或 `CLAUDE_CODE_NO_FLICKER=0` 强制 classic；`/tui fullscreen\|default` 切换；`claude attach` 和后台会话总是 fullscreen | 同上，"Fullscreen by default" 一节 | 高 |
| 鼠标跟踪 | fullscreen 捕获鼠标（点击、拖选、滚轮）；`CLAUDE_CODE_DISABLE_MOUSE=1` 关闭捕获；`CLAUDE_CODE_DISABLE_MOUSE_CLICKS=1` 只保留滚轮 | 同上，"Use the mouse"、"Keep native text selection" 两节 | 高（具体用 1000/1002/1003 中的哪几个，文档没有写） |
| SGR 1006 | 文档没有写 | — | 低（推测使用 SGR，未核实） |
| alternate scroll 1007 | 文档没有写 | — | 未知 |
| DECCKM | 文档没有写 | — | 未知 |
| 滚轮 | 滚动对话记录，每格几行，可用 `CLAUDE_CODE_SCROLL_SPEED` 调整 | 同上，"Scroll the conversation" 一节 | 高 |
| ↑/↓ | 普通提示符视图的滚动键只有 `PgUp/PgDn`（半屏）、`Ctrl+Home/End` 和滚轮，↑/↓ 不在其中；只有在 `Ctrl+O` 打开的对话记录模式里，`↑/↓`、`j/k` 才按行滚动 | 同上 | 中（文档没有直接说普通视图里 ↑/↓ 做什么） |
| 关闭鼠标后 | 键盘滚动（`PgUp/PgDn`、`Ctrl+Home/End`）仍然可用，滚轮不再滚动 | 同上 | 高 |

## herdr-core 中转时的行为（已验证）

- `hc attach` 接上时，herdr-core 会先把整套模式清零：`?1000l … ?1006l ?1015l ?1016l ?2004l ?1l ?66l ?1049l ?1047l ?47l` 等。然后**重放程序当前的模式**：pi 是 `?1049h ?7l ?1000h ?1002h ?1003h ?1004h ?1006h ?2004h`；codex 是 `?1000h ?1002h ?1003h ?1004h ?1006h ?1007l ?2004h ?1049h`。所以 anywhere 只解析 attach 流里的 DECSET/DECRST，就能得到准确的模式状态，不需要另外查询。
- 在 herdr-core 里，agent 看到的环境是 `TERM=xterm-256color`，没有 `TMUX` 等变量，所以 pi 选用 1003（所有指针移动）。
- 通过 attach 写入的 SGR 滚轮字节会原样交给程序，pi 和 codex 都能正确响应。

## 建议

按终端当前模式决定滑动发送什么，与具体是哪个 agent 无关：

1. **鼠标跟踪已开启**（1000/1002/1003 中任一被设置）：**发送滚轮事件**。1006 已设置就用 SGR 编码（`CSI < 64;x;y M` 表示上，`65` 表示下）；没设置就用 X10 编码，坐标超过 223 时不发送。滑动距离换算成多个滚轮事件。pi、codex，以及 fullscreen 下的 Claude Code 默认都属于这种情况。**这时不能改发方向键**，否则会把历史提示词翻进输入框。
2. **处于备用屏幕、没有鼠标跟踪、且 1007 没有被显式重置**：**发送方向键**，`↑` 发 `CSI A`；DECCKM（`?1h`）已设置时发 `ESC O A`。这正是 alternate scroll 的语义。codex 的 Static 覆盖层、引导页，以及 less、man 一类程序会落到这个分支。
3. **处于备用屏幕、没有鼠标跟踪、且 1007 被显式设为 `l`**：不转发滑动（或者只做本地提示）。
4. **在主屏幕**：滚动 anywhere 自己的本地回滚区。pi 的 `--tui-mode regular`、codex 的 `--no-alt-screen`、Claude Code 的 classic 渲染器属于这种情况。

另外：pi、codex、Claude Code 都用 `PgUp/PgDn` 滚动对话记录，可以作为一个可靠的键盘后备方案，比如放在虚拟键盘上。本次观察到的程序都不切换 DECCKM，但方向键编码仍应跟随 DECCKM 状态。
