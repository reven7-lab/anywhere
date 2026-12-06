# Anywhere Design System — Signal

## 1. Aesthetic Direction

`anywhere` is a quiet instrument for watching and answering coding agents. **Signal** is a single warm ink: the interface is black, white and grey, and **colour only ever means agent status**. When something is amber, an agent needs you.

### Principles

1. **Colour is information.** Surfaces, text, icons and primary buttons stay neutral. Only these carry hue:
   - status: amber = `Needs you`, green = done, blue = working, red = error or danger;
   - the colour a user picks for a Space, shown as a small swatch.
   Primary actions are solid ink blocks (`accent.button` / `on.accent`), never a brand colour.
2. **No boxes around everything.** Lists are flat rows separated by inset hairlines. Only things that actually float (sheets, menus, inputs, terminal thumbnails, the Jump pill, the Compose panel) get a surface. Grouped settings sit on a quiet `bg.surface` panel (no border in dark mode; a 1px `border.hairline` in light mode so white panels read crisply on warm paper).
3. **Two typefaces, two jobs.** **Inter** carries titles and prose. **JetBrains Mono** carries data: machine and Space names in metadata, ages, counts, keys, branch names and uppercase group labels.
4. **One primary action per screen.** Duplicate entry points are removed.
5. **Accessible by construction.**
   - Every text/fill pairing in both palettes clears WCAG AA 4.5:1; tests assert it.
   - Touch targets are at least `48×48dp`.
   - Status is encoded by shape as well as colour.
   - There is no `BackdropFilter` anywhere.
   - `MediaQuery.disableAnimations` is respected.

---

## 2. Themes and Colour Tokens

The theme preference is `System` (default, follows the device), `Dark` or `Light`. Retired presets (`ink`, `moss`) load as Dark. Terminal colour schemes (Ghostty) are chosen separately.

| Token | Dark | Light |
| --- | --- | --- |
| `bg.canvas` | `#0B0B0A` | `#F7F6F2` |
| `bg.surface` | `#151513` | `#FFFFFF` |
| `bg.surfaceRaised` / `bg.sidebar` (sheets, menus, dialogs) | `#1C1C19` | `#FFFFFF` |
| `bg.surfaceHover` / `nav.indicator` (pressed, selected) | `#262622` | `#ECEAE4` |
| `bg.terminal` | `#0B0B0A` | `#FBFAF7` |
| `border.hairline` | `#262620` | `#E3E1DA` |
| `border.topHighlight` (stronger edge) | `#34342D` | `#D2D0C7` |
| `fg.primary` | `#EDEDE8` | `#1A1A18` |
| `fg.secondary` | `#A3A39A` | `#55544E` |
| `fg.muted` | `#8A8A81` | `#6C6B64` |
| `signal.needsYou` / `signal.needsYouBg` | `#F5A524` / `#2A1F0C` | `#9A5800` / `#FCEFD9` |
| `signal.done` = `signal.positive` | `#3DD68C` | `#1B8752` |
| `signal.working` | `#6CB6FF` | `#2563C9` |
| `signal.danger` | `#FF6B5E` | `#C93A2E` |
| `accent.button` / `on.accent` | `#EDEDE8` / `#0B0B0A` | `#1A1A18` / `#F7F6F2` |
| `badge.fill` / `badge.fg` | `#F5A524` / `#1A1206` | `#9A5800` / `#FFFFFF` |

Space swatches: teal `#2BB5A0`, amber `#E0894A`, indigo `#6E8BF5`, slate `#9A93A8`, moss `#6FAF5F`, rose `#E06C8C`, or a custom hex.

---

## 3. Type, Shape and Components

**Type scale** (`AnywhereTypography`):

| Style | Use | Spec |
| --- | --- | --- |
| `screenTitle` | Screen titles, the `Inbox  Spaces  Machines` switcher | Inter 30/36 w600, -0.6 |
| `title` | Bars, sheets, dialogs | Inter 17 w600 |
| `cardPrimary` | Row primary line | Inter 15 w500 |
| `cardSecondary` | Prose | Inter 13 |
| `caption` | Form helper and hint text | Inter 12.5 |
| `microMeta` | Data | JetBrains Mono 12 w500, tabular |
| `sectionKicker` | Group labels | JetBrains Mono 11 w600, uppercase, +0.8 |

**Shape:**
- Radius 12 for inputs, buttons and thumbnails; 14 for panels; 16 for dialogs; 20 for sheet tops. Full rounding only for status badges and counters.
- Page gutter 20; hairlines are inset to the text's leading edge.
- Rows are at least 56dp tall (52dp for settings rows).

**Status glyphs** (`StatusGlyph`):

| State | Glyph |
| --- | --- |
| Needs you | Amber dot with a soft halo |
| Working | Blue spinning arc |
| Done | Green check (dimmer once read) |
| Idle | Hollow grey ring |

