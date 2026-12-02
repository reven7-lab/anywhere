# Anywhere Design System — Obsidian Precision & Ceramic Paper

## 1. Aesthetic Direction

`anywhere` embodies **Obsidian Precision** (dark presets: **Graphite**, **Ink**, **Moss**) paired with **Ceramic Paper** (light preset: **Paper**): a precision-crafted mobile & foldable coding-agent instrument where layered optical depth, disciplined jewel-toned signals, and effortless scannability come together with **zero `BackdropFilter` overhead** (60/120fps across Impeller OpenGLES, Vulkan, and SwiftShader).

### Core Visual Principles

1. **Tactile Layered Depth Without Blur**:
   - Dark surfaces step deliberately from deep cool obsidian (`#0C0E14`) → navigation chrome (`#11141C`) → top-lit smoked cards (`#181C26 → #141720`) → raised controls (`#1E2433`) → hover/active (`#262E41`).
   - Every dark card and floating pill carries a crisp `1px` hairline border (`#242A3A`) plus a whisper-subtle top-edge specular sheen (`rgba(255,255,255,0.065)`) so surfaces read like precision bead-blasted aluminum rather than flat gray boxes.
   - Paper Light uses a cool porcelain canvas (`#F2F4F8`) under crisp `#FFFFFF` ceramic cards with soft elevation shadows (`0 2px 10px rgba(15,23,42,0.05)`) and `#DCE2EE` hairlines.
2. **Triangular Semantic Accent Discipline (Zero Hue Collisions)**:
   - **Sapphire Cobalt** (`#3B6BE8` primary CTA with pure white text; `#82ACFF` luminous dark-surface foreground accent; `#2D5FD9` on Paper): primary actions, active navigation, unread `Done` dots, working arcs, and focus rings.
   - **Burnished Amber** (`#FFB547` on `#322414` dark; `#9A4D00` on `#FEF0D8` Paper): `Needs you` agent triage pills, subtle warm card wash + amber-tinted border on urgent cards, and unread attention counters.
   - **Emerald** (`#3DD68C` dark; `#15804B` Paper): connected machines, `Draft saved` indicator, Git `+additions`, and positive confirmations.
3. **Harmonized Seamless Terminal**:
   - The default Graphite terminal canvas is deep **Obsidian Slate (`#121620`)**, harmonized with `#0C0E14` chrome while keeping crisp, vivid Ghostty ANSI syntax colors.
   - Terminal headers float cleanly with a subtle vertical gradient scrim, centered agent/pane title capsule, pane dots, and a double-ringed floating Key Bar pill with balanced page indicators and Compose card focus styling.
4. **Anodized Enamel Space Tiles**:
   - Each Space tile (`36×36dp`, `radius: 10dp`) renders a calibrated diagonal micro-gradient (`+10%` top-left → `-10%` bottom-right) with an inner `0.5px` light ring (`rgba(255,255,255,0.22)`) and bold single-letter monogram (or user-chosen custom emoji).
5. **Ergonomics & Accessibility (WCAG AA >= 4.5:1)**:
   - Every text/background pair, button fill, and badge clears `4.5:1` across all 4 presets.
   - Minimum `48×48dp` touch targets on Android; zero emojis as structural icons (`LucideIcons300` only); `tabular-nums` for counts, ages, and line numbers; full `MediaQuery.disableAnimations` respect.

---

## 2. Color Tokens

| Token | **Graphite** (Default) | **Ink** (OLED Dark) | **Moss** (Calm Slate-Green) | **Paper** (Ceramic Light) |
| --- | --- | --- | --- | --- |
| `bg.canvas` | `#0C0E14` | `#06080D` | `#0B110F` | `#F2F4F8` |
| `bg.sidebar` | `#11141C` | `#0B0E16` | `#101815` | `#FFFFFF` |
| `bg.surface` | `#151923` | `#111520` | `#15201C` | `#FFFFFF` |
| `bg.surfaceRaised` | `#1E2433` | `#1A2030` | `#1F2E28` | `#E9EEF6` |
| `bg.surfaceHover` | `#262E41` | `#232B40` | `#283B33` | `#DDE4F0` |
| `bg.terminal` | `#121620` | `#0B0E15` | `#101714` | `#F6F8FC` |
| `border.hairline` | `#242A3A` | `#1F2536` | `#25362F` | `#DCE2EE` |
| `border.topHighlight` | `#323B52` | `#2C354D` | `#334A40` | `#CBD4E4` |
| `fg.primary` | `#F3F5FA` | `#F5F7FC` | `#EEF6F2` | `#12151D` |
| `fg.secondary` | `#A6B0C3` | `#A2AEC4` | `#9EB5AA` | `#4B5366` |
| `fg.muted` | `#8792A8` | `#8390A8` | `#829B8F` | `#5B6478` |
| `signal.needsYou` | `#FFB547` | `#FFC05C` | `#FFB547` | `#9A4D00` |
| `signal.needsYouBg` | `#322414` | `#332412` | `#322616` | `#FEF0D8` |
| `signal.done` / accent fg | `#82ACFF` | `#82B0FF` | `#6ECBF0` | `#2D5FD9` |
| `accent.button` (white fg) | `#3B6BE8` | `#3866E3` | `#247BA0` | `#2D5FD9` |
| `signal.working` | `#82ACFF` | `#82B0FF` | `#6ECBF0` | `#2D5FD9` |
| `signal.positive` | `#3DD68C` | `#3DD68C` | `#42DC93` | `#15804B` |
| `signal.danger` | `#F87171` | `#F87171` | `#F87171` | `#DC2626` |
| `badge.fill` / `badge.fg` | `#FFB547` / `#191106` | `#FFC05C` / `#181005` | `#FFB547` / `#191206` | `#B45309` / `#FFFFFF` |

