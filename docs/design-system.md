# Anywhere Design System — Fluent Precision Obsidian Instrument

## 1. Aesthetic Direction

`anywhere` blends **Fluent Design 2 (流利设计)** material depth—atmospheric **Mica** ambient layering, **16px Acrylic** translucent floating surfaces, `1px` top specular bevel strokes, and `3×18dp` rounded vertical accent pills—with the calm, low-glare editorial restraint of **Linear** and **Ghostty** and the spatial clarity of **Herdr Mobile** (`herdr.dev/mobile/`).

### Core Visual Principles

1. **Terminal Is the Hero**: In active terminal view, the real PTY canvas occupies `>= 78%` of vertical space with a clean `8dp` horizontal breathing inset so glyphs never kiss the bezel. Chrome recedes into quiet `16px` Acrylic glass surfaces and specular bevel rims.
2. **Mica & Acrylic Material Depth**: Root screens (`Welcome`, `Inbox`, `Spaces`, `Overview`, `Settings`, `Machines`, and the `304dp` Foldable rail) and docked bars (Demo banner, Terminal header, Overview header) use lightweight translucent **Mica** surfaces with `1px` specular bevels. Transient floating overlays (`Twin-Pill` nav, Floating Compose card, and modal sheets) use `16px` **Acrylic** (`BackdropFilter`) with `1px` `border.topHighlight` specular rims and soft dual-layer elevation shadows; avoid placing `RepaintBoundary` around or directly behind `BackdropFilter` so Impeller OpenGLES/Vulkan composites cleanly on mobile GPUs.
3. **Signal-Only Saturation & Fluent Accent Pills**: ~92% of the interface uses calibrated neutral surfaces and crisp typographic contrast. Color saturation is strictly rationed to **four agent states** (`3×18dp` rounded vertical accent pills + subtle status washes) and **anodized Space monogram tiles**, so an agent needing approval is recognized in `< 200ms` at a glance.
4. **Zero Emoji as Structural Icons**: Never use system emojis for navigation, buttons, status markers, or settings. All UI icons use **Lucide** vector icons with unified **`1.5px` stroke width** (`LucideIcons300`, outline style for navigation/actions; solid fill only for tiny `6–8dp` semantic status dots). User-chosen Leading Emojis are permitted *only* inside Space identity avatars when explicitly named by the user.
5. **Swiss Typographic Precision**: All timestamps, line numbers, diff counts (`+18 / -4`), badge counters, and certificate TTLs use `tabular-nums` so vertically stacked rows lock cleanly to a grid.
6. **Fluid, Quiet Motion**: Physics-based micro-interactions communicate spatial continuity (`180ms` `Curves.easeOutCubic` sliding `InstrumentSegmentedControl` thumbs, `100ms` sculpted tactile keycap depression + haptics, sheet springs), never decorative bounce or attention-stealing loops.

---

## 2. Color System & Theme Presets

All colors are consumed exclusively through semantic tokens (never hardcoded hex in widgets). All four presets (`Graphite`, `Ink`, `Moss`, `Paper`) are built in from v1 and independently verified for **WCAG AA `>= 4.5:1`** normal text contrast and **`>= 3:1`** icon/control boundary contrast, alongside full Ghostty terminal color scheme import.