**Buttons:**
- Primary: solid ink, 52dp tall wherever it is the screen's main action.
- Secondary: `bg.surface` fill with no outline.
- Tertiary: text button.
- Danger: `signal.danger` fill with `on.accent` text.

**Inputs:** a filled `bg.surface` field with a hairline edge and a label that is always visible; focus draws the edge in `fg.primary`.

**Group labels:** `InstrumentSectionHeader` upper-cases its label. Inbox labels carry the count (`NEEDS YOU  1`), and the `Needs you` label is amber.

**Settings icons:** monochrome line icons in `fg.secondary`; no coloured tiles.

**Feedback:** ripples are off (transparent splash); pressed rows and buttons show the `bg.surfaceHover` fill.

---

## 4. Screens

1. **Welcome**:
   - Left-aligned editorial page: mono `anywhere` wordmark with a small ink emblem, then the headline `Your agents, wherever you are.` and one line of value.
   - Primary ink `Connect a machine` and text `Try the demo` at the bottom.
2. **Shell (compact)**:
   - There is no bottom navigation. The header title is the switcher: `Inbox  Spaces  Machines` in display type (selected `fg.primary` with a 2px ink underline, others `fg.muted`), with Inbox's amber unread count superscripted.
   - Pages change from the header only. Inbox rows own horizontal swipes for pin and interrupt.
   - Right actions: sort (`arrowUpDown` for priority, `layers` for grouped by Space on Inbox), `+` (Spaces), or Refresh (Machines), plus Settings. In demo mode a `DEMO ×` chip sits under the switcher.
   - A floating **Jump pill** (`Jump to a terminal…  >`) is docked at thumb height on Inbox and Spaces (hidden on Machines).
   - The home pages stay mounted under Overview and Terminal.
3. **Inbox**:
   - Uppercase mono section labels with counts.
   - Flat rows: leading status glyph; task title up to 2 lines (bold while unread or needing you); mono `space · machine` and age; optional `↳ 1 sub-agent · 1 working` line that opens Sub-agent Peek.
   - `Needs you` rows have a 2px amber leading edge.
   - Each status is said once: the `Needs you` pill appears only where the section label is not a status (By-Space mode, Pinned).
4. **Spaces**:
   - Three levels: `Spaces` → `Space` (Pane Overview) → `Terminal`.
   - The list is grouped by machine (`● DEMO-STUDIO  3`, with readiness warnings as amber mono lines). Each row shows a Space swatch, the name, an optional mono branch with `±dirty`, a mono `1 tab · 3 panes` summary, and a trailing amber count, working arc or done check.
   - Tap opens the overview on the active Tab; both the trailing `⋮` button and long-press open the Space menu. Offline machines with no Spaces show an inline `Connect` action, and readiness warnings tap through to `Machines`.
   - Back: a Terminal opened from a Space returns to that Space, and one opened from the Inbox returns to the Inbox.
5. **Space Pane Overview**:
   - Header: back, Space swatch, name, mono branch · machine subtitle, then `+` (new terminal) and the overflow menu.
   - Tabs are underlined text labels with an amber dot for attention: `+` adds one, long-press renames.
   - Proportional live thumbnails, each with a `glyph + name` label and a subtle `⋯` actions button below it. A `Needs you` pane has a 1.5px amber outline; the focused pane carries a 1.5px `fg.primary` outline.
6. **Terminal & Compose**:
   - Left-aligned header: back, the task title (falling back to the pane label), and a mono `program · space` subtitle (using friendly Machine display names) with pane dots; the pane map and grouped overflow menu sit on the right.
   - While a Machine is not `connected`, a quiet inline connection bar sits beneath the header with a spinner (while connecting) or a one-tap `Reconnect` action. While scrolled up in main-screen scrollback, a floating `↓` pill returns to the live bottom.
   - The **Answer strip** shows while the agent needs you: amber `NEEDS YOU` · `1 2 3 esc` · filled amber `Reply`.
   - A flat, docked mono **Key bar** carries the keyboard and Compose buttons in the same strip.
   - **Compose** is a raised panel with a hairline edge and an inverted round send button.
7. **Jump & Command palette, sheets, dialogs**: sheets are raised, with a left-aligned `title` and a drag handle; rows are flat, metadata is mono, and agent state uses `StatusGlyph`.
8. **Settings / Machines & SSH**:
   - Settings is a flat grouped list (`Look`, `Input`, `More`) with monochrome icons and uppercase group labels; machines live in the top-level `Machines` tab (or sidebar footer on expanded screens) rather than inside Settings.
   - Machines & SSH uses a typographic segmented control (`Machines / Jump hosts / Credentials / Import`).
   - Add and Edit open full-screen forms with persistent labels: required fields first, an `Advanced` section collapsed by default.
   - Authentication is a `Sign in with  Password | Key | Ask each time` segmented control. `Password` (the default for new entries) shows a masked field with a show/hide toggle and saves a `user@host` password credential; an edit leaves it unchanged unless retyped. `Key` picks a key credential; `Ask each time` saves nothing.
   - The Credentials list shows a saved password as a label, a `Password` badge and a delete action; its value is never shown.
