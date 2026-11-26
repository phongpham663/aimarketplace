# HeraMind Marketplace Deployment

Develop in `AIMarketPlace`; install and verify in the adjacent HeraMind 1.3.3 runtime. Builds do not depend on or write to `../HeraMind`. Use HeraMind to install packages instead of copying libraries or frontend bundles into runtime directories.

## Build and Verify

1. Edit `extensions/<id>/`. Keep the Cargo package name, runtime descriptor ID, and source `metadata.json` ID aligned. Preserve package IDs and dashboard registry IDs when upgrading, and keep the respective versions consistent. Source `metadata.json` describes the extension, not its downloads; staging creates the catalog.
2. Run `make check` locally for the staging tests, frontend adapter tests, and CLI/pilot Rust tests. Node.js 22 is recommended and used in CI. Use `./build.sh --single <id> --debug` or `--skip-package` to compile without a package. Python is not needed for those build-only modes.
3. Build on the target platform or an equivalent build host. Use Python 3.9+ to create `.nep` files and stage catalogs. Use `--skip-frontend` only if a matching bundle already exists, or if the extension has no frontend.

For example, from the `AIMarketPlace` root:

```bash
./build.sh --single weather-forecast
```

The archive goes to `dist/heramind/packages/`. `./build.sh` without arguments attempts all source packages; it does not establish that every extension can build or run on that host. Weather Forecast and PaddleOCR-VL 2.14.1 were built for macOS Apple Silicon. Linux glibc and shared libraries, Windows toolchain and DLLs, and accelerator drivers, provider libraries, and sidecars need separate target validation. See [SCRIPTS.md](SCRIPTS.md) and the [hardware guide](HARDWARE_ACCELERATION.zh.md).

## Install or Update

In HeraMind, open **Extensions > Upload Extension** and select the `.nep` for the server's OS and architecture. Confirm the installed package ID and version, review configuration and required services, and test a representative command and any dashboard components. Check runner logs if the library does not load. A successful build or package validation does not verify runtime behavior.

For an upgrade, keep a copy of the old package and back up user configuration and state first. Upload the newer package with the same ID, or use the Marketplace update UI if it lists that version. Verify configuration, dashboards, and commands after replacement. Do not uninstall just to rebuild or force a version change. If you intentionally uninstall, use HeraMind's UI so it can stop the process and manage its files.

## Stage a Marketplace

Use `./release.sh --base-url <snapshot-root-url> <exact .nep paths>` to stage tested archives together. The script copies the packages, records checksums, and generates the index and per-extension metadata under `dist/heramind/market/main/` by default. Use `--output` for a fresh destination and `--version` to override the catalog label, not package versions. There is no GitHub publication, source rewrite, or remote change in this workflow.

Serve the generated snapshot root at the same URL supplied to `--base-url`. In HeraMind, an admin can set **Settings > Preferences > Marketplace source URL**. With no saved source, set `HERAMIND_EXTENSION_MARKET_URL` on the HeraMind server instead. If the runtime is remote or containerized, its server must be able to reach that URL; its `127.0.0.1` may not be your development machine. See the [local staging and HTTP server example](SCRIPTS.md#stage-a-snapshot).

## Runtime Files

- `HERAMIND_EXTENSION_DIR` is the installed package directory. Read bundled `models/` or other assets there rather than from the current working directory.
- `HERAMIND_EXTENSION_DATA_DIR` is the writable directory for persistent extension data. The runner still supplies the historical `NEOMIND_EXTENSION_DIR` and `NEOMIND_EXTENSION_DATA_DIR` aliases for existing extensions. Keep user state separate from replaceable package files.
- Local tests may resolve fixtures or models relative to `CARGO_MANIFEST_DIR`; the runtime does not use your Cargo checkout as its model directory. Follow the particular extension's model or service setup and preserve vendor sources and licenses.
