# Skill coverage across the portfolio

This record maps the skills this marketplace bundles to the work the Devantler Tech portfolio
actually does. For each gap it gives one decision: covered, owned by an existing issue, adopt an
upstream skill, or do not add. It answers
[#637](https://github.com/devantler-tech/agent-plugins/issues/637). Whether agents *load* the skills
they have is measured separately: the activation baseline is in
[#642](https://github.com/devantler-tech/agent-plugins/issues/642#issuecomment-6640047669), and the
eval suite is [#651](https://github.com/devantler-tech/agent-plugins/issues/651).

This is an engineering inventory. It makes no legal or compliance claim.

## Method

- **Skills:** 39 skills at
  [`73c39b3`](https://github.com/devantler-tech/agent-plugins/tree/73c39b359c175c3929aabc0bec2268dfce93d0ec):
  35 in `agentic-engineering`, 1 in `ksail` and 3 in `vibe-coding`. The monorepo also carries 4
  deployment overlays and 17 product cards under `.claude/skills/`. Three of the overlays extend the
  bundled `portfolio-maintenance`, `product-engineering` and `self-improvement` skills for that
  deployment. The fourth, `finops`, is a deployment-only procedure for the engineer's spend mandate.
  None of the overlays is bundled here.
- **Portfolio use:** code search scoped to `devantler-tech` and the product manifests, read on
  2026-11-04. Product evidence links are pinned to that day's default-branch commit.
- **Candidates:** official vendor or project repositories first. Licence, maintainer and last push
  were read from the GitHub API on 2026-11-04. Skill directories that mirror other repositories
  were not used as sources.
- **Importance:** **High** means production or personal data, customer-facing legal exposure, or a
  security boundary. **Medium** means recurring work on a production system. **Low** means no
  product does this work today.

## Coverage matrix

| Area | Portfolio use | Bundled resources | Gap | Importance | Decision |
| --- | --- | --- | --- | --- | --- |
| Privacy and GDPR | [contact handling][bs-contacts], [customer identity][bs-identity] and [invoices][bs-invoices] in the business-site portal; [guest RSVPs][wa-schema] in wedding-app | `privacy-engineering` (purpose, legal basis, retention, rights, providers, transfers, impact assessments, breach reporting, with Danish additions) | what the skill's [source list](../plugins/agentic-engineering/skills/privacy-engineering/references/sources.md) says it does not claim: disputed interpretation and sector rules (health, finance, telecoms). Each product still names its own data, its accountable person and where its record of processing is kept | High | **Covered** since 7.6.0 by the first-party `privacy-engineering` ([#638](https://github.com/devantler-tech/agent-plugins/issues/638)): no upstream candidate could be adopted, as the candidate table says |
| Danish commerce, consumer and accessibility rules | client sites with service offerings and booking ([ascoachingogvaner][asc-agents]); [business-site invoicing][bs-invoices] | `danish-business-rules` (which rules apply and to whom: cookies, marketing, purchase information, withdrawal, subscriptions, invoices, accessibility); `web-design-guidelines` for accessible UI | everything its [source list](../plugins/agentic-engineering/skills/danish-business-rules/references/sources.md) lists as not covered, among them the E-commerce Act, price labelling in detail, invoices to private customers, environmental claims, sales law, payment rules, sector rules and sales to other countries | High | **Covered** since 7.6.0 by the first-party `danish-business-rules` ([#639](https://github.com/devantler-tech/agent-plugins/issues/639)): no upstream skill for Danish rules exists |
| Application security and tenant isolation | the [business-site customer portal][bs-identity], [KHoist's data product API][khoist-api], tenant apps on the shared platform | `application-security` (threat model, access rules, tenant isolation, webhooks, uploads, limits and the tests that prove them). CI and supply chain: `github-actions-hardening`, `codeql`, `secret-scanning`, `dependency-scanning`, `dependabot`. Cluster tenants: `gitops-tenant-onboarding` | none in guidance. Each product still writes its own isolation tests, and its own instructions name its roles and tenants | High | **Covered** since 7.5.0 by the first-party `application-security` ([#640](https://github.com/devantler-tech/agent-plugins/issues/640)): no upstream candidate could be adopted, as the candidate table says |
| SvelteKit and TypeScript | business-site [`web/`][bs-web], [wedding-app][wa-pkg], [ascoachingogvaner][asc-pkg] | `svelte-core-bestpractices` and the `svelte` documentation server (documentation, autofixer and playground links), beside the framework-neutral `frontend-design` and `web-design-guidelines` | none for Svelte. TypeScript itself is not treated as a gap; if that needs checking, add a TypeScript case to #651 | Medium | **Covered** since 7.0.0 ([#652](https://github.com/devantler-tech/agent-plugins/issues/652)) |
| Interface refinement | [Operator workspace redesign](https://github.com/devantler-tech/business-site/issues/714) and [Journal reading route](https://github.com/devantler-tech/business-site/issues/148) | `frontend-design` for new interfaces, `design-critique` for feedback, and `unslop` for editing an existing screen or rendered draft | Check maintained content, links, focus, and small-screen reflow after visual changes | Medium | **Covered** by the maintained `unslop` adaptation ([#723](https://github.com/devantler-tech/agent-plugins/issues/723), [#724](https://github.com/devantler-tech/agent-plugins/issues/724)) |
| Astro | the [KSail docs][ksail-docs] and the [KHoist website][khoist-web] | `product-documentation`, `write-docs-introduction` | Astro framework guidance: the `astro` skill left the bundle in 7.0.0 | Medium | **Not bundled.** The 7.0.0 entry in the plugin's [changelog][changelog] has the one command that installs `astro` from its upstream for work on these two sites |
| Go | [ksail][ksail-go], [khoist][khoist-go], the [business-site server][bs-go], platform helpers | `test-driven-development`, `refactor`, and the `context7` documentation server | a Go style guide: `golang-pro` left the bundle in 9.0.0 | Medium | **Not bundled.** `golang-pro` had 0 loads in a week with at least 34 Go sessions (#642), and again in December. The 9.0.0 entry in the plugin's [changelog][changelog] has the command that installs it |
| API and form validation | request handling in the SvelteKit sites (for example the [wedding-app RSVP endpoint][wa-rsvp]) and the [Go portal][bs-go] | `web-design-guidelines` covers form markup | none for validation, limits and uploads (`application-security`); personal data in forms belongs to privacy | Medium | **Do not add** a separate skill: `application-security` covers validation, limits and uploads, and #638 owns personal data |
| PostgreSQL schema and migrations | the [business-site portal schema][bs-mig], wedding-app on [Drizzle migrations][wa-drizzle], KHoist's [CloudNativePG provider][khoist-cnpg] | none | schema design, query plans, lock-safe migrations | High | **Open.** The one vendor-maintained candidate was evaluated and not adopted ([#653](https://github.com/devantler-tech/agent-plugins/issues/653)); the candidate table says why. Each repository's own migration and tenant-isolation rules stay the authority |
| PostgreSQL backup and restore | the platform's [CloudNativePG and Velero procedures][plat-dr] | none | none for a skill: the procedure is specific to one repository | High | **Do not add**: stays in the platform's docs and verifiers |
| ClickHouse | only as [Coroot][plat-coroot]'s log and trace storage, which the platform runs but no product queries | none | none today | Low | **Do not add**. Revisit when a product writes ClickHouse schemas or queries |
| Prometheus and OpenTelemetry | [Coroot][plat-coroot] with its bundled Prometheus, which Flagger and KEDA query in PromQL; [Alertmanager][plat-am]; an [OpenTelemetry log forwarder][plat-otel] | `promql` (writing and checking PromQL) and `prometheus` (alert and recording rules, Alertmanager routing); `gitops-cluster-debug` reads metrics only through the Flux MCP server | OpenTelemetry collector pipelines: the only vendor-maintained candidate defaults to a hosted service the platform does not use. Look collector configuration up through the `context7` documentation server | Medium | **Covered** for PromQL and alert rules since 7.3.0 ([#654](https://github.com/devantler-tech/agent-plugins/issues/654)); collector pipelines **not added** |
| SLOs | the platform alerts on [Coroot's built-in per-application SLOs][plat-alert]; no repository sets its own SLO targets or error-budget policy | none | SLO targets and error-budget policy, which nobody authors today | Low | **Do not add**. Tuning Coroot's SLO alerts goes with #654. Revisit when a product sets its own SLO targets |
| FinOps | the engineer's spend mandate (stewardship disabled by contract) | the [`agentic-engineer`](../plugins/agentic-engineering/agents/agentic-engineer.agent.md) agent and the `github-actions-efficiency` skill; the monorepo `finops` overlay is outside this repository | none | Medium | **Covered** |
| Payments, subscriptions and webhooks | no product takes payments: the code search `org:devantler-tech stripe` on 2026-11-04 returned 7 matches, all dependency metadata, a bookmark, game assets or a skill reference | none | none today | Low | **Do not add**. Webhook verification is in `application-security`; subscription disclosures belong to #639. Revisit when a product commits to payments |
| Bookkeeping | Devantler Tech's books in Numina ([monorepo#4994](https://github.com/devantler-tech/monorepo/issues/4994)), including Stripe payouts once the business is paid through Stripe | the `numina` MCP server and `numina-stripe` | none today. Numina's other skills do not apply: the business mail is not Gmail, Pleo is not used, and the books start fresh, so no migration | Medium | **Covered** since 7.7.0 ([#698](https://github.com/devantler-tech/agent-plugins/issues/698)) |
| GitOps, Kubernetes and deployment | the [platform][plat-root], [ksail][ksail-go] and the templates | skills `gitops-knowledge`, `gitops-cluster-debug`, `gitops-tenant-onboarding`, `ksail` and `siderolabs`; the bundled Flux MCP server | activation only: 0 loads with at least 11 manifest sessions (#642) | High | **Covered**; measured by #651 |

**Owned** means the audit hands the gap to an existing issue instead of filing an overlapping one.
The candidate comparison and the adopt-or-build decision for those three gaps happen there: each
issue's acceptance criteria require a candidate assessment before anything is built.

The matrix maps the 18 domain skills it names. The other 19 bundled skills are about how
engineering work is run, not about a stack, so they have no domain row:

- **run procedures and roles:** `portfolio-maintenance`, `product-engineering`,
  `self-improvement`, `agent-improvement`;
- **repository workflow:** `ways-of-working`, `git-commit`, `conventional-release`, `github-issues`,
  `gh-stack`, `github-actions-docs`;
- **writing:** `agent-instructions`, `write-readme`, `write-contributing`;
- **thinking aids:** `grilling`, `prototype`, `find-skills`;
- **conversational building (`vibe-coding`):** `needs-stack-mapping`, `allowed-stack-guardrail`,
  `jargon-free-voice`.

Whether these load when they should is part of #642's baseline and #651's suite. The adoption
process itself belongs to #641.

**Activation conditions** for the adopted skills are their trigger cases. Each follow-up issue
lists them: should-trigger, near-miss and over-trigger cases that #651's suite runs.

## Candidate comparison

| Gap | Candidate | Licence and owner | Last push | Fit and risk | Decision |
| --- | --- | --- | --- | --- | --- |
| SvelteKit | [`svelte-core-bestpractices`, `svelte-code-writer`][c-svelte] | MIT, the Svelte team | 2026-11-04 | Official. The code writer runs `npx @sveltejs/mcp` without a pinned version | `svelte-core-bestpractices` **adopted** in 7.0.0. `svelte-code-writer` **rejected**: it downloads and runs an unpinned package on every call, and the bundled `svelte` server already offers the same documentation and autofixer tools (#652) |
| PostgreSQL | [`supabase-postgres-best-practices`][c-supabase] | MIT, Supabase | 2026-11-07 | Text only and actively maintained, for "Postgres running anywhere". A review of its `v0.1.9` examples found defects where they matter most here: row-level security keyed on a session setting that any querying role can change and that carries over between pooled connections, a helper function whose execute right is revoked from the role that needs it, constraint checks that match by name on any table, and a migration example that takes a blocking lock | **Not adopted** at `v0.1.9` (#653). Re-evaluate when the upstream corrects these or a better candidate appears |
| PostgreSQL | [`infra-postgres`][c-ch-pg] | Apache-2.0, ClickHouse | 2026-11-02 | Provisions Postgres through the `clickhousectl` CLI; no schema, query or migration guidance | Do not add |
| Observability | [`promql`, `prometheus`, `opentelemetry`, `alerting-irm`][c-grafana] | Apache-2.0, Grafana Labs | 2026-11-09 | Official. `promql` and `prometheus` are general Prometheus guidance. `opentelemetry` sends telemetry to Grafana Cloud by default and builds on Grafana Alloy. `alerting-irm` configures Grafana's own alerting product, which the platform does not run | `promql` and `prometheus` **adopted** in 7.3.0. Two examples in the `promql` pattern library are known to be wrong: the "stale exporter" test matches every healthy target, and the Alloy label-drop snippet is not valid configuration. Both fail loudly and are reported for an upstream fix in #676. `opentelemetry` and `alerting-irm` **rejected** (#654) |
| Observability | community skills such as [`opentelemetry`][c-bagel] and [`observability-sre`][c-arsenal] | MIT, individual maintainers | 2026-05-22, 2026-11-04 | General-purpose. The vendor-maintained Grafana skills cover the same scope | Rejected |
| ClickHouse | [`clickhouse-best-practices`][c-ch] | Apache-2.0, ClickHouse | 2026-11-02 | Strong, but no product authors ClickHouse work | Do not add yet |
| Payments | [`stripe-best-practices`][c-stripe] | MIT, Stripe | 2026-11-04 | Official, but no product takes payments and no provider is chosen | Do not add yet |
| Bookkeeping | [`numina-stripe`][c-numina] | MIT, Numina Technologies | 2026-11-11 | Official, one file, drafts only. Review found defects in its scope check, bank-line matching, manual payouts and per-group VAT codes ([Numina-Technologies/mcp#13](https://github.com/Numina-Technologies/mcp/issues/13)), plus double-booking of already-invoiced revenue ([#4](https://github.com/Numina-Technologies/mcp/issues/4)). Kept at the maintainer's decision because every result is a draft a person books | **Adopted with known defects** in 7.7.0 ([#698](https://github.com/devantler-tech/agent-plugins/issues/698)) |
| Application security | [`security-review`, `security-model`][c-sentry] | Apache-2.0 repository, Sentry; the references of `security-review` are CC BY-SA 4.0 | 2026-11-05 | `security-review` reviews finished code by vulnerability class and is well made, but its references derive from OWASP material under share-alike terms, and it has no threat model, tenant design or webhook guidance. `security-model` writes a policy file for scanners and needs Python helpers | Rejected for now: the licence review is #581's. Revisit `security-review` for the review-time half when #581 clears share-alike redistribution |
| Application security | [`security-review`, `threat-model-analyst`][c-ac] | MIT, github/awesome-copilot | 2026-11-10 | The first is a scanner procedure that repeats the secret and dependency checks this plugin already has. The second is threat modelling only, as a multi-agent report generator of 17 files and 335 KB | Rejected |
| Application security | [`owasp-security`][c-agamm] | MIT, one maintainer | 2026-11-03 | Closest in content, with evaluation cases upstream. Its frontmatter uses a field the open skill format does not define, so the copy fails validation here unmodified, and its largest reference restates OWASP material under an MIT label | Rejected |
| Application security | [`VibeSec-Skill`][c-vibesec] | Apache-2.0, one maintainer | 2026-02-17 | One long secure-coding file. Its name is not a valid skill name, so it fails validation unmodified | Rejected |
| Application security | [the Trail of Bits collection][c-tob] | CC BY-SA 4.0, Trail of Bits | 2026-11-06 | Audit workflows for security researchers, not design guidance. Share-alike terms | Rejected for now: the licence review is #581's |
| Privacy | [`gdpr-compliant`][c-ac] | MIT, github/awesome-copilot | 2026-03-30 | Engineering-focused and the closest fit, but it states coding preferences as legal duties, and two of the three reference files it links do not resolve | Rejected |
| Privacy | [`compliance-check`][c-kwp-legal] | Apache-2.0, Anthropic | 2026-11-09 | Written for an in-house legal team checking a business initiative across many jurisdictions; would not load for engineering work | Rejected |
| Privacy | [a collection of 824 privacy skills][c-mukul], [`secpriv-skill`][c-secpriv] | Apache-2.0 and MIT | 2026-03-16, 2026-10-06 | The first is too large to review for correctness. The second has no frontmatter, so it is not in the open skill format | Rejected |
| Danish rules | none found | — | — | Four repository searches on 2026-11-11 returned no skill for Danish or EU consumer, marketing or cookie rules | Built |
| Interface refinement | [`heydamir/unslop`](https://github.com/heydamir/unslop/tree/620163eedb3529d9cd23a3994ed8d287d06f760d/skills/unslop) | CC BY 4.0, Damir Sokolovsky | 2026-11-23 | Audit, visual direction, and ordered refinement with separate scopes for broad changes and small fixes. Capture and video helpers require separate runtime controls. | Maintained text adaptation at upstream tree `4cdf499cc970935529847a374846b3cb336e4c63`. Review later upstream changes under [#724](https://github.com/devantler-tech/agent-plugins/issues/724). |
| Any gap | author a first-party skill | this repository | — | Application security, privacy, the Danish rules, and interface refinement have maintained skills based on the candidate evaluations above | Built only where the comparison rejects direct adoption (the adoption-first workflow of #637) |

The Sentry and [trailofbits/skills][c-tob] candidates above carry CC BY-SA 4.0
terms. Share-alike redistribution needs the review that
[#581](https://github.com/devantler-tech/agent-plugins/issues/581) owns before anything under
those terms is bundled.

## Reusable skills and repository-specific instructions

- **A skill here** holds guidance that is true for any repository using the tool: Svelte, Postgres,
  PromQL, a GDPR engineering checklist. A skill never names a portfolio product.
- **A product's `AGENTS.md`, or its monorepo product card,** holds the facts about that one product:
  which data is personal, which customers are consumers, how its database is backed up and restored,
  its tenant values. A product card never restates a skill.
- **A monorepo deployment overlay** (`portfolio-maintenance`, `product-engineering`,
  `self-improvement`, `finops`) binds a reviewed plugin role to this deployment.

One drift found ([monorepo#4845](https://github.com/devantler-tech/monorepo/issues/4845)): the
[business-site product card][card] still describes an Astro application, but the site now builds
with SvelteKit and a Go server. An agent that trusts the card would choose `astro`.

## Prioritized gaps

1. **Prerequisites for every adoption:** the adopt-or-build rubric and pinning lifecycle are
   delivered in 7.4.0 as the `skill-lifecycle` skill and [`skill-lifecycle.md`](skill-lifecycle.md)
   ([#641](https://github.com/devantler-tech/agent-plugins/issues/641)); still open are updater
   pull requests that say what changed upstream (#583, under #581),
   the activation suite (#651), and stale user-level copies that shadow plugin skills
   ([monorepo#4840](https://github.com/devantler-tech/monorepo/issues/4840)). Each adoption also
   adds description text, and #642 found 30 of 94 listed skills shown by name only. So every adoption
   PR reports how many description characters it adds.
2. Application security and tenant isolation (#640). Covered in 7.5.0 by the first-party
   `application-security` skill. What remains is per product: the isolation tests themselves.
3. Privacy and GDPR (#638). Covered in 7.6.0 by the first-party `privacy-engineering` skill.
4. PostgreSQL schema and migrations (#653). Evaluated: the candidate was not adopted, so the gap
   stays open.
5. Danish commerce, consumer and accessibility rules (#639). Covered in 7.6.0 by the
   first-party `danish-business-rules` skill, within the limits its source list states.
6. Prometheus and OpenTelemetry (#654). PromQL and alert rules adopted in 7.3.0; collector
   pipelines not added, as the matrix says.
7. Bookkeeping in Numina (#698). Covered in 7.7.0 by the `numina` server and `numina-stripe`.

Done: SvelteKit (#652), covered since 7.0.0.

Not now: ClickHouse, payments, SLOs and a separate validation skill. Each row above says what would
change that.

## Keeping this current

Update this file in place, never by adding another. Revisit it when a product adopts a new stack,
when an adoption issue above closes, or after #651's first two baselines.

[bs-web]: https://github.com/devantler-tech/business-site/blob/2574c7a56167736e7c4c8cf6ab60945ed36b00cb/web/package.json
[bs-mig]: https://github.com/devantler-tech/business-site/blob/2574c7a56167736e7c4c8cf6ab60945ed36b00cb/server/MIGRATIONS.md
[wa-pkg]: https://github.com/devantler-tech/wedding-app/blob/1daafd60faaa89a793249a4b6d44d90d22c82f50/package.json
[asc-pkg]: https://github.com/devantler-tech/ascoachingogvaner/blob/a4ef1234ffa247facc52943db02b955bbc98076f/package.json
[ksail-docs]: https://github.com/devantler-tech/ksail/blob/1d8cc8d70a03418e1278a6703e3b5186266869ce/docs/package.json
[khoist-web]: https://github.com/devantler-tech/khoist/blob/db648f1b8fe2f5f9c47a0d3c282ab037d97bf8d1/website/package.json
[khoist-cnpg]: https://github.com/devantler-tech/khoist/blob/db648f1b8fe2f5f9c47a0d3c282ab037d97bf8d1/internal/provider/v1/cnpg.go
[plat-dr]: https://github.com/devantler-tech/platform/blob/c199bf60e96a85319c127dae42bde1aac1d94eee/docs/dr/velero-cnpg.md
[plat-am]: https://github.com/devantler-tech/platform/blob/c199bf60e96a85319c127dae42bde1aac1d94eee/k8s/providers/hetzner/infrastructure/controllers/alertmanager/helm-release.yaml
[plat-coroot]: https://github.com/devantler-tech/platform/blob/c199bf60e96a85319c127dae42bde1aac1d94eee/k8s/bases/infrastructure/coroot/coroot.yaml
[plat-otel]: https://github.com/devantler-tech/platform/blob/c199bf60e96a85319c127dae42bde1aac1d94eee/k8s/bases/infrastructure/audit-log-forwarder/helm-release.yaml
[plat-alert]: https://github.com/devantler-tech/platform/blob/c199bf60e96a85319c127dae42bde1aac1d94eee/docs/dr/alerting.md
[c-svelte]: https://github.com/sveltejs/ai-tools/tree/61061d4704a5e61781e6415dd802e9d9aff89dbe
[c-supabase]: https://github.com/supabase/agent-skills/tree/c9be0e931b7930f7d02126d04774d904c381e7d7/skills/supabase-postgres-best-practices
[c-ch]: https://github.com/ClickHouse/agent-skills/tree/d3b2b5ba43a8b80c2d08858b68d53edc701b5ace/skills/clickhouse-best-practices
[c-grafana]: https://github.com/grafana/skills/tree/8fb72a527961f05e708f53d2a0500709e12d7970/skills
[c-stripe]: https://github.com/stripe/ai/tree/a3196df9925589ec7dd96c90692d13ea1c453cae
[c-numina]: https://github.com/Numina-Technologies/mcp/tree/ddf430b70a05cc93771974569fffae86f7a02a09/skills/numina-stripe
[c-tob]: https://github.com/trailofbits/skills/tree/470419e16f97e112d01fc32f4898aea1755015d9
[c-sentry]: https://github.com/getsentry/skills/tree/e94f22214528d69899d09c627b3315ddc3544816/skills
[c-ac]: https://github.com/github/awesome-copilot/tree/227949a7542a55d2155c00e7cdb998d9a0fee4f3/skills
[c-agamm]: https://github.com/agamm/claude-code-owasp/tree/1ae29cb22518560e3625d77f2ae64f61647d9201/.claude/skills/owasp-security
[c-vibesec]: https://github.com/BehiSecc/VibeSec-Skill/tree/0590993b35ad51961f65a4d01cf1196dfead05bb
[c-kwp-legal]: https://github.com/anthropics/knowledge-work-plugins/tree/e605d8ddbfb688da57dfaaceebd93f12a64ef1d3/legal/skills/compliance-check
[c-mukul]: https://github.com/mukul975/Privacy-Data-Protection-Skills/tree/9b2ef9eae161c00a17241d42a388571321b33e9f
[c-secpriv]: https://github.com/facebookresearch/secpriv-skill/tree/70e1269a988cb401ac838164b3db9434ffa9f4ea
[c-ch-pg]: https://github.com/ClickHouse/agent-skills/tree/d3b2b5ba43a8b80c2d08858b68d53edc701b5ace/skills/infra-postgres
[c-bagel]: https://github.com/bagelhole/devops-security-agent-skills/tree/0365f57a079b1332f95cf26e31dd2d5332a8399f/devops/observability/opentelemetry
[c-arsenal]: https://github.com/majiayu000/spellbook/tree/238e07625aeca5bcf0d6f7cb3e2d07f94c717194/skills/observability-sre
[bs-contacts]: https://github.com/devantler-tech/business-site/blob/2574c7a56167736e7c4c8cf6ab60945ed36b00cb/server/CONTACTS.md
[bs-identity]: https://github.com/devantler-tech/business-site/blob/2574c7a56167736e7c4c8cf6ab60945ed36b00cb/server/CUSTOMER-IDENTITY.md
[bs-invoices]: https://github.com/devantler-tech/business-site/blob/2574c7a56167736e7c4c8cf6ab60945ed36b00cb/server/INVOICES.md
[wa-schema]: https://github.com/devantler-tech/wedding-app/blob/1daafd60faaa89a793249a4b6d44d90d22c82f50/src/lib/server/schema.ts
[wa-rsvp]: https://github.com/devantler-tech/wedding-app/blob/1daafd60faaa89a793249a4b6d44d90d22c82f50/src/routes/api/rsvp/%2Bserver.ts
[khoist-api]: https://github.com/devantler-tech/khoist/blob/db648f1b8fe2f5f9c47a0d3c282ab037d97bf8d1/api/v1alpha1/dataproduct_types.go
[khoist-go]: https://github.com/devantler-tech/khoist/blob/db648f1b8fe2f5f9c47a0d3c282ab037d97bf8d1/go.mod
[ksail-go]: https://github.com/devantler-tech/ksail/blob/1d8cc8d70a03418e1278a6703e3b5186266869ce/go.mod
[plat-root]: https://github.com/devantler-tech/platform/tree/c199bf60e96a85319c127dae42bde1aac1d94eee
[card]: https://github.com/devantler-tech/monorepo/blob/564a7babf79f7bf328bde4c6ca55a18ba4358650/.claude/skills/products/business-site/SKILL.md
[changelog]: ../plugins/agentic-engineering/CHANGELOG.md
[wa-drizzle]: https://github.com/devantler-tech/wedding-app/tree/1daafd60faaa89a793249a4b6d44d90d22c82f50/drizzle
[bs-go]: https://github.com/devantler-tech/business-site/blob/2574c7a56167736e7c4c8cf6ab60945ed36b00cb/server/go.mod
[asc-agents]: https://github.com/devantler-tech/ascoachingogvaner/blob/a4ef1234ffa247facc52943db02b955bbc98076f/AGENTS.md
