# Agent Plugins

A plugin marketplace: ready-to-install bundles that teach your AI coding assistant new skills, connect it to tools, and give it specialist roles. For developers using **VS Code**, **GitHub Copilot CLI**, **Claude Code**, or **Codex**.

## Start here

In **Claude Code** (2.1.275 or later), install the agentic engineering bundle with one command:

```text
/plugin install agentic-engineering --marketplace devantler-tech/agent-plugins
```

Using another tool? Follow the [VS Code](docs/installation.md#vs-code), [Copilot CLI](docs/installation.md#copilot-cli), [Claude Code](docs/installation.md#claude-code), [Codex](docs/installation.md#codex), or [skills-only installation guide](docs/installation.md#any-other-agent--skills-only-via-npx-skills). Every tool reads the same manifests; the guide lists [which file each one reads](docs/installation.md#one-manifest-set-for-every-tool).

## Choose a bundle

There are four bundles. **`agentic-engineering`** is everything an autonomous engineer needs in one install:
its agents and workflows, plus skills and tool connections for GitHub and repository security, Kubernetes,
Flux, Talos, frontend design and engineering practices. **`ksail`** teaches your assistant the
[KSail](https://ksail.devantler.tech) cluster CLI and connects it to KSail's MCP server. **`khoist`**
teaches it to describe and publish data products with [KHoist](https://khoist.devantler.tech). **`vibe-coding`** is
for building a product by conversation alone. The [plugin catalogue](docs/plugins.md) lists every resource.

The [autonomous engineering setup](plugins/agentic-engineering/README.md) explains how to configure the engineer, surveyor, and improver for your repositories. The [server and agent guide](docs/resources.md) covers bundled connections, prerequisites, and specialist roles.

## Contribute

Maintainers can [review plugin use and usefulness](docs/plugin-effectiveness.md) with native
OpenTelemetry usage exports and skill evaluation results. The read-only scorecard keeps missing
evidence visible instead of treating an installed plugin as a useful one. The
[skill coverage record](docs/skill-coverage.md) maps the bundled skills to the portfolio's work and
records which gaps to fill.

Maintained first-party skills are authored in their plugins here; curated external skills retain their original authors and upstream update paths. To suggest a bundle or report a problem, [open an issue](https://github.com/devantler-tech/agent-plugins/issues). For a safe first repository change, start with [Contributing](CONTRIBUTING.md).

Marketplace releases are cut by [release-please](docs/marketplace-releases.md): it keeps one reviewable release PR open, and merging it tags `vX.Y.Z` and publishes the GitHub release with its notes.

The marketplace is source-available under [PolyForm Shield 1.0.0](LICENSE): you may use, change and share it,
including at work, but not to provide a product that
competes with it or with a product we provide using it. Versions published under Apache 2.0
keep that license. Bundled skills keep their own licenses, listed in the
[plugin catalogue](docs/plugins.md#skill-licenses); third-party skills ship their copyright notices and license texts, or links to the license files beside them, in their plugin's
`resources/THIRD-PARTY-NOTICES.md`.

The license covers the code, not the name. You may say that your work uses this marketplace or is compatible with it.
Please don't name your own product after it, or suggest that Devantler Tech made or approved it.

[Devantler Tech](https://devantler.tech/) is a small software business in Denmark. We also build
[web apps](https://devantler.tech/web-apps/) and
[integrations](https://devantler.tech/integrations/) for others at a fixed price.
