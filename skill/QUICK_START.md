# Skill Quick Start

Install the [Claude Code skill](README.md) from the `AIMarketPlace` root, then ask Claude to create a native HeraMind counter extension with an `increment` command and a metric. The retained manual invocation is `/neomind-extension simple-counter`.

## Scaffold, Build, and Test

```bash
cargo run -p heramind-ext -- new simple-counter
```

The CLI creates and registers `extensions/simple-counter/`. Review the generated `Cargo.toml`, `metadata.json`, and `src/lib.rs`. Use the [counter example](neomind-extension/examples/simple-counter.md) to implement the command and add tests. Keep its package ID and version aligned with the source metadata.

```bash
cargo test -p simple-counter
./build.sh --single simple-counter
```

Upload the `.nep` emitted under `dist/heramind/packages/` in HeraMind's **Extensions > Upload Extension**. Select the extension in HeraMind and run `increment`; the build itself installs nothing. If adding a dashboard component, follow the [frontend design guide](../EXTENSION_FRONTEND_DESIGN_GUIDE.md) and verify the card on an actual dashboard.

For local Marketplace testing, follow [SCRIPTS.md](../SCRIPTS.md). Use explicitly selected `.nep` files and a fresh snapshot directory; staging never publishes.
