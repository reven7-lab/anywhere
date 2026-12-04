# Third-Party Licenses & Security Audit Notices

Anywhere (`Apache-2.0`, hosted at `https://github.com/reven7-lab/anywhere`) vendors and statically links the following audited third-party components directly inside `rust/third_party/` so that `rust/Cargo.lock` contains **zero external Git dependencies**.

---

## 1. EasyTier (`v2.7.1`, Audited & Trimmed In-Tree Vendor)

- **In-tree location**: `rust/third_party/easytier/` (`easytier`, `easytier-core`, `easytier-proto`)
- **Upstream base**: https://github.com/EasyTier/EasyTier (tag `v2.7.1`, commit `0d9c52b169dc2112687ddefcf571cd01d383193c`)
- **Features enabled**: `aes-gcm`, `chacha20`, `dhcp-ipv4`, `smoltcp`/`proxy-smoltcp-stack`, `websocket` (`default-features = false`)
- **License**: **GNU Lesser General Public License v3.0 (LGPL-3.0)** (full text preserved at `rust/third_party/easytier/LICENSE`)
- **Compliance note**: Anywhere itself is open-source (Apache-2.0) and ships full vendored source and build scripts (`scripts/build-android-rust.sh`) so users can modify and relink `easytier` / `easytier-core` inside `libanywhere_ffi.so`.

## 2. `tokio-websockets` (`0.13.2`, Audited In-Tree Vendor)

- **In-tree location**: `rust/third_party/tokio-websockets/`
- **Upstream base**: commit `dc9771c7c215882349c3cb328877550a3593df21`
- **License**: **MIT** (full text preserved at `rust/third_party/tokio-websockets/LICENSE`)

---

## Supply-Chain Controls & Security Hardening Summary

1. **Zero external Git dependencies**:
   - Every non-crates.io crate (`easytier`, `easytier-core`, `easytier-proto`, `tokio-websockets`) is vendored inside `rust/third_party/` and referenced strictly by local `path`.
   - `scripts/verify-rust-supply-chain.sh` (automatically invoked by `scripts/build-android-rust.sh` alongside `cargo ... --locked`) fails the build if ANY `git` dependency appears in `rust/**/Cargo.toml` or `rust/Cargo.lock`, if `Cargo.lock` drifts from `Cargo.toml`, or if any trimmed crate (`zip`, `thunk-rs`, `windivert`, `windivert-sys`, `service-manager`, `tun-easytier`, `kcp-sys`) re-enters the lockfile.
   - Trimming eliminated 83 transitive crates including `zip 8.6.0` (8 CVEs) and Windows unverified `protoc` downloads from `easytier-proto/build/main.rs`.
2. **Zero default third-party outbound STUN & anonymous hostname**:
   - `DEFAULT_UDP_STUN_SERVERS`, `DEFAULT_TCP_STUN_SERVERS`, and `DEFAULT_UDP_V6_STUN_SERVERS` are emptied in `rust/third_party/easytier/easytier-core/src/config/mod.rs` and explicitly overridden to empty in `rust/crates/anywhere-core/src/easytier.rs`, ensuring EasyTier never contacts `stun.easytier.cn` or third-party STUN servers by default.
   - Users may optionally configure explicit `host` / `host:port` STUN servers in P2P mode (`txt:` dynamic DNS indirection is rejected; relay-only mode forces all STUN lists empty).
   - `hostname` is fixed to the anonymous placeholder `anywhere-mobile` so the device's real OS hostname is never broadcast to relays or peers.
3. **Process-level isolation & hardened cryptography**:
   - Runs with `no_tun = true`, zero Android `VpnService` permissions, zero OS-level listeners (`listeners = []`), and zero loopback SOCKS5/RPC ports; outbound SSH dials exclusively through in-process `DataPlaneTcpStream` (`DataPlaneRoutePolicy::OverlayOnly`).
   - Mandatory AEAD encryption (`aes-gcm`, `aes-256-gcm`, `chacha20` only), `private_mode = true`, `relay_network_whitelist = ""`, `disable_relay_data = true`, `disable_upnp = true`, `accept_dns = false`, strict `tcp://`/`udp://`/`ws://`/`wss://` peer URI allowlist, and Keystore-only `CredentialVault` secret storage.
   - Standard end-to-end SSH (`russh` with strict TOFU/`known_hosts` verification and Ed25519/password auth) runs inside the overlay, mitigating EasyTier's weak `DefaultHasher` key derivation and `wss://` `SkipServerVerification`.
4. **Remaining `cargo audit` advisories (`rust/Cargo.lock`, 558 crates)**:
   - `hickory-proto 0.25.2` (16 DNSSEC/NSEC3/zone-file/SVCB advisories): only the `LowerName` type is referenced in disabled `magic_dns` config code, unreachable at runtime.
   - `curve25519-dalek 4.1.3` (`RUSTSEC-2026-0620`): x86_64 AVX-512 backend only (unreachable on ARM64; inner SSH uses patched `curve25519-dalek 5.1.0`).
