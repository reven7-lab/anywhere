# herdr-core 的尺寸仲裁与历史回放（调研）

对应问题：#67。调研日期 2026-12-02。

- 被测对象：本机 `herdr-core 0.1.22`（`hc --version`），协议 generation 1；客户端 VT 为 `crates/anywhere-vt` 链接的 libghostty-vt `vt-1.0.2`。
- 标记约定：**[实验]** = 本次在隔离环境中实测得到；**[文档]** = 来自 `herdr-core schema` / `herdr-core attach --help` 输出的 OpenRPC 描述或 libghostty 头文件注释；**[源码]** = 来自本仓库代码。
- 实验方法：临时集成测试（未提交）用 `herdr-core connect` 建立多个独立连接，环境变量 `HC_SESSION=anywhere-test-<pid>-<n>`、`HC_SOCKET`、`XDG_STATE_HOME`、`XDG_CONFIG_HOME`、`XDG_RUNTIME_DIR` 全部指向 `/tmp/anywhere-test-<pid>-<n>/`，结束时 `server stop` 并删除目录，没有碰默认 session。PTY 实际尺寸用终端里的 `trap 'stty size >> F' WINCH` 记录，同时对照 `terminal.get` 的 `cols/rows`（两者每一步都一致）。

## 结论速览

| 问题 | 答案 | 依据 |
| --- | --- | --- |
| 1. 两个交互式 attach 尺寸不同 | **最近一次"活跃"的交互式 viewer 说了算**，不是取最小值。新 attach、发 RESIZE、发 FOCUS(true)、发 DATA（按键）都会让该 viewer 变成活跃者，PTY 立即切到它的尺寸 | 实验 |
| 2. 手机 detach 之后 | 会恢复成**仍然连着的另一个交互式 viewer** 的尺寸；连接直接断掉也一样。如果已经没有交互式 viewer（只剩 observe 或无人），PTY 变成默认的 **200x120**，不会回到 `terminal.run` 时给的尺寸。observe 客户端只有在 attach 时带 `resize_notifications: true` 才会收到 RESIZE 帧（随后紧跟一次屏幕重绘）；不带就收不到任何尺寸通知，也收不到重绘 | 实验 + 文档 |
| 3. `history` 语义 | 单位是**物理行**（按 core 当前 PTY 宽度折好的行），参数本身没有上限，实际上限是 core 保留的 scrollback（本次实测约 7400 行短行，`terminal.read` 同时报 `complete: false`）。回放的**不是原始字节**，而是 core 内部 VT 重新序列化出来的画面（硬 `\r\n` 换行）。历史只取主屏幕；alt screen 时先画主屏幕历史再切 alt。observe 和随后的交互式 re-attach 若**都**传 `history>0` 并写进同一个 VT，历史会**重复**；第二次传 `history: 0` 就不会重复 | 实验 + 文档 |
| 4. PTY 变窄后本地 VT 会不会重排 | libghostty 会对主屏幕做 reflow，但只能重排**软换行**。从 attach 首帧回放来的历史全是硬换行，所以这部分只会被再切碎、不会合并回来；直播流里程序自己输出的长行是软换行，可以正常 reflow。alt screen 不 reflow | 实验 + 文档 |

## 1. 两个交互式 attach 的尺寸仲裁

实验步骤（终端用 `size: 100x30` 启动，A/B 用两条独立连接，O 是 observe）：

| 步骤 | 动作 | PTY 尺寸（cols x rows） |
| --- | --- | --- |
| S0 | 只有两个 observe（33x11、34x12） | 100x30（observe 不改尺寸） |
| S1 | A 交互式 attach 120x40（不发 RESIZE 帧） | 120x40 |
| S2 | B 交互式 attach 60x20（不发 RESIZE 帧） | 60x20 |
| S3 | A 发 RESIZE 130x45 | 130x45 |
| S4 | B 发 RESIZE 70x25 | 70x25 |
| S5 | A 发 FOCUS(true) | 130x45 |
| S6b | B 发 DATA `y` | 70x25 |

- **[实验]** 规则是"最近活跃的交互式 viewer 赢"：attach 参数里的 `cols/rows` 本身就会生效（S1、S2 没发 RESIZE 帧），之后谁发 RESIZE、FOCUS(true) 或 DATA，PTY 就切回谁记住的尺寸（S5、S6b）。没有出现取最小值的情况（S3 时 130x45 明显大于 B 的 60x20）。
- **[实验]** FOCUS(false) 不会转移尺寸（M9：A 发 FOCUS(false) 后仍是 R 的 90x22；A 再发 FOCUS(true) 立刻变回 120x40）。
- **[实验]** `resumed: true` 的 attach：如果另一个交互式 viewer 正活跃，它不抢尺寸（M6：A 120x40 活跃时 R 以 90x22 resumed attach，PTY 仍是 120x40）；它发 FOCUS(true) 后立即接管（M7 → 90x22）。如果当时没有别的交互式 viewer，resumed attach 立刻生效（S11 → 90x22）。这与 schema 对 `resumed` 的描述一致。**[文档]** `resumed`："Back after a dropped line: sets the size only once active again."
- **[文档]** `observe`："Watch only: never type or resize."

