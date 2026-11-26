# HeraMind Extension CLI

`heramind-ext` scaffolds and tests native HeraMind extensions. Run it from
the workspace root with `cargo run -p heramind-ext -- <command>` or install
the CLI locally with `cargo install --path crates/heramind-ext`.

## Commands

| Command | What it does |
|---|---|
| `heramind-ext new <id>` | Create `extensions/<id>/` with `Cargo.toml`, `metadata.json`, and `src/lib.rs`, then add it to the Cargo workspace. |
| `heramind-ext build [--path <dir>] [--release]` | Run `cargo build` for the selected extension. Does not create a `.nep`. |
| `heramind-ext test [--path <dir>] [--verbose]` | Run `cargo test` for the selected extension, optionally showing test output. |
| `heramind-ext validate [--path <dir-or-nep>]` | Check source metadata JSON and run `cargo check`, or inspect a `.nep` with `scripts/test_nep.py`. |
| `heramind-ext package [<id> \| --path <dir>]` | Delegate to `./build.sh --single <id>` from the workspace root. |

Paths default to the current extension directory. From the workspace root,
use `--path extensions/<id>` for source checks and tests, or give `package`
the extension ID directly. Inspect `.nep` files from inside the workspace.
The checkout's folder name and Git remote do not matter.

Packaging creates a local `heramind-extension-package` (ABI 3) under
`dist/heramind/packages/`. It does not install or publish the extension.

## Scaffold

`new` supports one basic native template with a `ping` command, a status
metric, and a test. It does not generate frontend files. The ID is lowercase
kebab-case, starts with a letter, and also serves as the Cargo package name
(`cargo check -p <id>`). The scaffold follows the existing extensions' Cargo
library naming; the packager reads the `cdylib` target from Cargo metadata.

The template pins the published `neomind-extension-sdk = "=0.8.0"` from
crates.io for NeoMind ABI compatibility. This is not a HeraMind SDK and does
not require a separate core checkout.

Keep the source `metadata.json` in sync with `Cargo.toml`, including the
display name and type under `[package.metadata.heramind]`. Source metadata
describes the extension; it does not contain build or download URLs.
