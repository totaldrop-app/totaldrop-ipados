<!-- SPDX-FileCopyrightText: 2026 The TotalDrop Contributors -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/totaldrop-app/totaldrop/main/docs/assets/lockup-dark.svg">
  <img src="https://raw.githubusercontent.com/totaldrop-app/totaldrop/main/docs/assets/lockup-light.svg" alt="TotalDrop" width="220">
</picture>

# TotalDrop for iPadOS

**Native Swift 6 and SwiftUI iPadOS client with multitasking, Drag & Drop, and keyboard shortcuts.**

[![CI](https://img.shields.io/github/actions/workflow/status/totaldrop-app/totaldrop-ipados/ci.yml?branch=main&style=flat-square&label=CI&labelColor=09090B&color=27272E)](https://github.com/totaldrop-app/totaldrop-ipados/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-GPL--3.0--or--later-27272E?style=flat-square&labelColor=09090B)](REUSE.toml)
[![Kanban](https://img.shields.io/badge/Kanban-Project%20%231-27272E?style=flat-square&labelColor=09090B)](https://github.com/orgs/totaldrop-app/projects/1)

[totaldrop.app](https://totaldrop.app) · [Organization Profile](https://github.com/totaldrop-app) · [Core Protocol & ADRs](https://github.com/totaldrop-app/totaldrop-core) · [Governance](https://github.com/totaldrop-app/.github/blob/main/GOVERNANCE.md)

</div>

---

> **Status: Migrated from `totaldrop-ios-tvos`** — This repository holds **TotalDrop for iPadOS**, split out of [`totaldrop-app/totaldrop-ios-tvos`](https://github.com/totaldrop-app/totaldrop-ios-tvos) at commit [`1e5672d`](https://github.com/totaldrop-app/totaldrop-ios-tvos/commit/1e5672d8513dc3383bd02701593cefa53cb908ff) with its git history preserved ([totaldrop-ios-tvos#19](https://github.com/totaldrop-app/totaldrop-ios-tvos/issues/19)). Work is tracked via Issues and the [TotalDrop Organization Kanban Board](https://github.com/orgs/totaldrop-app/projects/1).

## Scope & Architecture

- **Category:** Apple Tablet
- **Technology Stack:** Swift 6, SwiftUI (NavigationSplitView, Stage Manager, Split View, Drag & Drop, Pointer & Keyboard), Rust C ABI XCFramework (`totaldrop-core`)
- **Cryptographic Boundary:** All cryptography (`CPace`, `Noise XXpsk3` + `ML-KEM-768`, `ChaCha20-Poly1305 STREAM`, `BLAKE3`, Ghost Ring `Ed25519 + ML-DSA-65`) and wire parsing reside strictly in [`totaldrop-core`](https://github.com/totaldrop-app/totaldrop-core) with `unsafe_code = "forbid"`.
- **35-Language Parity:** User-facing text derives from [`totaldrop-core/l10n/`](https://github.com/totaldrop-app/totaldrop-core/tree/main/l10n) (including 4 RTL languages: `ar`, `fa`, `he`, `ur`).
- **License:** `GPL-3.0-or-later` for the app, SwiftUI package, bridge, and build scripts; `MIT OR Apache-2.0` for the vendored `crates/totaldrop-{core,crypto,proto,l10n}` and localization catalogs (verified automatically via REUSE 3.3 and `./tools/check-spdx.sh`).

## Architecture

| Component | Path | Responsibility |
| --- | --- | --- |
| Protocol, Crypto & Core (vendored) | `crates/totaldrop-{proto,crypto,core,l10n}` | CPace PAKE, QUIC + Noise `XXpsk3` + ML-KEM-768 hybrid handshake, STREAM AEAD chunk framing, BLAKE3 verification, and 35-language ICU localization (`MIT OR Apache-2.0`) |
| Safe Apple Mobile Bridge | `crates/totaldrop-apple-mobile-bridge` | `#![forbid(unsafe_code)]` Rust bridge: Universal Links `/r#<code>` routing, App Group manifests, `BGContinuedProcessingTask` checkpoints, and Dynamic Type `accessibility5` strings |
| iPadOS SwiftUI | `ui-swiftui-ipados/` | Swift 6 `TotalDropIPadOS` package seeded from the shared iOS/iPadOS UI (`SendView`, `ReceiveView`, background lifecycle); iPad-specific adaptive layouts land on top of it |
| Physical iPad Target | `target-ipados-arm64/` | `aarch64-apple-ios` build script, `Info.plist`, `entitlements.plist`, and `build-xcframework.sh` |
| ARM64 iPad Simulator | `target-ipados-sim-arm64/` | `aarch64-apple-ios-sim` build unit for GitHub `macos-15` Apple Silicon runners |
| x86_64 iPad Simulator | `target-ipados-sim-x86_64/` | `x86_64-apple-ios` simulator slice for Intel Macs and universal simulator binaries |
| Packaging Units | `subplatforms/ipados-ipa/{arm64,sim-arm64,sim-x86_64}` | Isolated `ADR 0020` recipes with `SHA256SUMS` and Sigstore provenance |

The shared protocol crates are vendored from [`totaldrop-core`](https://github.com/totaldrop-app/totaldrop-core) exactly as in the former `totaldrop-ios-tvos` workspace, so this repository builds and passes CI on its own.

## Verification

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
cargo deny check
python3 tools/verify-subplatforms.py
./tools/check-spdx.sh
```

Assemble `TotalDropAppleMobileBridge.xcframework` on macOS 15+:

```bash
./target-ipados-arm64/build-xcframework.sh
```

## Isolated Targets & Sub-Platforms

- `subplatforms/ipados-ipa/arm64`
- `subplatforms/ipados-ipa/sim-arm64`
- `subplatforms/ipados-ipa/sim-x86_64`

See [`subplatforms/README.md`](subplatforms/README.md) for isolation rules (`SOURCE_DATE_EPOCH`, `SHA256SUMS`, and Sigstore provenance).

## Roadmap & Active Milestones

1. Port iPadOS adaptive UI, multitasking, Drag & Drop, and keyboard shortcut work from `totaldrop-ios-tvos#11/#12` on top of the migrated `ui-swiftui-ipados` seed.
2. Pin immutable `core-vX.Y.Z` tag and run dedicated iPad Simulator CI matrix on `macos-15`.
3. Validate Split View, Slide Over, Stage Manager, Files integration, and 35-language RTL layouts.

## Contributing & Governance

- All issues, pull requests, commit messages, and reviews run **100% in English** ([ADR 0019](https://github.com/totaldrop-app/totaldrop-core/blob/main/docs/decisions/0019-english-by-default.md)).
- Direct pushes to `main` are forbidden; every change starts from an English Issue and merges via a rebase Pull Request with green `CI` and Co-Maintainer approval (`@ozdil` / `@sadikkuzu`).
- Read [`AGENTS.md`](AGENTS.md), [CONTRIBUTING.md](https://github.com/totaldrop-app/.github/blob/main/CONTRIBUTING.md), [GOVERNANCE.md](https://github.com/totaldrop-app/.github/blob/main/GOVERNANCE.md), and [SECURITY.md](https://github.com/totaldrop-app/.github/blob/main/SECURITY.md).
