# HeraMind Marketplace Extension Skill Package

This Claude Code package targets HeraMind 1.3.3 and native ABI 3. Its folder and invocation name, `neomind-extension`, are retained for existing skill installations. From `AIMarketPlace`, `./skill/install.sh` installs the skill only; build `.nep` packages separately and upload them from HeraMind.

## Package Contents

- [SKILL.md](SKILL.md): active development, packaging, and staging instructions.
- [Simple Counter](examples/simple-counter.md): a native extension example.
- [Frontend](reference/frontend.md): dashboard bundle and API conventions.
- [Architecture](reference/architecture.md), [SDK API](reference/sdk-api.md), and [event subscription](reference/event-subscription.md): upstream-derived reference material. Confirm API signatures against the pinned [`neomind-extension-sdk` 0.8.0](https://docs.rs/neomind-extension-sdk/0.8.0/neomind_extension_sdk/) and host behavior against HeraMind.

Follow `EXTENSION_GUIDE.md`, `EXTENSION_FRONTEND_DESIGN_GUIDE.md`, and `SCRIPTS.md` in the `AIMarketPlace` root for current workflows. The skill originated with the March 3, 2026 NeoMind integration and retains the MIT license.
