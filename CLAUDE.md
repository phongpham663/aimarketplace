# HeraMind Marketplace Maintainer Notes

The checkout remains `AIMarketPlace`. The sibling `../HeraMind` checkout is the HeraMind 1.3.3 runtime, not a build dependency. This repository builds native ABI 3 `.nep` packages using the published compatibility dependency `neomind-extension-sdk = "=0.8.0"`. Keep `neomind_extension_sdk::neomind_export!` and the compatibility library names where required by the build. Do not substitute an assumed published HeraMind SDK.

## Source Layout

- `extensions/<id>/Cargo.toml` defines the Cargo package and version; `src/lib.rs` defines the runtime descriptor and behavior. Match the package ID and version across the descriptor, `Cargo.toml`, and source `metadata.json`.
- `extensions/<id>/metadata.json` is source metadata, including `categories`, attribution, and optional runtime hints. Preserve authors, licenses, citations, upstream provenance links, and genuine vendor model URLs. Do not add package download URLs, platform `builds`, or a source `extensions/index.json`.
- `extensions/<id>/frontend/` is optional. `frontend.json` describes exports and the bundle entrypoint. Keep the exported component names and their packaged dashboard registry IDs stable; only labels are free to change.
- `crates/heramind-ext/` is the developer CLI. Run it from the workspace with `cargo run -p heramind-ext -- --help`.
- `dist/heramind/` contains generated packages and snapshots, not source.

## Build and Verify

```bash
make check
./build.sh --single weather-forecast  # or: make build EXT=weather-forecast
```

Use package IDs, not display names. The default command writes to `dist/heramind/packages/` and never installs. Upload the selected `.nep` in HeraMind to test install, command execution, and any dashboard. `--debug` and `--skip-package` are for build-only checks. `--skip-frontend` reuses bundles already built under `frontend/dist/` when packaging. `--heramind` is a legacy no-op; do not use the removed `--dev`, `--yes`, or `--release <version>` options.

`./build.sh` attempts all extensions for the current platform. Linux needs matching system and shared libraries; Windows needs the matching toolchain and DLLs. For CUDA, Jetson, and other accelerator targets, verify native providers, sidecars, and versions on the target. Do not present source-only or build-only results as verified installs.

## Marketplace Staging

Use `./release.sh --base-url <snapshot-root-url> <exact .nep paths>` (Python 3.9+) or `make market BASE_URL=... PACKAGES='...'`. Verify each selected build's OS, architecture, extension ID, version, and any variant. The script stages `dist/heramind/market/main/{extensions,packages}` by default and records hashes for the selected packages. `--output` chooses a fresh destination; `--version` labels the snapshot independently of the package versions.

Treat generated indexes and URLs as output. Staging does not rebuild, bump source versions, publish anything, or modify Git remotes. To test a snapshot, serve its root and set the HeraMind Marketplace source URL (or `HERAMIND_EXTENSION_MARKET_URL` when there is no saved source). Follow [SCRIPTS.md](SCRIPTS.md), not historical upstream release procedures.

## Native and Dashboard Contracts

- Keep `panic = "unwind"` in the workspace profiles. Let the SDK macro generate ABI exports. Keep blocking I/O off the async executor, for example with `spawn_blocking`, and handle bad input without panicking.
- Build dashboard components as UMD with host-provided React/ReactDOM. Match the `frontend.json` entrypoint and export names to the bundle. Use scoped CSS, the host's CSS variables, and `forwardRef` for the root element.
- For direct dashboard API calls, use the HeraMind token keys and unwrap the command payload from `data.result` in the raw response. Do not treat `data` itself as the command result. See the [frontend design guide](EXTENSION_FRONTEND_DESIGN_GUIDE.md).

## References

- [Extension development](EXTENSION_GUIDE.md), [build and staging](SCRIPTS.md), and [dashboard components](EXTENSION_FRONTEND_DESIGN_GUIDE.md).
- [CamThink/NeoMind](https://github.com/camthink-ai/NeoMind) and [NeoMind-Extensions](https://github.com/camthink-ai/NeoMind-Extensions) are upstream source references, not release destinations for this checkout.
