# anywhere

English | [简体中文](README.zh-CN.md)

**Cross-platform mobile client for `herdr-core`** — triage AI coding Agents, read what they did, and reply over direct SSH or a single-hop Jump Host.

`anywhere` pairs a Flutter UI (Android phones, tablets, and foldables; iOS scaffold ready) with a Rust core powered by **`libghostty-vt`** for high-fidelity terminal emulation, **OpenSSH CA certificate** authentication, and a quiet single-ink design system (**Signal**) where colour only ever means agent status.

---

## Screenshots

| Welcome | Agent Inbox | Spaces | Space (Pane Overview) |
| :---: | :---: | :---: | :---: |
| ![Welcome](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/welcome.png?raw=true) | ![Inbox](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/inbox.png?raw=true) | ![Spaces](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/spaces.png?raw=true) | ![Space](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/overview.png?raw=true) |

| Answer Strip (Needs you) | Foldable Dual Pane | Remote Diff & Commit | Settings |
| :---: | :---: | :---: | :---: |
| ![Answer strip](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/terminal.png?raw=true) | ![Foldable](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/foldable.png?raw=true) | ![Unified Diff](https://github.com/the-loki/anywhere/blob/verification/spaces-drilldown-screenshots/screenshots/10b_live_remote_diff_commit.png?raw=true) | ![Settings](https://github.com/the-loki/anywhere/blob/verification/i18n-motion-password/redesign/settings.png?raw=true) |


---

## Key Features

- **Unified Agent Inbox**: Aggregates Agents across all connected `Machine`s into **Needs you**, **Done**, **Working**, and **Idle** buckets, each status stated once, priority vs. by-Space sorting, inline `Sub-agent` badges, pinning, and `Settled` archiving.
- **Three-Level Spaces**: Flat `Space` rows grouped by `Machine` (colour swatch or emoji, Git branch & dirty count). `Spaces` → `Space` (live Pane Overview with Tab pills) → `Terminal`; Back returns where you came from. The foldable sidebar keeps an in-sidebar `Spaces` → `Tabs` → `Panes` drill-down beside the live Terminal.
- **Live Multi-Pane Overview**: Proportional live `Terminal` thumbnails for every `Pane` in a `Tab`, with amber highlight framing on blocked Agents, split/close/rename actions, and single-tap dive into full-bleed Terminal view.
- **`libghostty-vt` Terminal Engine**: Full truecolor, CJK/wide-glyph, Kitty graphics protocol, Ghostty theme presets + custom Ghostty config paste/import, Observer vs. Fit Phone attach modes, in-terminal search, Copy Mode selection handles, and clickable file/URL/terminal links.
- **One-Tap Answers**: When an Agent `Needs you`, an amber Answer strip above the Key bar sends `1` / `2` / `3` / `esc` or opens `Compose`, and the Terminal is titled with the Agent's task (`Claude Code · lumen-api`), not a bare pane id.
- **Mobile-First Input**: Swipeable `Key bar` with sticky `Ctrl`/`Alt` modifiers and arrow keys, plus a floating `Compose` card with auto-saved drafts, one-shot image attachment + text delivery, and system/on-device voice dictation.
- **Direct SSH, 1-Hop Jump Host & OpenSSH CA**: Pure-Rust SSH transport supporting 0-hop direct and 1-hop `Jump Host` forwarding, hardware-backed `SSH Credential` vault (Android Keystore) for keys and saved passwords (password or PAM keyboard-interactive sign-in, MFA still asked), OpenSSH user/host CA certificate inspection & validation, `~/.ssh/config` import, and host readiness diagnostics (`loginctl` linger / macOS Full Disk Access).
- **Remote Files, Git Diff & Worktrees**: Browse remote files, inspect syntax-aware unified diffs with inline `+additions`/`-deletions` and dual line-number gutters, stage & commit changes, and create/open/remove Git worktrees directly over `Core`.
- **Global Jump & Command Palette**: Instant fuzzy search across `Terminal`s, tree-indented `Sub-agent`s, `Space`s, and `Machine`s, plus `>` command mode for terminal zoom, theme switching, and workspace actions.
- **System / Dark / Light Themes**: Warm-ink palettes that reserve colour for agent status, verified at `>= 4.5:1` contrast, with zero `BackdropFilter` overhead and full `MediaQuery.disableAnimations` support.
- **English & Simplified Chinese**: Every screen is translated; the app follows the device language, or pick one in Settings → Language.
- **Offline Demo Mode**: Explore Inbox, Spaces, Multi-Pane Overview, Terminal, Compose, Sub-agents, and Diff completely offline via **Try the demo**.

---

## Architecture

```text
app/ (Flutter + Dart UI, Material 3 / LucideIcons300)
  └── flutter_rust_bridge (v2.13)
        └── rust/crates/
              ├── anywhere-ffi       # FRB boundary & snapshot/frame/alert streams
              ├── anywhere-core      # State engine, SQLite store, Demo runtime, remote ops
              ├── anywhere-vt        # Safe Rust wrapper over libghostty-vt (v1.0.2)
              ├── anywhere-ssh       # Direct & 1-hop Jump Host SSH + OpenSSH CA certs
              └── anywhere-protocol  # Plain -> Framed negotiation & OpenRPC 1.3.2 wire codec
```

### Repository Layout

```text
.
├── app/                     # Flutter mobile application (lib/, test/, integration_test/, android/, ios/)
├── rust/                    # Rust workspace (5 crates listed above)
├── scripts/
│   ├── build-libghostty-vt.sh  # Pinned Zig container builder for libghostty-vt static archives
│   └── build-android-rust.sh   # Cross-compiles anywhere-ffi .so libraries into jniLibs/
├── docs/
│   ├── design-system.md     # Signal tokens and screen specs
│   ├── testing.md           # Test layers & isolated herdr-core integration rules
│   ├── conventions.md       # Repository coding & commit conventions
│   └── adr/                 # Architecture Decision Records
├── GLOSSARY.md              # Canonical domain vocabulary
└── flutter_rust_bridge.yaml # FRB code generation configuration
```

---

## Getting Started

### Prerequisites

- **Flutter** (Dart SDK `^3.14.0`)
- **Rust** toolchain (Edition `2024`) + Android targets (`aarch64-linux-android`, `x86_64-linux-android`) for Android builds
- **Android SDK & NDK** (`ANDROID_NDK_HOME` configured) for Android builds/AVD tests
- **Docker** (only needed if rebuilding `libghostty-vt` static archives from source)
- Optional: local **`herdr-core`** (`hc`) binary for isolated integration tests (see [docs/testing.md](docs/testing.md))

### 1. Build `libghostty-vt` & Android Rust Native Libraries

```bash
# Build cached libghostty-vt static libraries (Android arm64-v8a & x86_64)
scripts/build-libghostty-vt.sh

# Cross-compile anywhere-ffi .so libraries into app/android/app/src/main/jniLibs/
scripts/build-android-rust.sh
```

### 2. Run on Android

```bash
cd app
flutter pub get
flutter run
```

Or build a debug APK:

```bash
cd app
flutter build apk --debug
```

---

## Testing

### Rust Core Tests

```bash
cd rust
cargo test
```

### Flutter Analysis & Widget/Unit Tests

```bash
(cd app && flutter analyze)
scripts/flutter-test.sh   # flutter test, temp files kept off /tmp
```

### Release APK

Release builds are signed with the key named in `app/android/key.properties` (git-ignored; `storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Without that file they fall back to the debug key.

```bash
ANDROID_NDK_HOME=~/Android/Sdk/ndk/27.2.12479018 scripts/build-android-rust.sh
(cd app && flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64 \
  --obfuscate --split-debug-info=<symbols-dir-outside-repo>)
```

### Isolated Local `herdr-core` & Android AVD Integration Tests

Integration tests run against a locally installed `herdr-core` inside an isolated temporary directory (`HC_SESSION`, `HC_SOCKET`, `XDG_*` overridden) so your host's default `herdr-core` session is never touched. See [docs/testing.md](docs/testing.md) for the exact isolation requirements and test layers.

---

## Documentation

- [Design System](docs/design-system.md) — Color tokens, optical depth rules, and screen specifications
- [Domain Glossary](GLOSSARY.md) — Canonical terminology (`Machine`, `Core`, `Space`, `Tab`, `Pane`, `Agent`, `Sub-agent`, etc.)
- [Testing Guide](docs/testing.md) — Unit, isolated `herdr-core`, and AVD verification layers
- [Conventions](docs/conventions.md) — Coding and documentation conventions

---

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
