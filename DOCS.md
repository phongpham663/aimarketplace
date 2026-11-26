# HeraMind Marketplace Documentation

`AIMarketPlace` contains extension source, build tools, and a local catalog staging workflow. HeraMind 1.3.3 runs the resulting native ABI 3 `.nep` packages.

## Start Here

| Guide | Use it to |
|---|---|
| [README](README.md) / [中文说明](README.zh.md) | Build one extension and try a local Marketplace. |
| [快速开始](QUICKSTART.md) | 按步骤构建、上传并检查一个扩展包。 |
| [User Guide](USER_GUIDE.md) / [用户指南](USER_GUIDE.zh.md) | Install, use, and troubleshoot extensions in HeraMind. |
| [Build Scripts](SCRIPTS.md) / [Deployment](DEPLOYMENT.md) | Build without installing, verify an upgrade, or stage a local catalog from selected `.nep` files. |
| [Extension Development](EXTENSION_GUIDE.md) / [扩展开发](EXTENSION_GUIDE.zh.md) | Scaffold native extensions and define their commands, metrics, and metadata. |
| [Frontend Design](EXTENSION_FRONTEND_DESIGN_GUIDE.md) | Build dashboard components and follow the host's API and styling conventions. |
| [硬件加速](HARDWARE_ACCELERATION.zh.md) | 排查 ONNX Runtime、CUDA、Jetson 等目标环境的依赖问题。 |
| [Developer CLI](crates/heramind-ext/README.md) / [Claude Code Skill](skill/README.md) | Use optional development tools from this checkout. |

## Source and Attribution

Browse [`extensions/`](extensions/) for source projects. A source directory is not evidence of a tested package; Marketplace entries come only from the packages selected when staging.

Upstream source: [CamThink/NeoMind](https://github.com/camthink-ai/NeoMind) and [NeoMind-Extensions](https://github.com/camthink-ai/NeoMind-Extensions). The published [compatibility SDK reference](https://docs.rs/neomind-extension-sdk/0.8.0/neomind_extension_sdk/) is for `neomind-extension-sdk = "=0.8.0"`, not a published HeraMind SDK. See the [repository license](LICENSE) and each extension's own attribution.