## 2. detach 之后的尺寸，以及 observe 的通知

| 步骤 | 动作 | PTY 尺寸 |
| --- | --- | --- |
| S6b | A(130x45)、B(70x25) 都在，B 活跃 | 70x25 |
| S7 | B detach | 130x45（回到 A） |
| S8 | B 换新 attach 50x15 并 RESIZE | 50x15 |
| S9 | 直接杀掉 B 所在的 `connect` 进程（模拟断网） | 130x45（回到 A） |
| S10 | A 也 detach，只剩 observe | **200x120** |
| M3 | 另一个终端：唯一的交互式 viewer detach，无人连接 | **200x120** |
| M0 | `terminal.run` 不传 `size` | 200x120 |

- **[实验]** 活跃 viewer 离开（正常 detach 或连接断开）后，PTY 恢复为剩下的交互式 viewer 记住的尺寸。
- **[实验]** 没有交互式 viewer 时，PTY 回落到 200x120，也就是 `terminal.run` 不给尺寸时的默认值，**不会**回到启动时传的 `size`（M1 用 100x30 启动，M3 后变 200x120）。observe 的尺寸不参与仲裁（M4 只有 33x11 observer 时仍是 200x120）。
- **[实验]** observe attach 带 `resize_notifications: true`（`TerminalAttachParams::observer` 默认如此）时，每次 PTY 尺寸变化都会收到 `RESIZE(cols x rows)` 帧，紧接着一帧完整的屏幕重绘 DATA（约 230–370 字节，只有屏幕、不含历史）。attach 时的第一个事件也是 `RESIZE(<当前 PTY 尺寸>)`，然后才是首帧。
- **[实验]** observe 带 `resize_notifications: false` 时，整个过程只收到程序回显的 DATA，**没有 RESIZE 帧，也没有重绘**。
- **[文档]** attach 参数 `resize_notifications`："Observer understands core-to-viewer RESIZE before replacement paints."；`AttachResult.resize_notifications`："True only when the entire path sends RESIZE before replacement paints. False or absent means the observer must track size changes separately."；`events.subscribe` 的事件里也有 `size`。
- **[实验]** 把 RESIZE + 重绘喂进本地 VT（先 `vt.resize` 再写重绘字节）：80→40 后历史行和屏幕行都没有重复，只在 scrollback 与屏幕交界处多出 1 个空行。

## 3. `history` 参数

**[文档]** schema：`history`："Scrollback lines to show first (main screen only)."，类型 `uint`，默认 0，没有声明最大值。`herdr-core attach --help` 同样写 "Scrollback lines to show first (main screen only) [default: 0]"。

数量（80x24 终端，先输出 `line-1..line-3000`）：

| `history` | 首帧字节数 | 首帧里 `line-N` 的范围 |
| --- | --- | --- |
| 0 | 643 | 2984–3000（只有屏幕） |
| 10 | 788 | 2974–3000 |
| 100 | 1778 | 2884–3000 |
| 1000 | 11678 | 1984–3000 |
| 2500 | 27661 | 484–3000 |
| 5000 / 100000 | 32520 | 1–3000（全部） |

- **[实验]** `history=N` 正好是屏幕上方再多 N 行。超过已有历史时返回全部，不报错。
- **[实验]** 上限：输出 `seq 1 60000` 后，`history=10000` 和 `history=1000000` 返回的内容完全一样（66922 字节，约 7400 行，最早为 `n-52599`），`terminal.read lines=1000000` 也只到 `n-52598` 并标 `complete: false`。所以实际上限是 core 自己保留的 scrollback，而不是参数限制。这次是约 7400 行短行；没有验证它是按行数还是按字节/内存算的，长行时行数可能更少。
- **[实验]** 单位是物理行，按 core 当前 PTY 宽度计算：同样 `history=30`，80 列时从 `line-2953` 开始，PTY 改成 40 列后从 `line-2955` 开始（150 字符的长行在 40 列下多占了 2 行）。
- **[实验]** 回放的是 core 内部 VT 重新序列化的画面，不是原始字节：
  - 原始输出 `printf 'abcdef\rXY'`，直播流里有原样的 `abcdef\rXY`，首帧里只有渲染结果 `XYcdef`。
  - 原始 `\e[31mRED\e[0m`，首帧变成 `\e[0m\e[38;5;1mRED\e[0m`。
  - 150 字符长行在 80 列时回放成两行，中间是硬 `\r\n`；PTY 改成 40 列后回放成 4 行，同样是硬 `\r\n`，也就是 core 先 reflow 再输出。
  - 首帧开头固定是 `\x18\e[!p`（CAN + DECSTR 软复位），接着关掉各种鼠标/粘贴/kitty 键盘模式，`\e[?1049l\e[?1047l\e[?47l` 回到主屏幕，然后 `\e[H\e[2J`，再逐行画历史和屏幕，最后定位光标。没有 RIS（`\ec`），所以不会清掉本地 VT 已有的 scrollback。
