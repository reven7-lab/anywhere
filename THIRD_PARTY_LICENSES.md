# Third-Party Licenses & Security Audit Notices

Anywhere (`Apache-2.0`, hosted at `https://github.com/reven7-lab/anywhere`) vendors and statically links the following audited third-party components directly inside `rust/third_party/` so that `rust/Cargo.lock` contains **zero external Git dependencies** and **zero precompiled binary blobs**.

---

## 1. EasyTier (`v2.7.1`, Minimal Client-Only In-Tree Vendor)

- **In-tree location**: `rust/third_party/easytier/` (`easytier`, `easytier-core`, `easytier-proto`; 4.8 MB plain-text source, 0 binary blobs)
- **Upstream base**: https://github.com/EasyTier/EasyTier (tag `v2.7.1`, commit `0d9c52b169dc2112687ddefcf571cd01d383193c`)
- **Features enabled**: `aes-gcm`, `chacha20`, `dhcp-ipv4`, `smoltcp`/`proxy-smoltcp-stack`, `websocket` (client-only; `default-features = false`)
- **Trimmed out**:
  - All CLI binaries (`easytier-core`, `easytier-cli`), `clap*`, `rust-i18n`, `sys-locale`, `locales/`, `shellexpand`, `machine-uid`, `git-version`, `chrono`
  - All DNS server / Magic DNS / custom DNS resolver code (`hickory-proto`, `hickory-resolver`, `hickory-client`, `hickory-server`, `magic_dns`, `dns_server`, hardcoded `223.5.5.5`/`180.184.1.1`)
  - External `reed-solomon-erasure` (`lru 0.7.8`, `instant 0.1.13`) replaced with 60-line pure-Rust wire-identical GF(2^8) (`0x11d`) math
  - Server-side WebSocket listener & cert generation (`rcgen`, `forwarded-header-value`, `tokio-websockets/server`, `webpki-roots`)
  - Server/gateway subsystems inside `easytier-core`: `gateway/socks5`, `gateway/port_forward`, `gateway/vpn_portal` runtime, `peers/public_ipv6/provider`, and server-side TCP/UDP/ICMP NAT proxy & wrapped-transport engines (client `DataPlaneTcpStream` overlay & remote subnet-proxy routing preserved)
  - All unused transports & services: TUN (`virtual_nic`, `shared_virtual_nic`), WireGuard (`boringtun`), QUIC (`quinn`, `moka`, `atomic_refcell`), KCP, FakeTCP, UPnP (`igd_next`), RPC/Web client (`rpc_service`, `web_client`, `management`), WASI, Windows platform code & all 12 precompiled Windows binary blobs (`Packet.dll`, `Packet.lib`, `WinDivert*.sys`, `wintun.dll`)
  - Unified crypto stack: upgraded `x25519-dalek` (`2.0.1` -> `3.0.0`, sharing patched `curve25519-dalek 5.1.0`), `aes-gcm` (`0.10.3` -> `0.11.1`), `chacha20poly1305` (`0.10.1` -> `0.11.0`), and switched `rustls`/`tokio-websockets` from `ring` to `aws-lc-rs` (shared with `russh`; neither `ring` nor `chrono` is compiled on Android or Linux)
- **License**: **GNU Lesser General Public License v3.0 (LGPL-3.0)** (full text preserved at `rust/third_party/easytier/LICENSE`)
- **Compliance note**: Anywhere itself is open-source (Apache-2.0) and ships full vendored source and build scripts (`scripts/build-android-rust.sh`) so users can modify and relink `easytier` / `easytier-core` inside `libanywhere_ffi.so`.

## 2. `tokio-websockets` (`0.13.2`, Audited Client-Only In-Tree Vendor)

- **In-tree location**: `rust/third_party/tokio-websockets/` (196 KB plain-text source)
- **Upstream base**: commit `dc9771c7c215882349c3cb328877550a3593df21`
- **Features enabled**: `client`, `rustls-bring-your-own-connector`, `fastrand`, `aws_lc_rs` (`server`, `ring`, and `webpki-roots` disabled)
- **License**: **MIT** (full text preserved at `rust/third_party/tokio-websockets/LICENSE`)

---

## Supply-Chain Controls & Security Hardening Summary

1. **Zero external Git dependencies, zero binary blobs, single unified crypto stack**:
   - Every non-crates.io crate (`easytier`, `easytier-core`, `easytier-proto`, `tokio-websockets`) is vendored inside `rust/third_party/` and referenced strictly by local `path`.
   - `scripts/verify-rust-supply-chain.sh` (automatically invoked by `scripts/build-android-rust.sh` alongside `cargo ... --locked`) enforces: 0 Git deps, 33 permanently banned crates, 0 precompiled binary blobs under `rust/third_party/`, single unified `aes-gcm`/`chacha20poly1305` versions, no `chrono`/`ring` in vendored EasyTier manifests, and strict `--locked` lockfile consistency.
2. **Zero default third-party outbound STUN & anonymous hostname**:
   - `DEFAULT_UDP_STUN_SERVERS`, `DEFAULT_TCP_STUN_SERVERS`, and `DEFAULT_UDP_V6_STUN_SERVERS` are emptied in `rust/third_party/easytier/easytier-core/src/config/mod.rs` and explicitly overridden to empty in `rust/crates/anywhere-core/src/easytier.rs`.
   - Users may optionally configure explicit `host` / `host:port` STUN servers in P2P mode (`txt:` dynamic DNS indirection is rejected; relay-only mode forces all STUN lists empty).
   - `hostname` is fixed to `anywhere-mobile` so the device's real OS hostname is never broadcast.
3. **Process-level isolation & hardened cryptography**:
   - Runs with `no_tun = true`, zero Android `VpnService` permissions, zero OS-level listeners (`listeners = []`), and zero loopback SOCKS5/RPC ports; outbound SSH dials exclusively through in-process `DataPlaneTcpStream` (`DataPlaneRoutePolicy::OverlayOnly`).
   - Mandatory AEAD encryption (`aes-gcm`, `aes-256-gcm`, `chacha20` only), `private_mode = true`, `relay_network_whitelist = ""`, `disable_relay_data = true`, `disable_upnp = true`, `accept_dns = false`, strict `tcp://`/`udp://`/`ws://`/`wss://` peer URI allowlist, and Keystore-only `CredentialVault` secret storage.
   - Standard end-to-end SSH (`russh` with strict TOFU/`known_hosts` verification and Ed25519/password auth) runs inside the overlay.
4. **`cargo audit` status (`rust/Cargo.lock`, 411 crates)**:
   - **0 security vulnerabilities** (`cargo audit` exits 0).
   - 1 informational unmaintained notice (`chrono 0.4.45`, `RUSTSEC-2026-0543`) retained in `Cargo.lock` solely as a `wasm32`-only dependency of `russh-util` — never compiled on Android or Linux.
