# Skill Change Checklist

This file once described the commit for the upstream NeoMind Claude Code integration. Those paths and publication steps do not apply to HeraMind Marketplace. The [integration record](SKILL_INTEGRATION_COMPLETE.md) preserves the historical context.

- Review only the intended `skill/` changes with `git diff --check -- skill` and confirm docs give the current HeraMind build, upload, and staging steps.
- Test the local [skill installer](README.md) and its retained `/neomind-extension` invocation. Do not include installed copies or generated artifacts in source changes.
- Staging HeraMind packages is a local operation described in [SCRIPTS.md](../SCRIPTS.md). It does not require Git publication or remote changes.

The historical integration checklist proposed crediting `Co-Authored-By: Claude Sonnet 4.5 <noreply@anthropic.com>`.
