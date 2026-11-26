# HeraMind Marketplace

Build native `.nep` extensions and stage a marketplace for HeraMind 1.3.3. This repository builds independently of the HeraMind runtime checkout and uses native ABI 3.

[中文文档](README.zh.md)

## Build and Install

From the repository root, use Bash, the Rust toolchain pinned in [`rust-toolchain.toml`](rust-toolchain.toml), `jq`, and Python 3.9+. Dashboard builds also require Node.js and npm (CI uses Node.js 22).

```bash
./build.sh --single weather-forecast
```

This builds a `.nep` for the current platform under `dist/heramind/packages/`. It does not install anything. In HeraMind, open **Extensions > Upload Extension** and select the package printed by the build. If a package includes a dashboard component, add it to a dashboard to verify that it loads and can run its commands.

## Stage a Local Marketplace

Staging requires Python 3.9 or later. Pass the exact filenames you want to list. The filename below is an example for Apple Silicon; use the actual version and platform from your build output.

```bash
./release.sh --base-url http://127.0.0.1:8765 \
  dist/heramind/packages/weather-forecast-2.14.1-darwin_aarch64.nep &&
  python3 -m http.server 8765 --bind 127.0.0.1 --directory dist/heramind/market
```

The snapshot contains `main/extensions/index.json`, per-extension metadata, and `main/packages/` with the selected archives. Staging records package hashes without changing source files, publishing a GitHub release, or changing Git remotes. Use `--output` for a new snapshot directory and `--version` to label the catalog independently of the package versions.

As a HeraMind admin, set **Settings > Preferences > Marketplace source URL** to `http://127.0.0.1:8765`, then open **Extensions > Marketplace**. The HeraMind server must be able to reach this URL; use loopback only when it shares the HTTP server's network. When no source is saved, set `HERAMIND_EXTENSION_MARKET_URL` on the HeraMind server instead. Serve the snapshot root, not `main/` or the index file.

## Extension Sources

| Path | Role |
|---|---|
| `extensions/<id>/` | Rust source, source `metadata.json`, and optional dashboard or service |
| `crates/heramind-ext/` | CLI for scaffolding, testing, validating, and packaging extensions |
| `packages/extension-client/` | Shared API client for dashboard command responses |
| `dist/heramind/packages/` | Generated native `.nep` packages |
| `dist/heramind/market/` | Generated marketplace snapshot, staged from selected packages |

Browse [`extensions/`](extensions/) for source projects such as [`weather-forecast`](extensions/weather-forecast/), [`paddle-ocr-vl`](extensions/paddle-ocr-vl/), and [`stream-player`](extensions/stream-player/). Each lives at `extensions/<id>` and is grouped by the `categories` in its source `metadata.json`. There is no source `extensions/index.json` or per-build download URL; the staged marketplace contains only the packages you provide. Use the build and install steps above in place of any upstream-specific commands in individual extension docs.

Source availability is not evidence of a tested package. `./build.sh` attempts to build all extensions for the current platform, including ones with native dependencies. Prefer single-extension builds unless you have the matching libraries and services.

- **Linux:** Build for the target architecture and check the target distribution's C runtime and shared libraries. Video or audio extensions may need FFmpeg or ALSA development packages.
- **Windows:** Use a Bash environment with the matching Rust/MSVC toolchain; verify runtime DLLs and transitive dependencies on the target host.
- **Accelerators:** CUDA, Jetson/JetPack, DeepStream, and other accelerator configurations require compatible drivers, libraries, and sometimes extension-specific build features or sidecars. Validate on the actual device before listing a package.

## Develop

- `make build EXT=weather-forecast` packages one extension; `make check` runs repository checks. See [Scripts and Staging](SCRIPTS.md) for `make market` and build options.
- `cargo run -p heramind-ext -- --help` runs the [developer CLI](crates/heramind-ext/README.md) from the workspace root. See the [extension guide](EXTENSION_GUIDE.md), [dashboard guide](EXTENSION_FRONTEND_DESIGN_GUIDE.md), and optional [Claude Code skill](skill/README.md).
- The workspace uses the published compatibility crate `neomind-extension-sdk = "=0.8.0"`, not a published HeraMind SDK. Keep existing package IDs and dashboard component IDs stable across upgrades; display names are not identifiers.

**Migrating:** HeraMind packaging is now the default. `--heramind` still works but has no effect. The old NeoMind auto-install flow and the `--dev`, `--yes`, and `--release <version>` build options have been removed.

## Attribution and License

Extension sources and the compatibility SDK originate with [CamThink/NeoMind](https://github.com/camthink-ai/NeoMind) and the upstream [NeoMind-Extensions](https://github.com/camthink-ai/NeoMind-Extensions) project. These links document provenance, not HeraMind Marketplace install sources. See [LICENSE](LICENSE) for the repository's MIT license; individual extensions and dependencies retain their declared authors, licenses, and citations.
