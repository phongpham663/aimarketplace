# HeraMind Marketplace Claude Code Skill

[中文说明](README.zh.md) | [Marketplace README](../README.md)

The optional skill teaches development, dashboard integration, and local `.nep` packaging for HeraMind 1.3.3. It uses the published `neomind-extension-sdk = "=0.8.0"` compatibility dependency for native ABI 3.

## Install and Use

From the `AIMarketPlace` root:

```bash
./skill/install.sh
```

This installs the skill in `~/.claude/skills/neomind-extension/`; it does not install anything into HeraMind. In Claude Code, ask about developing a HeraMind extension or invoke `/neomind-extension`. The legacy skill identifier is retained for existing installations.

## Reference

- [Skill usage and maintenance](GUIDE.md), [quick start](QUICK_START.md), and [skill package](neomind-extension/).
- [Extension development](../EXTENSION_GUIDE.md), [dashboard design](../EXTENSION_FRONTEND_DESIGN_GUIDE.md), and [build and staging](../SCRIPTS.md) are the current repository instructions.
- [Claude Code Skills](https://code.claude.com/docs/en/skills) and [skill authoring best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices).

The skill originated with the NeoMind Team's March 2026 integration. See the [historical notes](SKILL_INTEGRATION_COMPLETE.md) and [repository license](../LICENSE).
