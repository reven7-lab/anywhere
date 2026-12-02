# Testing Environment & Local `herdr-core` Isolation

## Local `herdr-core` Runtime

The development host already has `herdr-core` (`hc`) installed locally (e.g. `~/.local/bin/herdr-core`, verified `0.1.22`, protocol generation `1`).

Integration and end-to-end tests MUST test directly against the locally installed `herdr-core` binary rather than requiring a remote server, while keeping the host's live `default` session completely untouched.

## Mandatory Temporary-Directory Isolation

Every test that starts or connects to the local `herdr-core` MUST isolate all runtime state inside a dedicated temporary directory:

1. **Create a short-path temporary root** (for example `/tmp/anywhere-test-<rand>/`) so Unix domain socket paths stay well under the 107-byte `sockaddr_un.sun_path` limit (including `<session>.holder.<8hex>.sock`).
2. **Override all `herdr-core` environment variables** for the test process and any spawned `herdr-core` / `hc` subprocesses:
   - `HC_SESSION=<unique-test-session>` (never `default`)
   - `HC_SOCKET=<tmpdir>/hc.sock`
   - `XDG_STATE_HOME=<tmpdir>/state`
   - `XDG_CONFIG_HOME=<tmpdir>/config`
   - `XDG_RUNTIME_DIR=<tmpdir>/run`
3. **Never touch host state**: tests must never read, mutate, restart, or stop the user's default `herdr-core` session or anything under `~/.config/herdr-core` or `~/.local/state/herdr-core`.
4. **Always tear down cleanly**: send `server.stop` (or `herdr-core stop` with the same env vars) and remove `<tmpdir>` in a guaranteed teardown hook (`Drop` / `trap`) so no `Core` or `Holder` processes leak on pass or failure.

## Test Layers

- **Unit tests (`cargo test` / `flutter test`)**: 100% offline using in-memory seams (`tokio::io::duplex`, `FakeCoreTransport`, `FakeClock`, in-memory SQLite, mock FRB streams).
  - Run the Flutter suite with `scripts/flutter-test.sh` (accepts `flutter test` arguments). It keeps the test compiler's temp files under `app/.dart_tool/test-tmp`: a parallel run needs roughly 600 MiB of temp space, and when `/tmp` is full or quota-limited `flutter test` hangs rather than failing.
- **Local `herdr-core` integration tests**: spawn/connect to the local `herdr-core` binary inside an isolated temp directory to verify real Plain→Framed negotiation, OpenRPC 1.3.2 calls, `doc("herdr-app")` CAS, `events.subscribe`, `terminal.attach` / `observe` / `resumed`, `terminal.put`, and remote `files` / `changes` / `worktree` / `known_agents` flows.
- **Agent integration tests (strict allowlist)**: whenever a test spawns or tests real AI coding agents inside `herdr-core`, test **ONLY `pi` and `codex`** (never launch other CLI agents).
- **Single-hop SSH & AVD tests**: run against the local host (via local/containerized `sshd` + single-hop Jump Host + OpenSSH CA certs bridging to an isolated temp-dir `herdr-core`, and Android AVD `x86_64` reaching the host via `10.0.2.2`).
