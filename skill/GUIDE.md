# Using the HeraMind Marketplace Skill

Install from the `AIMarketPlace` root with `./skill/install.sh`. The script copies `skill/neomind-extension/` into `~/.claude/skills/neomind-extension/` and asks before overwriting. This is a Claude Code skill installer, not a runtime extension installer.

## When to Use It

- Ask Claude about designing commands and metrics or scaffolding a new native ABI 3 package.
- Ask for help with a dashboard component, and refer to the [HeraMind frontend guide](../EXTENSION_FRONTEND_DESIGN_GUIDE.md) for host conventions.
- Ask for a packaging or load-failure diagnosis. Start with `./build.sh --single <package-id>` from the checkout, and test the `.nep` in HeraMind. Hardware-dependent extensions need their target libraries and services.

The legacy identifier `/neomind-extension` still invokes the skill manually. The active workflow targets HeraMind, not the NeoMind upstream marketplace. [Quick start](QUICK_START.md) has a short example; [SCRIPTS.md](../SCRIPTS.md) covers local Marketplace staging. Do not use prior auto-install or publish workflows.

## Updating and Troubleshooting

1. Edit the source under `skill/neomind-extension/`, not the installed copy.
2. Run `bash -n skill/install.sh`, then reinstall from the repository root and review the overwrite prompt.
3. Confirm `~/.claude/skills/neomind-extension/SKILL.md` is present and that Claude Code recognizes `/neomind-extension`. Restart Claude Code if it has not picked up the updated skill.
4. Verify the instructions against [`EXTENSION_GUIDE.md`](../EXTENSION_GUIDE.md) and [`SCRIPTS.md`](../SCRIPTS.md). Keep packages, build artifacts, and installed skill copies out of repository diffs.

See [Claude Code Skills](https://code.claude.com/docs/en/skills) and [skill authoring best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices). The original skill was integrated by the NeoMind Team in March 2026; see the [historical integration record](SKILL_INTEGRATION_COMPLETE.md).
