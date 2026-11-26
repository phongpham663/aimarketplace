# HeraMind Marketplace Claude Code 技能

[English Documentation](README.md) | [市场仓库说明](../README.zh.md)

此可选技能用于在 Claude Code 中辅助开发 HeraMind 1.3.3 扩展、仪表板组件和本地 `.nep` 包。原生 ABI 3 使用已发布的兼容依赖 `neomind-extension-sdk = "=0.8.0"`。

## 安装与使用

在 `AIMarketPlace` 根目录运行：

```bash
./skill/install.sh
```

脚本只把技能安装到 `~/.claude/skills/neomind-extension/`，不会向 HeraMind 安装扩展。在 Claude Code 中询问如何开发 HeraMind 扩展，或使用 `/neomind-extension` 手动调用。为兼容已有安装，技能标识符保持不变。

## 参考

- [技能使用指南](GUIDE.md)、[快速入门](QUICK_START.md)、[技能包](neomind-extension/)。
- 当前流程见[扩展开发指南](../EXTENSION_GUIDE.md)、[仪表板设计指南](../EXTENSION_FRONTEND_DESIGN_GUIDE.md)和[构建与市场脚本](../SCRIPTS.md)。
- 技能源自 NeoMind Team 于 2026 年 3 月的集成，见[历史记录](SKILL_INTEGRATION_COMPLETE.md)和[仓库许可证](../LICENSE)。
