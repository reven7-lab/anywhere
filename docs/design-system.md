# Anywhere Design System — Official Herdr Matte Native

## 1. Aesthetic Direction

`anywhere` adopts the official **Herdr Mobile (`dev.herdr.app`) Matte Native** aesthetic: calm, flat, zero-glare matte dark charcoal surfaces (`#111214` / `#16171A` / `#1D1E22`) paired with an edge-to-edge **Atom One Dark / Ghostty Default (`#282C34`)** live terminal canvas, native Android Material 3 docked navigation, and disciplined periwinkle (`#7EA6FF`) and warm amber (`#FFB23F` on `#3D3226`) agent signals.

### Core Visual Principles

1. **Zero Gloss, Zero Noise**: No ambient Mica glows, no bright white top-specular bevel bars, no gradient washes inside cards, no multi-layer drop shadows, and no decorative neon bars. Hierarchy comes strictly from surface step (`#111214` → `#16171A` → `#1D1E22` → `#26282E`), crisp `1px` hairlines (`#2A2B30`), spacing, and typography.
2. **Terminal Is Seamless**: In Terminal view, the header, viewport, and bottom chrome area share the active terminal background (`#282C34` default dark; `#EFF1F5` Paper light) with no harsh horizontal header divider. Chrome recedes into a single centered header (`title` + `space · machine` + pane page dots) and a unified floating pill Key Bar at the bottom.
3. **Instant Agent Triage (`< 200ms`)**:
   - **Needs you**: warm muted amber pill (`#3D3226` fill, `#FFB23F` text) on list rows, and a clean `1.5px` amber outline border on Pane Overview cards.
   - **Done (unread)**: crisp `7dp` periwinkle dot (`#7EA6FF`).
   - **Working**: thin `14dp` periwinkle rotating arc (`#7EA6FF`), frozen when reduced motion is enabled.
   - **Idle**: quiet relative timestamp only.
4. **Single-Letter Flat Space Tiles**: Each Space is identified by a flat `34×34dp` (`radius: 8dp`) rounded square with a single uppercase bold letter (`L`, `T`, `F`) in calibrated solid muted hues (Teal `#22A99A`, Terracotta `#E07A47`, Periwinkle `#5B8DEF`, Violet `#8B74E8`, Emerald `#34B37E`, Rose `#D95F87`), unless the user chose a custom emoji.
5. **Native Android Platform Ergonomics**:
   - Compact phone (`< 720dp`): docked full-width Material 3 bottom navigation bar (`#16171A`) with `Inbox` (soft coral badge) and `Spaces` (4-square grid icon), active pill `#262D3C`.
   - Expanded foldable/tablet (`>= 720dp`): persistent `272dp` left sidebar (`#16171A`) with brand header, recessed search box, expandable `Spaces` tree, `Inbox` list, and flat `Settings` / `+ Add machine` footer beside the live Terminal or Space Pane Overview.
   - Minimum `48×48dp` interactive touch targets, WCAG AA `>= 4.5:1` text contrast across all 4 theme presets, and zero emojis used as structural icons (`LucideIcons300` vector icons throughout).

---

## 2. Color Tokens

### Theme Presets