| Semantic Token | `Graphite` (Default Dark) | `Ink` (OLED Midnight) | `Moss` (Calm Slate-Green) | `Paper` (Daylight Light) | Usage |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `bg.canvas` | `#0B0C0E` | `#04070E` | `#0B100E` | `#F4F3EF` | Root scaffold & grouped list backdrop |
| `bg.surface` | `#14161A` | `#0D1321` | `#131A17` | `#FFFFFF` | Grouped inset cards, headers, sheets |
| `bg.surfaceRaised` | `#1C1F26` | `#161F33` | `#1C2521` | `#ECEAE3` | Keycaps, search pills, secondary buttons |
| `bg.surfaceHover` | `#242832` | `#1F2B44` | `#24302B` | `#E3E0D7` | Pressed/selected states (no layout shift) |
| `bg.terminal` | `#0E1014` | `#050811` | `#0D1310` | `#FAF9F5` | Default PTY canvas (overridable by Ghostty theme) |
| `bg.glass` | `rgba(22,25,31,0.82)` | `rgba(13,19,33,0.84)` | `rgba(19,26,23,0.84)` | `rgba(255,255,255,0.86)` | Floating Twin-Pill nav, alert banner, Compose card (`blur 16px`) |
| `border.hairline` | `rgba(255,255,255,0.08)` | `rgba(148,163,184,0.14)` | `rgba(212,240,225,0.09)` | `rgba(24,24,27,0.09)` | Card outlines, list dividers, keycap rims |
| `border.topHighlight` | `rgba(255,255,255,0.12)` | `rgba(255,255,255,0.10)` | `rgba(255,255,255,0.10)` | `rgba(255,255,255,0.85)` | Subtle top-edge specular highlight on floating glass pills |
| `fg.primary` | `#F2F4F7` | `#F8FAFC` | `#ECF3EE` | `#16171A` | Titles, Space names, primary labels (`>13:1`) |
| `fg.secondary` | `#A0A7B4` | `#94A3B8` | `#96A89E` | `#52555E` | Agent task titles, subtitles, body metadata (`>6.5:1`) |
| `fg.muted` | `#7A8291` | `#7688A0` | `#76897F` | `#636771` | Section kickers, timestamps, idle state (`>=4.5:1`) |
| `signal.needsYou` | `#F59E0B` | `#FBBF24` | `#F59E0B` | `#B45309` | `blocked` / `error` status, CA cert <24h warning, linger alert |
| `signal.needsYouBg` | `rgba(245,158,11,0.14)` | `rgba(251,191,36,0.15)` | `rgba(245,158,11,0.14)` | `rgba(180,83,9,0.12)` | Amber pill fill & blocked pane overview outline glow |
| `signal.done` | `#3B82F6` | `#60A5FA` | `#38BDF8` | `#2563EB` | Unseen `Done` (`turn > herdr.seen`) dot, active tab indicator, primary CTA |
| `signal.working` | `#8B95A7` | `#94A3B8` | `#8EA69B` | `#52555E` | Quiet rotating arc spinner (pauses under reduced motion) |
| `signal.positive` | `#22C55E` | `#34D399` | `#34D399` | `#15803D` | Connected state, git diff additions (`+`), valid CA cert |
| `signal.danger` | `#EF4444` | `#F87171` | `#F87171` | `#B91C1C` | Inbox red badge, expired CA cert, host key mismatch, git diff deletions (`-`) |

### Space Identity Tile Palette (6 Stable Curated Tones)

Soft, desaturated architectural pigments (never harsh neon) for `36×36dp` (`radius 10dp`) Space monogram tiles:
`Teal #0D9488` · `Terracotta #D97706` · `Cobalt #2563EB` · `Plum #7C3AED` · `Sage #059669` · `Rose #DB2777` (plus custom user-selected colors synced via `doc("herdr-app")`).

---

## 3. Typography & Hierarchy

- **UI Font Stack**: `Inter` (bundled variable weights 400/500/600/700) falling back cleanly to platform CJK sans (`Noto Sans CJK SC` / `PingFang SC`).
- **Terminal & Code Font Stack**: `JetBrains Mono` (bundled, ligatures & Nerd Font glyphs supported, user-configurable in Settings → Look).
- **Scale & Rhythm**:
  - **Screen Title (`Inbox` / `Spaces`)**: `26sp`, Weight `700`, Tracking `-0.025em`, Line-height `1.2`
  - **Section Kicker (`NEEDS YOU` / `DONE` / machine header)**: `11.5sp`, Weight `600`, Tracking `+0.05em`, Uppercase, `fg.muted`
  - **Card Primary (Space name / Sheet title)**: `14.5sp`, Weight `600`, Line-height `1.35`, `fg.primary`
  - **Card Secondary (Agent title / subtitle)**: `13.5sp`, Weight `400`, Line-height `1.4`, `fg.secondary`, single-line ellipsis
  - **Micro Metadata (Machine / Helper summary / Timestamp)**: `12sp`, Weight `500`, `tabular-nums`, `fg.muted`
  - **Terminal & Diff Mono**: default `12sp` (configurable `9–20sp` + `app.zoom_*`), Line-height `1.45`, configurable cell width & minimum contrast

---

## 4. Spatial Rhythm, Layout & Responsive Breakpoints

- **Spacing Grid**: Strict `4dp` base unit (`4 / 8 / 12 / 16 / 24 / 32 dp`). Horizontal outer gutter: `16dp` on phones (`< 720dp`), `20dp` on foldables/tablets (`>= 720dp`).
- **Radius Harmony**:
  - Cards / grouped containers & sheets: `16dp` (nested cards `12dp`)
  - Space monogram tile: `10dp`
  - Keybar keycaps & compact buttons: `8dp`
  - Search bar, status badges, Twin-Pill nav, alert banners: `999dp` (full capsule)
