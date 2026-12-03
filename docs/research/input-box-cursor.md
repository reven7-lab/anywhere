# shell 与真实 agent 的输入框位置和光标状态

问题：用户在手机上点终端时，怎样判断点中的是正在运行的程序的输入框（shell 提示符、agent 输入框）？为此需要查清 bash、`pi`、`codex` 在空闲和忙碌时的光标状态、输入框位置、屏幕模式，以及 Dart 侧每一帧能拿到的光标信息。

调查日期：2026-12-03。对象版本：GNU bash 5.3、`pi` 1.7.0、`codex-cli` 0.171.0、`herdr-core` 0.1.22、libghostty-vt `vt-1.0.2`（commit `573c4a2`）。

## 结论

- **三个程序在等待输入时，终端光标的位置（`viewport_col/row`）都在输入框里正在编辑的那一格**，在忙碌时也是这样（bash 除外，见下文）。但**光标是否可见不能当作判断依据**：pi 默认用 DECTCEM 隐藏真实光标（`?25l`），自己用反色画一个假光标，同时仍把真实光标移到插入点上（这样输入法的候选框能定位）；codex 和 bash 显示真实光标。
- **输入框的行范围要看屏幕内容才能确定，只靠光标推不出来**：
  - bash：没有边框。输入区域从提示符所在行开始，到光标所在行结束；长行自动换行时，上面的行带有 `wrapped` 标记。
  - pi：圆角边框。上边框 `╭…╮` 在第一行输入的上一行，下边框 `╰…╯` 在最后一行输入的下一行；空输入框占 3 行（光标行 −1 到 +1）。
  - codex：没有边框，用一块背景色来表示输入框，上下各留一行同色的空行。第一行输入以 `›` 开头；空输入框也占 3 行（光标行 −1 到 +1）。
  - 两个 agent 的输入框下面都还有 2 行（或更多行）状态栏，状态栏不属于输入框。多行输入时，输入框**向上**扩展，下边缘的位置不变。
- **屏幕和鼠标模式**：bash 在主屏幕，没有开启鼠标跟踪；pi 和 codex 都在备用屏幕（`?1049h`），并开启了 `?1000/1002/1003/1006`。**在 pi 和 codex 里，SGR 鼠标左键点击输入框会把插入点移到点击的位置**（已实测）；在 bash 里，同样的点击字节会被 readline 当作普通字符插入到命令行里（会出现 `0;3;20M` 这样的乱码）。
- **忙碌时**：
  - bash 执行命令时光标仍然可见，但位于命令输出的位置，已经不在提示符上；同时 readline 会关闭括号粘贴（`?2004l`），回到提示符后再打开（`?2004h`）。
  - pi 和 codex 在命令或模型回复运行时，输入框一直显示，光标仍在输入框里，用户可以继续输入（codex 会提示 `tab to queue message`）。
  - 打开选择列表（`/model`）时：pi 把光标移到列表的搜索框里；codex 输出 `?25l`，光标停留在最后绘制的位置（右下角）。
- **Dart 侧每一帧收到的 `FfiCursorState`**：`visible` 就是 DECTCEM（`?25`）；`viewport_col/row` 是光标在当前视口里的位置，光标滚出视口时（在主屏幕往回翻历史）为 `None`；`blinking` 对应 `?12`；`password_input` 永远是 `false`。鼠标模式、`?2004`、备用屏幕之外的其他模式**没有**传给 Dart，只有 Rust 侧能通过 `VtTerminal::mode()` 读到；帧里有 `is_alt_screen`。

## 判定方法