| Token | **Graphite** (Default) | **Ink** (OLED Dark) | **Moss** (Calm Slate-Green) | **Paper** (Light) |
| --- | --- | --- | --- | --- |
| `bg.canvas` | `#111214` | `#08090C` | `#0F1412` | `#EFF1F5` |
| `bg.sidebar` / `bg.glass` | `#16171A` | `#0E1015` | `#141B18` | `#FFFFFF` |
| `bg.surface` | `#1D1E22` | `#14171F` | `#1B2320` | `#FFFFFF` |
| `bg.surfaceRaised` | `#26282E` | `#1D212D` | `#232E29` | `#E6E9EF` |
| `bg.surfaceHover` | `#2E3038` | `#252A38` | `#2C3A34` | `#DCE0E8` |
| `bg.terminal` | `#282C34` | `#0E1117` | `#161D1A` | `#EFF1F5` |
| `border.hairline` | `#2A2B30` | `#232734` | `#293530` | `#DCE0E8` |
| `fg.primary` | `#F4F4F6` | `#F6F8FC` | `#EFF5F1` | `#18191D` |
| `fg.secondary` | `#A0A2AC` | `#9CA5B8` | `#9BB0A5` | `#525663` |
| `fg.muted` | `#868994` | `#808BA0` | `#82988D` | `#5E6270` |
| `signal.needsYou` | `#FFB23F` | `#FFC15E` | `#FFB23F` | `#B4690E` |
| `signal.needsYouBg` | `#3D3226` | `#3D311E` | `#3A3122` | `#FBEAD2` |
| `signal.done` / accent | `#7EA6FF` | `#7AA8FF` | `#6CC4E8` | `#3B6EE8` |
| `signal.working` | `#7EA6FF` | `#7AA8FF` | `#6CC4E8` | `#3B6EE8` |
| `signal.positive` | `#3DD68C` | `#3DD68C` | `#3DD68C` | `#168A52` |
| `signal.danger` | `#F26D6D` | `#F26D6D` | `#F26D6D` | `#DC2626` |

---

## 3. Screen Architecture

1. **Inbox**: Title `Inbox` + right Settings gear → full-width recessed `Jump to a terminal...` pill (plus quiet sort toggle) → Title-Case section headers (`Needs you`, `Done`, `Working`, `Idle`) → flat grouped `#1D1E22` cards (`radius: 14dp`, inset hairline dividers). Each row displays single-letter tile, inline `space  task` line 1, quiet metadata line 2 (`machine` or `N helpers · M working · machine`), and right-aligned status + relative age. Swipe right to pin/read, swipe left to interrupt (`Esc`), long-press for full row actions.
2. **Spaces**: Title `Spaces` + `+` / Settings gear → machine group headers (`monitor icon + machine name`) → grouped `#1D1E22` cards containing each Space's single-letter tile, name, trailing amber attention count / working arc, and a horizontal row of miniature tab-layout wireframe maps.
3. **Space Pane Overview**: Header `← space-name ⋮` → capsule tab pills (`agents ●`, `docs`, `+`) → proportional live split-pane terminal previews (`#282C34` viewport + compact header strip; `1.5px` amber outline on `Needs you`) → bottom `+ Terminal` and `Rename` buttons.
4. **Terminal & Compose**: Seamless `#282C34` (or active Ghostty palette) canvas → centered header (`←`, `title` + `space · machine` + pane page dots, right Pane Map icon) → floating capsule alert banner (`lumen-api · Flaky test needs you`) → bottom unified rounded pill Key Bar (`#1D1E22`, swipeable pages with dots) + circular Keyboard and Compose buttons. Floating Compose card sits directly above the key bar with attachments, borderless editor, clipboard/paperclip icons, amber Mic circle (`#F2A33C` when listening), and periwinkle Send `↵` circle (`#7EA6FF`).
5. **Global Jump**: Matte `#16171A` bottom sheet with drag handle, clean search input, `Matches` flat result list with `1px` L-branch helper tree lines, and seamless `>` command mode.
6. **Settings**: Native grouped settings cards (`Machines` list + `+ Add machine`, `Look`, `Input`, `More`) with `28×28dp` rounded-square solid colored icon badges and right-aligned value + chevron disclosures opening clean pickers/sub-sheets.
7. **Welcome**: Clean matte `#111214` screen with minimal `56×56dp` `>_` emblem, concise title/subtitle, periwinkle primary `Connect a machine` button, and flat `#1D1E22` `Try the demo` button.

---

## 4. Performance & Accessibility Rules

- Wrap live terminal `RenderBox`, animated Kitty frames, and spinning working arcs in `RepaintBoundary`.
- Avoid `BackdropFilter` on docked chrome or list views so Impeller OpenGLES/Vulkan maintains smooth `60/120fps` even on modest mobile GPUs.
- Use `tabular-nums` for relative ages, counts, line numbers, and diff summaries.
- Respect `MediaQuery.disableAnimations` across all transitions and spinners.