- **[实验]** 只取主屏幕：终端进入 alt screen（`\e[?1049h`）后再 `history=20` attach，首帧先画主屏幕（20 行历史 + 主屏幕），再发 `\e[?1049h` 画 alt 屏幕内容。写进 libghostty 后停在 Alternate 屏幕，主屏幕历史保留在后台。同一状态下 `terminal.read lines=100` 只返回 `how: "screen"`、`complete: false`。
- **[实验]** 重复问题：用同一个 `VtTerminal(80x24)` 依次写入 observe attach 首帧和交互式 re-attach 首帧：

  | 第一次 | 第二次 | VT 总行数 | 历史中的 `n-59850` 出现次数 |
  | --- | --- | --- | --- |
  | observe `history=200` | 交互式 `history=200` | 225 → 426 | 1 → **2（重复）** |
  | observe `history=200` | 交互式 `history=0` | 225 → 225 | 1 → 1 |
  | observe `history=0` | 交互式 `history=0` | 24 → 24 | 0 → 0 |
  | observe `history=0` | 交互式 `history=200` | 24 → 225 | 0 → 1 |

  原因：首帧从 `\e[H\e[2J` 开始逐行画历史，超过屏幕的部分滚进本地 scrollback；而 libghostty 的 ED2 不会把旧屏幕推进 scrollback（实验：5 行内容后 `\e[H\e[2J`，总行数仍为 5），本地已有的历史也没被清掉，于是第二次的历史被追加了一遍。屏幕本身不会重复。结论：**同一个本地 VT，`history` 只能在第一次 attach 时传，之后的 re-attach 一律传 0**。
- **[源码]** 当前 `anywhere-core` 从不传 `history`：`show_terminal`、`set_fit_phone`、`attach_thumbnail_preview` 都用 `TerminalAttachParams::observer/interactive`，默认 `history: 0`（`rust/crates/anywhere-protocol/src/types.rs`）；`reconnect_session` 显式设置 `resumed = true; history = 0`（`rust/crates/anywhere-core/src/terminal.rs`）。所以现状不会重复，但新建本地 VT 时也拿不到任何历史。

## 4. PTY 变窄后本地 libghostty 是否重排

- **[文档]** `ghostty/vt/terminal.h` 中 `ghostty_terminal_resize`："The primary screen will reflow content if wraparound mode is enabled; the alternate screen does not reflow." `GHOSTTY_TERMINAL_OPT_RESIZE_PULL_SCROLLBACK`（默认 true）决定变宽或行数变多时是否把 scrollback 拉回屏幕。`anywhere-vt` 的 `VtTerminal::resize` 直接调用它，没有改这个选项（`rust/crates/anywhere-vt/src/lib.rs`）。
- **[实验]** 软换行内容：在 80 列 VT 里写 50 行 120 字符（自动换行），总行数 101；resize 到 40 列后变成 151 行，每行正好 3 段；再变宽到 160 列，回到 51 行，第一行长 120。说明主屏幕的 scrollback 会双向 reflow。
- **[实验]** 硬换行内容（每 80 字符一个 `\r\n`）：80 列时 101 行，变宽到 160 列仍是 101 行，不会合并。attach 首帧回放的历史正是这种硬换行，所以：
  - 用 `history` 回放来的历史，PTY 变窄时会被 libghostty 再切成更短的行，变宽时不会合并回来；
  - attach 之后直播流里收到的原始字节保留了软换行，这部分在本地可以正常重排。
- **[实验]** alt screen：80 列写满一行后 resize 到 40 列，第一行被截断成 40 字符，不 reflow。
- **[源码]** 本地 VT 什么时候 resize：Observer 模式下收到 RESIZE 帧时 `drain_stream` 调 `vt.resize`；FitPhone 模式下 `resize_terminal` / `set_fit_phone` 先给 PTY 发 RESIZE，再 resize 本地 VT（`rust/crates/anywhere-core/src/terminal.rs`）。

## 对 anywhere 的影响（推论，未单独验证）

- FitPhone 本质上是"手机成为活跃交互式 viewer"。桌面端只要按一下键或重新获得焦点（FOCUS(true)），PTY 就会切回桌面尺寸，手机这边的 Observer 会收到 RESIZE + 重绘。两端会来回抢尺寸，不是锁定。
- 手机退出 FitPhone（detach 交互式流）后，如果桌面端没有交互式 attach，PTY 会变成 200x120，而不是原来的尺寸。
- 如果以后要给新建的本地 VT 补历史，只在这个 VT 的第一次 attach 传 `history`；`set_fit_phone` 切换模式和 `reconnect_session` 都复用同一个 VT，必须保持 `history: 0`。