1. **herdr-core 内实测（已验证）**：按 `docs/testing.md` 在 `/tmp/anywhere-test-*` 下搭一个隔离的 `herdr-core`（独立的 `HC_SESSION`、`HC_SOCKET`、`XDG_STATE_HOME`、`XDG_CONFIG_HOME`、`XDG_RUNTIME_DIR`，并设置 `notes = false`）。用 `hc run --bg` 启动 `bash --norc -i`、`pi`、`codex -c check_for_update_on_startup=false`，再从一个 60×20 的 pty 里运行 `hc attach` 接上，经由 attach 输入按键和 SGR 鼠标事件，并把 attach 输出的全部字节记录下来。在每个检查点，把截至当时的字节流喂给 **App 用的同一个 VT**（直接依赖 `rust/crates/anywhere-vt` 写的临时程序：`VtTerminal::new(60,20)` → `write` → `extract_frame_delta` / `mode()`），打印 `CursorState`、各模式状态和带行号的屏幕内容（反色单元格标为 `INV`，有背景色的范围标为 `BG`，自动换行行标为 `WRAPPED`）。结束时执行 `server stop`，并删除临时目录。
2. **源码（已核对）**：libghostty-vt `src/terminal/render.zig`、`modes.zig`、`Terminal.zig`（本地 `.cache/libghostty-vt/.work-vt-1.0.2/ghostty`，commit `573c4a2`）；anywhere 的 `anywhere-vt`、`anywhere-core`、`anywhere-ffi`、`terminal_canvas.dart`；pi 读本机安装的 `@earendil-works/pi-tui` / `pi-coding-agent` 1.7.0 `dist/`；codex 读 [openai/codex `rust-v0.171.0`](https://github.com/openai/codex/tree/rust-v0.171.0/codex-rs/tui/src)。
3. 模型回复：pi 和 codex 都发送了 “Reply with exactly the word ok”，都在约 5 秒内回复了 `ok`，所以“正在流式输出”这一状态也实测到了。

## bash 5.3（`--norc -i`，`PS1='\u@h:\w\$ '`）

| 项目 | 结果 | 状态 |
| :- | :- | :- |
| DECTCEM | 始终是 `?25h`，`visible=true` | 已验证 |
| 光标（空闲） | 位于提示符末尾，例如 `(36,0)` | 已验证 |
| 输入区域 | 从提示符所在行到光标所在行。长命令自动换行后，上一行 `wrapped=true`，光标在下一行（`FfiDirtyRow.wrapped` 已经传给 Dart）。`for …; do` 回车后出现续行提示 `> `：上一行已经提交，只有光标所在行还能编辑 | 已验证 |
| 忙碌（`sleep 5`） | 光标可见，位于下一行行首 `(0,1)`，也就是命令输出会写到的位置；此时 `?2004l`，回到提示符后变回 `?2004h` | 已验证（attach 字节流里有 `ESC[?2004l` / `ESC[?2004h`） |
| 备用屏幕 / 鼠标 | `?1049l`；1000/1002/1003/1006 都没有开启 | 已验证 |
| 点击 | 在没有开启鼠标跟踪时发送 SGR 点击，bash 会把 `0;3;20M0;3;20m` 插入命令行。bash 不支持用点击移动插入点 | 已验证 |
| 往回翻历史 | 执行 `seq 1 40` 后向上滚动 10 行：`viewport_pos=None`；回到底部后是 `(36,19)` | 已验证 |

空闲时的屏幕（`>` 表示光标所在行）：

```
>00|loki@h:/tmp/anywhere-test-8xb5y8ec$
```

输入 70 个字符后：

```
 00|loki@h:/tmp/anywhere-test-8xb5y8ec$ echo xxxxxxxxxxxxxxxxxxx   <WRAPPED>
>01|xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx          cursor (51,1)
```

## pi 1.7.0（默认全屏模式）

| 项目 | 结果 | 依据 | 状态 |
| :- | :- | :- | :- |
| DECTCEM | 始终是 `?25l`，`visible=false`。attach 时 herdr-core 重放的模式里也有 `?25l` | 原始字节 | 已验证 |
| 真实光标 | 虽然隐藏，但每一帧都被移到插入点：`ESC[row;colH` 之后跟 `?25l`。组件在插入点输出 `CURSOR_MARKER`（`ESC _pi:c BEL`），TUI 找到它，再把硬件光标移过去，这样输入法能定位 | `pi-tui/dist/tui.js:63-69`、`tui-alt-screen.js:1565-1571` | 已验证 |
| 假光标 | 在插入点画一个反色单元格（`INV`），它的位置和 `viewport_pos` 一致 | 截屏；`FAKE_CURSOR_START/END`（`tui.js:71-78`） | 已验证 |
| 显示真实光标 | 设置项 `showHardwareCursor`，或环境变量 `PI_HARDWARE_CURSOR=1`，默认关闭 | `pi-coding-agent/dist/core/settings-manager.js:1098`、`settings-schema.js:265` | 源码 |
| 输入框 | `╭─╮` / `│ … │` / `╰─╯`，宽度等于整个终端；文字从第 2 列开始。空输入框：上边框在光标行 −1，下边框在光标行 +1。3 行内容时：上边框在第一行内容的上一行，下边框在最后一行内容的下一行，光标在插入点所在的行（按 ↑ 后光标上移，边框不动）。有内容时下边框右侧显示 `[Copy]` | 截屏 | 已验证 |
| 输入框下方 | 2 行状态栏（目录、上下文用量、模型），不属于输入框 | 截屏 | 已验证 |
| 备用屏幕 / 鼠标 | `?1049h ?1000h ?1002h ?1003h ?1004h ?1006h ?2004h ?7l` | 原始字节 | 已验证 |
| 点击输入框 | SGR 左键 `CSI <0;8;13M`/`m`（对应 0 基 `(7,12)`）把插入点移到 `(7,12)` | 截屏 | 已验证 |
| 忙碌（`!sleep 5`、模型回复） | 输入框不变，光标仍在 `(2,16)`；运行模型时上边框显示 `⠹ Working` 旋转指示 | 截屏 | 已验证 |
| `/` 补全弹窗 | 输入框整体上移，候选列表显示在输入框**下方**、状态栏上方；光标仍在输入框里（输入 `/model` 后光标在 `(8,11)`） | 截屏 | 已验证 |
| `/model` 选择器 | 编辑器被选择器取代；光标（隐藏）移到选择器的搜索框 `>` 上，那里也有反色假光标 | 截屏 | 已验证 |

空闲和三行输入时的屏幕（60×20）：

```
 15|╭──────────────────────────────────────────────────────────╮
>16|│                                                          │   <INV[2..3]> cursor (2,16)
 17|╰──────────────────────────────────────────────────────────╯
 18| /.../                        [░░░░░░░░░░░░] 0.0% · 0/500k
 19| · Corp-regular · deepseek-v4.1-fla...  0 |  0 |  $0.000

 11|╭──────────────────────────────────────────────────────────╮
 12|│ hello hello hello hello hello hello hello hello hello    │
 13|│ hello hello hello hello hello hello hello hello hello    │
 14|│ hello hello hello hello                                  │
 15|│ second line                                              │
>16|│ third line                                               │   <INV[12..13]> cursor (12,16)
 17|╰───────────────────────────────────────────────── [Copy] ─╯
```

## codex 0.171.0

| 项目 | 结果 | 依据 | 状态 |
| :- | :- | :- | :- |
| DECTCEM | 输入框有焦点时是 `?25h`，`visible=true`。每一帧都放在同步输出 `?2026h … ?2026l` 里，先 `?25l` 再绘制，最后把光标移到插入点并 `?25h` | 原始字节（一次会话中有 340 个 `?25h`、140 个 `?25l`） | 已验证 |
| 光标位置来源 | ratatui 绘制时，如果 `chat_widget.cursor_pos(area)` 返回 `Some`，就 `set_cursor_position`；返回 `None` 时 ratatui 隐藏光标 | [`app.rs` L1574-1577](https://github.com/openai/codex/blob/rust-v0.171.0/codex-rs/tui/src/app.rs#L1574-L1577)、[`bottom_pane/mod.rs` L2709](https://github.com/openai/codex/blob/rust-v0.171.0/codex-rs/tui/src/bottom_pane/mod.rs#L2709) | 源码 |
| 假光标 | 没有（屏幕上没有反色单元格） | 截屏 | 已验证 |
| 输入框 | 没有边框，用一块整行背景色表示（本次是 `#41454c`，codex 根据终端背景色算出来，不是固定值）；上下各留一行同色空行；第一行输入以 `›` 开头，文字从第 2 列开始，后续行缩进 2 列。空输入框：光标行 −1 到 +1。3 行内容时：从第一行内容的上一行到最后一行内容的下一行 | 截屏 | 已验证 |
| 输入框下方 | 2 行状态栏；模型运行时，状态栏可能因为显示任务标题而多换一行，输入框整体上移一行（光标从第 16 行变成第 15 行） | 截屏 | 已验证 |
| 备用屏幕 / 鼠标 | `?1049h ?1000h ?1002h ?1003h ?1004h ?1006h ?1007l ?2004h` | 原始字节 | 已验证 |
| 点击输入框 | SGR 左键 `CSI <0;9;13M`/`m`（0 基 `(8,12)`）把插入点移到 `(8,12)` | 截屏 | 已验证 |
| 忙碌（`!sleep 5`、模型回复） | 输入框和光标都保持不变（`(2,16)` 或上移后的 `(2,15)`）；`• Working (Ns • esc to interrupt)` 显示在输入框上方；忙碌时可以继续输入，状态栏会提示 `tab to queue message` | 截屏 | 已验证 |
| `/` 补全弹窗 | 高亮的候选项（蓝色背景）显示在输入框**上方**；光标仍在输入框里 | 截屏 | 已验证 |
| `/model` 选择器 | 选择列表取代输入框，`?25l`，光标停在最后绘制的位置 `(59,19)` | 截屏 | 已验证 |

空闲和三行输入时的屏幕（60×20）：

```
 15|                                                              <BG #41454c>
>16|› Ask Codex to do anything                                     <BG #41454c> cursor (2,16)
 17|                                                              <BG #41454c>
 18|  GPT-6.2-Sol max fast · /tmp/anywhere-test-xdtxub0r
 19|  ← for agents · ? for shortcuts   ⚠ 1 warning · f2 to view

 11|                                                              <BG>
 12|› hello hello hello hello hello hello hello hello hello       <BG>
 13|  hello hello hello hello hello hello hello hello hello       <BG>
 14|  hello hello hello hello                                     <BG>
 15|  second line                                                 <BG>
>16|  third line                                                  <BG> cursor (12,16)
 17|                                                              <BG>
```

## App 侧每一帧能拿到的光标信息

| 字段 | 含义 | 依据 |
| :- | :- | :- |
| `visible` | DECTCEM：`t.modes.get(.cursor_visible)`，模式 25，默认开启 | ghostty `render.zig:1038`、`modes.zig:384`；`anywhere-vt/src/render.rs:126-140` |
| `blinking` | 模式 12（`cursor_blinking`）。三个程序都是 `false` | `render.zig:1039`、`modes.zig:383` |
| `style` | DECSCUSR 设置的光标形状（Bar/Block/Underline/BlockHollow）。本次都是 Block | `render.zig:1036` |
| `viewport_col/row` | 光标在**当前视口**里的 0 基位置。光标所在行不在视口里时（往回翻历史，或者落在 overscan 行）为 `None`；如果往回翻得不多，光标行仍在视口里，就返回按偏移量换算后的行号 | `render.zig:1041-1044, 1173-1196`；实测：bash 向上滚 10 行后为 `None` |
| `password_input` | 永远是 `false`：ghostty 只在完整应用的 `Surface.zig` 里根据本机 termios 设置它，VT 库的 C API 没有提供设置方法；anywhere 也从不设置 | `Terminal.zig:145-148`、`Surface.zig:1464-1467`；在 `rust/crates` 中 grep 不到任何设置它的代码 |
| `wide_tail` | 光标落在宽字符的后半格 | `render.rs:139` |

同一帧里还有：`is_alt_screen`、`scroll_offset`、`total_lines`、`dirty_rows[].wrapped`、每段文字的样式（包括 `inverse` 和 `bg`）。**没有**的是鼠标跟踪模式、`?2004` 和 `?2026`：这些只在 Rust 侧，`terminal.rs` 的 `program_scroll_input` 用 `vt.mode(1000/1002/1003/1006/1007)` 读取。

其他实现细节：

- `TerminalSession::drain_stream` 先把当前收到的全部数据写进 VT，然后提取一帧（`anywhere-core/src/terminal.rs:92-135`），**不检查** `render_held()`（`?2026` 同步输出）。如果一次只收到 codex 一帧的前半段，提取出来的帧可能暂时是 `visible=false`，或者光标停在绘制中途的位置。所以判断时最好容忍单帧的抖动，或者参考 `render_held`。
- Dart 只在 `visible=true` 而且 `viewport_col/row` 都有值时画光标（`app/lib/terminal/terminal_canvas.dart:690-697`）。所以 pi 在手机上看不到 App 自己画的光标，只能看到 pi 画的反色假光标。
- `hc attach` 接上时，herdr-core 先把各种模式重置，再重放程序当前的模式（包括 pi 的 `?25l`）和屏幕。所以中途接上时也能拿到正确的 DECTCEM 状态和光标位置。另外，`hc attach` 客户端自己会打开 `?1004`，因此 bash 的测试里看到的 `?1004h` 不是 bash 设置的。

## 对“是否点中输入框”规则的启示（仅为事实整理，不是决定）

- **用光标位置，不用光标是否可见**：pi 隐藏光标，但光标位置准确；codex 的 `visible=false` 表示当前没有文本输入框获得焦点（例如选择列表）；bash 的光标始终可见，即使正在执行命令。
- **输入框的范围以光标行为中心**：pi 和 codex 空输入框时是光标行 ±1；多行输入时输入框向上扩展，光标可能在其中任意一行。如果规则是“点中的行距离光标行不超过 1”，就会漏掉多行输入的上半部分。可以考虑按屏幕特征向上下扩展：pi 找 `╭`/`╰` 边框，codex 找与光标行背景色相同的连续行，bash 找 `wrapped` 链和提示符行。
- **在 bash 里，光标可见不代表在等待输入**：命令运行时光标在输出位置。`?2004` 是 readline 空闲/忙碌的可靠信号，但目前没有传给 Dart。
- **在开启鼠标跟踪的程序里，点击本身就会移动插入点**：pi 和 codex 都会这样。如果 App 点击时同时弹出输入法并把点击转发给程序，插入点也会跟到点击的位置；在没有开启鼠标跟踪的程序（bash）里不能转发点击，否则会把乱码插入命令行。

## 未覆盖

- 输入内容超过输入框的最大高度（输入框内部开始滚动）的情况，以及中文、emoji 等宽字符输入，都没有测试。
- pi 的 `--tui-mode regular`（主屏幕）和 codex 的 `--no-alt-screen` 没有测试。
- 用的是 60×20 的终端尺寸。行号会随尺寸变化，但“输入框在底部状态栏上方、以光标行为中心”的结构不变。