- **Touch Targets & Safe Areas**:
  - Every interactive button/control enforces **`>= 48×48dp` hit area** on Android (`>= 44×44pt` on iOS), expanding hit padding transparently when visual icon chrome is `32–36dp`.
  - Full edge-to-edge rendering respecting top status bar / cutout insets, bottom gesture indicator, and live IME keyboard inset (`viewInsets.bottom`).
  - Scrollable lists always include bottom clearance (`>= 96dp`) so final rows are never trapped behind the floating Twin-Pill bar.
- **Two Responsive Layout Classes**:
  - **Compact Portrait (`< 720dp`, Phone)**: Floating frosted Twin-Pill bottom bar (`Inbox` + `Spaces`); entering any terminal transitions cleanly to full-bleed single-Pane mode (`>78%` canvas height) with no bottom nav bar.
  - **Expanded (`>= 720dp`, Foldable Unfolded / Tablet)**: Persistent `304dp` left dual-zone rail (Search top → `Spaces` tree upper half → `Inbox` lower half → `Settings` & `+ Add machine` pinned footer) beside the full-height right Terminal / Multi-Pane Overview canvas (directly inspired by `herdr.dev/mobile/foldable.webp`).

---

## 5. Signature Components & Interaction Polish

1. **Floating Alert Banner**: Slides in `8dp` below top safe area as a frosted glass capsule with a `1px` amber/cobalt tint border (`220ms` ease-out-cubic), never pushing terminal rows downward (zero CLS). Tapping jumps straight to the alerting Agent.
2. **Inbox Rows & Swipe Detents**: High-density 2-line rows inside grouped inset cards (`1px` inset dividers). Right-swipe reveals Pin / Mark Unread with a tactile `selectionClick` detent; left-swipe reveals Interrupt (`Esc`) with amber/red confirmation detent (`mediumImpact`). All swipe actions also have accessible long-press / overflow menu alternatives.
3. **Terminal Header & Pane Navigation**: Compact `48dp` bar: left circular back button, center 3-line micro-stack (`Title` / `Space · Machine` / animated active pill pagination dots `▬ · ·` with horizontal swipe gesture to switch sibling panes), right actions for Observer/Fit Phone indicator, Multi-Pane Overview map icon (mini live layout icon glowing amber when a sibling pane is `Needs you`), and Files/Changes/Search menu.
4. **Tactile Key Bar & Floating Compose Card**:
   - Key bar sits flush above the safe area or soft keyboard: scrollable crisp keycaps with subtle `1px` top highlight, visually separating **control keys** (`esc`, `^C`, `tab`, `⇧tab`, directional pad) from **accent-tinted macros** (`1`, `yes`, `/new`, dedicated `↵`). Two circular trailing buttons toggle Direct Keyboard and Compose.
   - Compose floats as a frosted rounded card leaving `~50%` of the terminal diff visible above; displays photo attachment thumbnails with `×`, subtle "Draft saved" micro-status, Voice Dictation waveform pill, and cobalt send button.
5. **Motion & Performance Rules (Flutter)**:
   - Wrap Terminal `RenderBox`, animated Kitty frames, and working spinners in `RepaintBoundary` to guarantee `60/120fps` isolation.
   - Standard timing tokens: press feedback `100ms`, panel/sheet enter `240ms` (`Curves.easeOutCubic`), exit `180ms` (`Curves.easeInCubic`), pane swipe spring (`stiffness: 380, damping: 32`).
   - Respect `MediaQuery.disableAnimations`: disable spring bounces, spinners switch to static activity indicator, transitions degrade to instant/short fade.

---

## 6. UI Delivery Gate (Pre-Merge Checklist)

Every UI PR or slice (M2–M7) MUST verify:
- Zero emojis used as UI/navigation/status icons (Lucide `1.5px` SVG only).
- All 4 theme presets (`Graphite`, `Ink`, `Moss`, `Paper`) checked independently for contrast `>= 4.5:1` and visible borders/dividers.
- All interactive touch targets `>= 48dp`, zero content hidden behind system bars/IME, zero gesture conflicts with Android predictive back swipe.
- Verified in both portrait phone (`390×844` / AVD phone) and unfolded foldable/tablet (`>= 720dp`) layouts, plus `disableAnimations` / large font scale.
