# Changelog

## 2.0.1 — 2026-12-25

**Fixed** — the licence link in the README is clickable.

## 2.0.0 — 2026-12-23

**Changed (breaking)** — the plugin and the skills authored for it move from Apache-2.0 to
[PolyForm Shield 1.0.0](https://polyformproject.org/licenses/shield/1.0.0). You may still use, change and share
them, including at work, but not to provide a product that competes with them or with a product we provide using them. Earlier versions keep Apache-2.0.
Upgrading needs no other action.

## 1.1.2 — 2026-12-13

**Fixed** — normalize Markdown formatting in the plugin documentation.

## 1.1.1 — 2026-11-14

**Changed** — remove the duplicate top-level `plugin.json`. Every supported tool reads
`.claude-plugin/plugin.json` instead, so installs and updates need no action.

## 1.1.0

2026-11-01

- Own and validate maintained first-party skills in this plugin; external skills retain upstream provenance and refresh protection.