9. **Foldable sidebar**: the same language. A flat list, uppercase group labels, a `nav.indicator` fill for the selection, and status glyphs instead of tiles.

---

## 5. Copy & Localization

The UI ships in English and Simplified Chinese. Settings → **Language** offers `System` (default: Chinese on a Chinese device, otherwise English), `English` and `简体中文`.

- Every user-visible string lives in `app/lib/l10n/app_en.arb` and `app_zh.arb` and is read with `context.l10n`. Keys are prefixed by area (`inbox*`, `machines*`, `palette*` …); shared words use `common*`, `nav*` and `status*`.
- Counts use ICU plurals or placeholders, never string concatenation.
- Data is never translated: task titles, Space, machine and program names, paths, branches, terminal output and error details from the core.
- Key names (`esc`, `ctrl`, `tab`, `^C`), algorithm names and the `anywhere` wordmark stay as written.
- Chinese copy is plain and short: no "您", no trailing full stop on labels and buttons, and a full-width full stop on sentences. A space separates Chinese from Latin words or numbers (`1 个标签页`, `你的 Agent`).
- Chinese has no uppercase, so uppercase mono group labels show the Chinese as is.
- Every screen is checked at 360dp with 1.3× text in Chinese.

**Terms:**

| English | 中文 |
| --- | --- |
| Inbox / Spaces / Machines | 收件箱 / 空间 / 机器 |
| Needs you · Working · Done · Idle | 待你处理 · 进行中 · 已完成 · 空闲 |
| Space · Tab · Pane | 空间 · 标签页 · 窗格 |
| Pane Overview | 分屏总览 |
| Terminal | 终端 |
| Jump | 跳转 |
| Answer strip · Reply | 作答条 · 回复 |
| Compose · Key bar | 撰写 · 按键栏 |
| Machine · SSH Profile · Jump Host | 机器 · SSH 配置 · 跳板机 |
| SSH Credential · password · key | SSH 凭据 · 密码 · 密钥 |
| Demo | 演示 |
| Agent, Sub-agent, SSH, Git | kept in English: `Agent`, `子 Agent` |

---

## 6. Motion

Motion only says where something came from, where it went, or what changed. All timings come from `Motion.of(context)` (`app/lib/ui/motion.dart`); under reduced motion every duration is zero, the halo stays still, and pages land in place on the first frame.

| Token | Duration | Used for |
| --- | --- | --- |
| `micro` | 120ms | Press feedback, toggles |
| `short` | 200ms | Status changes, fades, the Answer strip, the demo chip, counts, row entrances |
| `medium` | 280ms | Page pushes and back, Inbox ↔ Spaces ↔ Machines |
| `long` | 360ms | Sheets |

- **Curves:** `Motion.enter` (emphasized decelerate) for arrivals; `Motion.exit` (emphasized accelerate) for departures, at 0.75× the arrival duration; `Motion.change` (ease-in-out cubic) for changes in place.
- **Only opacity and transform animate.** A change in size goes through `AnimatedSize`.
- **Pages:** routes and the shell's in-place pages (Space overview, Terminal, pane map) share an X-axis shared-axis fade-through. The new page arrives from 24dp to the right while the old one leaves 24dp to the left; back reverses it. The home pages stay mounted underneath (`SharedAxisStack`).
- **Inbox ↔ Spaces ↔ Machines:** tapping the header moves the pages over 280ms, and the words cross-fade. Inbox rows own horizontal swipes, so there is no swipe paging.
- **Sheets:** rise in 360ms and leave in 270ms.
- **Status glyphs:** cross-fade with a 0.8→1 scale. The `Needs you` halo breathes three times when it appears, then rests. It is the only repeating motion besides the working spinner.
- **Rows:** a newly appearing Inbox or Space row (by key) rises 6dp while it fades in. Rows in one batch start 30ms apart, staggering at most six.
- **Reveal:** the Answer strip and the demo chip rise 8dp and fade in, then leave with a quicker fade. The unread count fades between values.
- **Press:** rows, the Jump pill and the primary button scale to 0.98 while pressed. Ripples are off.
- **Welcome:** wordmark, headline, body and buttons rise in 50ms apart.

---

## 7. Performance & Accessibility Rules

- Wrap live terminal `RenderBox`, animated Kitty frames and spinning arcs in `RepaintBoundary`.
- Zero `BackdropFilter`.
- Use tabular figures for ages, counts, line numbers and diff summaries.
- Respect `MediaQuery.disableAnimations` everywhere: take every duration from `Motion.of(context)`.
- Group labels are `Semantics(header: true)`. Status glyphs carry semantic labels, and icon-only buttons carry tooltips.
