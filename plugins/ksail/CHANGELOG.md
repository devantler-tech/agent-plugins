# Changelog — `ksail`

## 1.0.6 — 2026-12-28

**Changed** — sync `ksail` from `https://github.com/devantler-tech/ksail` at `refs/tags/v7.225.98`.

## 1.0.5 — 2026-12-15

**Fixed** — format the Codex manifest while retaining the support link and dark-theme color.

## 1.0.4 — 2026-12-15

**Changed** — sync `ksail` from `https://github.com/devantler-tech/ksail` at `refs/tags/v7.218.4`.

## 1.0.3 — 2026-11-14

**Changed** — remove the duplicate top-level `plugin.json`. Every supported tool reads
`.claude-plugin/plugin.json` instead, so installs and updates need no action.

## 1.0.2 — 2026-11-07

**Changed** — sync `ksail` from `https://github.com/devantler-tech/ksail` at `refs/tags/v7.212.9`.

## 1.0.1 — 2026-11-04

- Add the KSail app icon at `.claude-plugin/icon.png` (1024 × 1024 PNG, copied from
  `desktop/resources/icon.png` in `devantler-tech/ksail`), so the Claude plugin directory can show
  it as the listing icon.
- Add a Codex manifest at `.codex-plugin/plugin.json`. It repeats the portable manifest, loads the
  skill and the `ksail` MCP server, and gives the OpenAI plugin directory its listing: name, short
  and long descriptions, the Developer Tools category, website and support links, three example
  prompts, brand colours and the same icon.
