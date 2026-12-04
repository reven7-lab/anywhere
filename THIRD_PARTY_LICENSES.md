# Third-Party Licenses & Security Audit Notices

Anywhere (`Apache-2.0`) statically links the following notable third-party components in its Rust native library (`libanywhere_ffi.so`).

---

## EasyTier (`v2.7.1`)

- **Upstream**: https://github.com/EasyTier/EasyTier (tag `v2.7.1`, commit `0d9c52b1`)
- **Crates linked**: `easytier`, `easytier-core`, `easytier-proto` (minimal trimmed feature set: `aes-gcm`, `chacha20`, `dhcp-ipv4`, `smoltcp`/`proxy-smoltcp-stack`, `websocket`; `default-features = false`)
- **License**: **GNU Lesser General Public License v3.0 (LGPL-3.0)**
- **License text**: https://www.gnu.org/licenses/lgpl-3.0.txt
- **Compliance note**: Anywhere itself is open-source (Apache-2.0) and provides full source and build scripts (`scripts/build-android-rust.sh`) so users can modify and relink `easytier` / `easytier-core` inside `libanywhere_ffi.so`.

### Security & Dependency Audit Summary (`v2.7.1` minimal Android build)

1. **Process-level isolation (app-scoped only)**:
   - Runs with `no_tun = true`, zero Android `VpnService` permissions, zero OS-level listeners (`listeners = []`), and zero loopback SOCKS5/RPC ports.
   - Outbound SSH sockets dial exclusively through EasyTier's in-process `DataPlaneTcpStream` (`DataPlaneRoutePolicy::OverlayOnly`, `SmoltcpOnly`), ensuring no other app or OS route is affected.
2. **Hardened EasyTier configuration enforced in `anywhere-core`**:
   - Mandatory AEAD encryption (`enable_encryption = true`; only `aes-gcm`, `aes-256-gcm`, `chacha20` allowed — plaintext and `xor` rejected).
   - `private_mode = true`, `relay_network_whitelist = ""`, `disable_relay_data = true`, `disable_upnp = true`, `enable_magic_dns = false`, `disable_kcp_input = true`, `disable_quic_input = true`, `enable_kcp_proxy = false`, `enable_quic_proxy = false`.
   - Peer URI allowlist (`tcp://`, `udp://`, `ws://`, `wss://` only); `network_secret` stored exclusively in the OS Keystore/CredentialVault (never SQLite or JSON config exports).
3. **Upstream cryptographic caveats & defense-in-depth**:
   - EasyTier's symmetric tunnel key derivation hashes `network_secret` via `std::collections::hash_map::DefaultHasher` (SipHash-1-3), and `wss://` peer transport skips TLS certificate verification (`SkipServerVerification`).
   - Anywhere mitigates both by running standard end-to-end SSH (`russh` with strict TOFU/`known_hosts` host-key verification and Ed25519/password authentication) *inside* the EasyTier overlay and prompting users to use high-entropy network secrets.
4. **`cargo audit` dependency triage (`rust/Cargo.lock`)**:
   - Feature trimming eliminates `openssl`, `zstd`, `quinn`, `tun`, `wireguard`/`boringtun`, `magic-dns`/`hickory-resolver`, `upnp`, `cli`, and `web-client`.
   - Remaining advisories in the lockfile are non-reachable on Android release binaries:
     - `zip 8.6.0` (8 advisories): Windows-only `build-dependency` of `easytier`, not compiled on Android/Linux.
     - `hickory-proto 0.25.2` (16 advisories): DNSSEC/NSEC3/zone-file/SVCB parsers; only the `LowerName` type is referenced in disabled `magic_dns` config code, unreachable at runtime.
     - `curve25519-dalek 4.1.3` (`RUSTSEC-2026-0620`): x86_64 AVX-512 backend only (unreachable on ARM64; SSH itself uses patched `curve25519-dalek 5.1.0`).
