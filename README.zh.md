# HeraMind Marketplace

本仓库用于为 HeraMind 1.3.3 构建原生 `.nep` 扩展包并生成市场快照。扩展使用原生 ABI 3，构建不依赖相邻的 HeraMind 源码仓库。

[English Documentation](README.md)

## 构建与安装

在仓库根目录下使用 Bash、[`rust-toolchain.toml`](rust-toolchain.toml) 锁定的 Rust 工具链、`jq` 和 Python 3.9+。构建仪表板还需要 Node.js 和 npm（CI 使用 Node.js 22）。

```bash
./build.sh --single weather-forecast
```

此命令在 `dist/heramind/packages/` 中生成当前平台的 `.nep`，不会自动安装。在 HeraMind 的**扩展 > 上传扩展**中选择构建命令输出的文件。如果包包含仪表板组件，在仪表板中添加该组件，验证它能加载并调用命令。

## 生成本地市场快照

生成快照需要 Python 3.9 或更新版本。请传入需要收录的 `.nep` 文件的准确路径。下面是 Apple Silicon 上的示例文件名，请以实际构建输出的版本和平台为准。

```bash
./release.sh --base-url http://127.0.0.1:8765 \
  dist/heramind/packages/weather-forecast-2.14.1-darwin_aarch64.nep &&
  python3 -m http.server 8765 --bind 127.0.0.1 --directory dist/heramind/market
```

快照包含 `main/extensions/index.json`、各扩展的元数据，以及 `main/packages/` 下选定的扩展包。脚本会计算包的哈希值，不会修改源码、创建 GitHub Release 或更改 Git 远程地址。使用 `--output` 指定新的快照目录，用 `--version` 单独设置市场目录版本，不影响扩展包版本。

以管理员身份在 HeraMind 的**设置 > 偏好设置 > 市场源地址**中填入 `http://127.0.0.1:8765`，然后打开扩展市场。该地址必须能从 HeraMind 服务端访问；只有服务端与 HTTP 服务器共享网络环境时才使用回环地址。如果没有保存过市场源，可在 HeraMind 服务端设置 `HERAMIND_EXTENSION_MARKET_URL`。填写的是快照根地址，不是 `main/` 或索引文件的地址。

## 扩展源码

| 路径 | 用途 |
|---|---|
| `extensions/<id>/` | Rust 源码、源元数据 `metadata.json`、可选的仪表板或服务 |
| `crates/heramind-ext/` | 生成、测试、验证和打包扩展的 CLI |
| `packages/extension-client/` | 处理仪表板 API 命令响应的共享客户端 |
| `dist/heramind/packages/` | 构建生成的原生 `.nep` 扩展包 |
| `dist/heramind/market/` | 从选定扩展包生成的市场快照 |

在 [`extensions/`](extensions/) 中查找源码，例如 [`weather-forecast`](extensions/weather-forecast/)、[`paddle-ocr-vl`](extensions/paddle-ocr-vl/) 和 [`stream-player`](extensions/stream-player/)。源码保留在 `extensions/<id>`；市场分类取自各扩展 `metadata.json` 中的 `categories`。源码中不维护 `extensions/index.json` 或构建包的下载地址；生成的市场仅收录显式传入的包。如果单个扩展的文档仍使用上游命令，构建与安装请以上述步骤为准。

有源码不代表已有验证过的安装包。`./build.sh` 尝试为当前平台构建所有扩展。除非已准备好匹配的本地库和服务，否则建议按需构建单个扩展。

- **Linux：** 在目标架构上构建，检查目标发行版的 C 运行库和共享库。音视频扩展可能依赖 FFmpeg 或 ALSA 开发包。
- **Windows：** 使用 Bash 环境和匹配的 Rust/MSVC 工具链，在目标主机验证运行时 DLL 及其间接依赖。
- **硬件加速：** CUDA、Jetson/JetPack、DeepStream 等需要匹配的驱动和原生库，部分扩展还需要专用构建特性或配套进程。请在实际设备上验证后再收录扩展包。

## 扩展开发

- `make build EXT=weather-forecast` 打包单个扩展，`make check` 运行仓库检查。参见[构建与市场脚本](SCRIPTS.md)了解 `make market` 和构建选项。
- 在工作区根目录运行 `cargo run -p heramind-ext -- --help` 查看[开发 CLI](crates/heramind-ext/README.md)。另见[扩展开发指南](EXTENSION_GUIDE.md)、[仪表板组件指南](EXTENSION_FRONTEND_DESIGN_GUIDE.md)和可选的 [Claude Code 技能](skill/README.zh.md)。
- 工作区使用已发布的兼容依赖 `neomind-extension-sdk = "=0.8.0"`，而不是已发布的 HeraMind SDK。升级时保留已有扩展包 ID 和仪表板组件 ID；显示名称不是标识符。

**迁移说明：** 现在默认构建 HeraMind 包；`--heramind` 仍可传入，但不改变行为。旧的 NeoMind 自动安装流程及 `--dev`、`--yes`、`--release <version>` 构建选项已移除。

## 来源与许可

扩展源码和兼容 SDK 源自 [CamThink/NeoMind](https://github.com/camthink-ai/NeoMind) 和上游 [NeoMind-Extensions](https://github.com/camthink-ai/NeoMind-Extensions) 项目。这些链接用于注明来源，并非 HeraMind Marketplace 的安装地址。仓库采用 [MIT 许可证](LICENSE)；各扩展与依赖保留原有作者、许可和引用。
