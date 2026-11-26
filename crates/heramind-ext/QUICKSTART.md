# HeraMind 扩展 CLI 快速开始

以下命令从本仓库根目录运行，不要求特定的目录名或 Git 远程仓库。

## 安装 CLI

```bash
cargo install --path crates/heramind-ext
```

也可以不安装，直接用 `cargo run -p heramind-ext -- <命令>`。

## 创建和测试

```bash
heramind-ext new my-extension
cargo check -p my-extension
heramind-ext test --path extensions/my-extension
heramind-ext validate --path extensions/my-extension
```

`new` 只提供基础原生扩展模板，不生成前端。它会创建
`extensions/my-extension/` 下的 `Cargo.toml`、`metadata.json` 和 `src/lib.rs`，
并将扩展加入 Cargo 工作区。

## 打包和检查

```bash
heramind-ext package my-extension

# Apple Silicon 示例，请使用实际输出的文件名
heramind-ext validate --path dist/heramind/packages/my-extension-1.0.0-darwin_aarch64.nep
```

打包调用 `./build.sh --single my-extension`，在 `dist/heramind/packages/`
生成 `heramind-extension-package`（ABI 3），不会自动安装或发布扩展。

模板使用从 crates.io 发布的 `neomind-extension-sdk = "=0.8.0"` 作为 NeoMind
ABI 兼容依赖，并非 HeraMind SDK。不需要另行检出核心仓库。所有命令见
[CLI 说明](README.md)。