---

## 3. Screen Architecture & Visual Craft

1. **Welcome**: Subtle zenith radial atmospheric sheen behind a precision double-ringed `56×56dp` cobalt-accent emblem, crisp editorial typography and one-line value statement (no technology badges), jewel-toned sapphire primary CTA (`Connect a machine`), and smoked top-lit secondary CTA (`Try the demo`).
2. **Inbox**: Title `Inbox` (+ `Demo ×` chip in demo mode) + Settings gear → top-lit Jump bar with subtle `>` command hint + sort toggle → Title-Case section headers with item counts → tactile grouped cards (`Needs you` cards carry a delicate warm amber wash & amber-tinted hairline). Rows use clean non-truncating 2-line hierarchy: Line 1 = full task title + right-aligned status dot/arc (each status is said once: in Priority mode the section header names the bucket, so `Needs you` rows carry an amber dot, not a pill; the pill appears only where the header is not a status — By-Space mode and Pinned); Line 2 = compact Space tag (in Priority mode) + machine + interactive sub-agent pill + right-aligned relative age.
3. **Spaces (Three Levels, Zero Tree Nesting)**: `Spaces` → `Space` (Pane Overview) → `Terminal`.
   - **Level 1 (`Spaces`)**: Machine section headers (`dot + machineId · count`) above grouped flat Space cards: anodized `38×38dp` enamel tile, `space.name` + optional Git branch badge, count summary (`1 tab · 3 panes`, or `worktree · <parent> · …`), trailing status and `›`. Tapping a Space opens its Pane Overview on the active Tab; long-press opens the full Space menu (Files, Changes, Worktrees, Rename, Color, Move, Delete).
   - **Level 2 (`Space` = Pane Overview)**: Tabs live here as capsule pills (tap to switch, long-press to rename, `+` to create). There is no separate Tabs list screen.
   - **Back stack**: `Terminal` opened from a Space → back to that Space; opened from Inbox → back to Inbox; Overview opened from a Terminal → back to the Terminal.
   - **Foldable Sidebar (`ExpandedSidebar`)**: keeps its in-sidebar drill-down (`Spaces` → `Tabs` → `Panes`) because the Terminal stays visible on the right; the `Demo ×` chip sits in its brand header.
4. **Space Pane Overview**: Crisp space header with Space enamel tile + machine/branch subtitle → refined capsule tab pills with subtle border & amber attention indicator → proportional live terminal previews whose headers name the agent (`paneDisplayLabel`: program > custom pane name > `tN`), a refined `1.5px` amber frame + amber dot on `Needs you` panes, and a single docked full-width `+ Terminal` action.
5. **Terminal & Compose**: Harmonized `#121620` Obsidian Slate canvas → subtle top fade header titled with the agent's task (Inbox title; falls back to `paneDisplayLabel`) and a `program · space` subtitle (`space · machine` for plain shells) + crisp pane dots + right Pane Map icon → floating capsule alert banner → amber **Answer strip** above the Key Bar while the agent is `Needs you` (`● Needs you` · `1` `2` `3` `esc` · filled `Reply` that opens Compose; hidden once the agent moves on or Compose is open) → double-ringed pill Key Bar with clearly separated page dots and refined circular Keyboard / Compose triggers → focused Floating Compose Card with emerald `Draft saved` dot, balanced spacing, and sapphire Send circle.
6. **Global Jump & Command Palette**: Elevated bottom sheet with sapphire-focused search bar, sleek `>` mode badge, grouped `Terminals` / `Spaces` / `Machines` visual rhythm with clean tree-indented sub-agent branches, and crisp shortcut pills in `Commands` mode.
7. **Machines & SSH / Unified Diff / Settings**:
   - **Settings → Machines**: listed once, in the top `Machines` group (no duplicate `Machines & SSH` row).
   - **Machines**: Full-width tactile `+ Add SSH Profile` action, clean segmented tab bar, crisp endpoint/route pills, balanced full-width `Connect` / `Edit` action bar with quiet danger icon.
   - **Unified Diff**: Crisp file header with inline `+N -M` stat pills, clean code canvas in harmonized `bg.terminal`, and focused commit bar.
   - **Settings**: Tonal micro-gradient `28×28dp` squircle icon badges with inner highlight rings inside crisp floating grouped cards across Dark and Ceramic Paper themes.

---

## 4. Performance & Accessibility Rules

- Wrap live terminal `RenderBox`, animated Kitty frames, worktree connectors, and spinning working arcs in `RepaintBoundary`.
- Zero `BackdropFilter` anywhere so Impeller OpenGLES/Vulkan and SwiftShader maintain smooth `60/120fps`.
- Use `tabular-nums` for relative ages, counts, line numbers, and diff summaries.
- Respect `MediaQuery.disableAnimations` across all transitions and spinners.
