# Changelog — `agentic-engineering`

## 9.3.3 — 2027-01-02

**Fixed** — Default-branch CI classification identifies the run, attempt and observed outcomes
when two GitHub responses disagree. ([#879](https://github.com/devantler-tech/agent-plugins/issues/879))

## 9.3.2 — 2027-01-02

**Fixed** — The `agent-instructions` skill shows a heading and one relative import for Claude Code
and Gemini CLI compatibility files. ([#767](https://github.com/devantler-tech/agent-plugins/issues/767))

## 9.3.1 — 2026-12-31

**Fixed** — Default-branch CI classification processes large workflow histories faster and still
rejects malformed, incomplete or ambiguous evidence. ([#731](https://github.com/devantler-tech/agent-plugins/issues/731))

## 9.3.0 — 2026-12-30

**Changed** — `deniedModelTerms` in an inference routing policy may be an empty list, so a deployment can let its own
evidence decide about every model instead of barring one by name. The field is still required.

## 9.2.0 — 2026-12-30

**Added** — The security posture reference says how to order Dependabot alerts by GitHub's reachability verdict, and what
a verdict can't tell. ([#805](https://github.com/devantler-tech/.github/issues/805))

## 9.1.5 — 2026-12-29

**Fixed** — The surveyor excludes Codex requests from GitHub Apps and their no-gate records when
checking whether an eligible review request can proceed. ([#765](https://github.com/devantler-tech/agent-plugins/issues/765))

## 9.1.4 — 2026-12-29

**Changed** — sync `find-skills` from `https://github.com/vercel-labs/skills` at `refs/tags/v1.13.0`.

## 9.1.3 — 2026-12-29

**Fixed** — `pr-status.sh` no longer calls a pull request ready while an older run of a check is still going at the same
commit. GitHub waits for that run, so the command now does too. ([#874](https://github.com/devantler-tech/agent-plugins/issues/874))

## 9.1.2 — 2026-12-28

**Fixed** — A cut-off issue search no longer makes the portfolio surveyor report a fire. It withholds the incomplete list for
that repository, as before, and leaves `nothing_on_fire` to the pull requests and the default branches.

## 9.1.1 — 2026-12-25

**Fixed** — three review test scripts can be run directly again, and the licence link in the README is clickable.

## 9.1.0 — 2026-12-25

**Added** — `pr-status.sh`. One command says what a pull request still needs before it can merge: failed or running
checks, open review threads, a conflict, or a place in the merge queue. In our own work this question was put
together by hand from several reads more than 2,000 times in three days. ([#867](https://github.com/devantler-tech/agent-plugins/issues/867))

**Changed** — [Claiming an issue](skills/portfolio-maintenance/references/claiming-issues.md) now says that the two-hour
claim depends on the clocks of the computers involved, so you know to keep them in sync.

## 9.0.0 — 2026-12-25

**Changed (breaking)** — CodeRabbit replaced its `code-review` and `autofix` skills. `coderabbit-review`, from
`https://github.com/coderabbitai/skills` at `refs/tags/v1.3.0`, covers both: a new local review, and work through the
comments on a pull request. The new name also no longer hides behind your coding tool's own `code-review`.

**Removed (breaking)** — `gh-cli`, previously from `https://github.com/github/awesome-copilot`, and `upgrade-stripe`,
previously from `https://github.com/stripe/ai`. Their sources removed them.

**Removed (breaking)** — `golang-pro`, previously from `https://github.com/Jeffallan/claude-skills`. Its source moved the
folder, and our own agents did not load it in their Go work.

### Upgrading to 9.0.0

Where you name a skill, replace `code-review` and `autofix` from this plugin with `coderabbit-review`. For a `gh`
command, use `gh <command> --help`. For a Stripe upgrade, use `stripe-docs` and `stripe-best-practices`.
To keep the Go guidance, install it from its source: `gh skill install Jeffallan/claude-skills plugin/skills/golang-pro`.

## 8.4.0 — 2026-12-25

**Added** — `agent-claim.sh`. When several agents pick work from the same issue list, one of them at a time holds an
issue, so no two build the same thing. [Claiming an issue](skills/portfolio-maintenance/references/claiming-issues.md)
has the steps.

## 8.3.0 — 2026-12-24

**Added** — a first-use walk in `product-engineering`. After a release that changes installation or first
use, and at least once a quarter, the agent installs the published product by following its own guide, away from the
tools you already have, and fixes the first step that fails.

## 8.2.0 — 2026-12-24

**Added** — `review-request-lock.sh`. When several agents work on the same pull request, one of them at a time
holds the lock for a commit and may ask for a review of it.

## 8.1.0 — 2026-12-24

**Added** — `local-review-payload.sh` and `local-review-verdict.sh`. They write and check the review an agent
posts itself when no review service can review a pull request. Your account, disclosure lines and review
services are settings. [Local review](skills/portfolio-maintenance/references/local-review.md) has the steps.

## 8.0.0 — 2026-12-23

**Changed (breaking)** — the plugin and the skills authored for it move from Apache-2.0 to
[PolyForm Shield 1.0.0](https://polyformproject.org/licenses/shield/1.0.0). You may still use, change and share
them, including at work, but not to provide a product that competes with them or with a product we provide using them. Earlier versions keep Apache-2.0. Third-party skills keep their own licenses.
Upgrading needs no other action.

## 7.10.27 — 2026-12-23

**Changed** — sync `find-skills` from `https://github.com/vercel-labs/skills` at `refs/tags/v1.12.2`.

## 7.10.26 — 2026-12-23

**Fixed** — point the setup guide to the current Flux MCP installation instructions, and the Improvement
Kata guide to the handbook page that shows its four steps.

## 7.10.25 — 2026-12-22

**Changed** — `conventional-release` explains how to stop dependency updates that never reach users from
publishing a release.

## 7.10.24 — 2026-12-22

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.23 — 2026-12-21

**Fixed** — keep plugin manifest JSON formatted when versions advance.

## 7.10.22 — 2026-12-21

**Changed** — sync `find-skills` from `https://github.com/vercel-labs/skills` at `refs/tags/v1.12.1`.

## 7.10.21 — 2026-12-21

**Fixed** — share fixture setup across the tests for assessment evidence timing and authority.

## 7.10.20 — 2026-12-21

**Changed** — reuse the same test helpers to read linked guidance in the survey and promotion checks.

## 7.10.19 — 2026-12-21

**Fixed** — restore repository-wide Go linting for the standalone tools and close offline
contract inputs before reporting validation errors.

## 7.10.18 — 2026-12-20

**Fixed** — format authored reference tables and agent examples. Package validation now checks
the documented survey filters even when the examples span multiple lines.

## 7.10.17 — 2026-12-19

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.16 — 2026-12-18

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.15 — 2026-12-17

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.14 — 2026-12-15

**Fixed** — complete the Codex listing with a description, starter prompts, and an icon.

## 7.10.13 — 2026-12-15

**Fixed** — check tracked upstream PRs for maintainer requests on every engineer run, even when
the portfolio survey is skipped, and escalate unanswered feedback before it goes stale.

## 7.10.12 — 2026-12-15

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.11 — 2026-12-14

**Changed** — `application-security`, authored in this marketplace at `e6504a91bcd8533433cedfad6ed8ee2dff30a14d`.

## 7.10.10 — 2026-12-14

**Fixed** — normalize formatting in the plugin's JSON examples, MCP configurations, and
isolation test reference table.

## 7.10.9 — 2026-12-14

**Fixed** — normalize the onboarding configuration and keep its JSON formatting stable when
bundled content digests are refreshed.

## 7.10.8 — 2026-12-13

**Fixed** — normalize Markdown tables and spacing in authored agent and skill documentation.
Bundled shell commands and tests now carry their executable permission in Git.
Authored shell scripts and libraries now follow the formatter's standard style.

## 7.10.7 — 2026-12-12

**Fixed** — the inline portfolio survey, which runs wherever the surveyor cannot, now applies
the surveyor's claim-branch scan and its bounded recovery for mandatory queries, which the survey
reference states in full, so a skills-only install that ships without the surveyor has them too, on
any runtime. Both forms now say that the branch writer's lane decides whether a claim also needs an
assignment, and the inline form says how a branch stem is normalised against an issue title.
It no longer selects an issue another writer has claimed, or drops a batch's good results when one
candidate fails, and it stops without splitting when a failure does not depend on the candidates.
Where subagents exist the survey still goes to the read-only `portfolio-surveyor`, and the
engineer definition now says what its guard does and does not keep out: the digest's fields are
still untrusted data. Other work goes to a subagent only when that clearly pays.

## 7.10.6 — 2026-12-12

**Changed** — sync `gitops-knowledge` from `https://github.com/fluxcd/agent-skills` at `refs/tags/v0.5.0`.

## 7.10.5 — 2026-12-11

**Changed** — sync `gitops-cluster-debug` from `https://github.com/fluxcd/agent-skills` at `refs/tags/v0.5.0`.

## 7.10.4 — 2026-12-10

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.3 — 2026-12-09

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.10.2 — 2026-11-26

**Changed** — sync `context7-mcp` from `https://github.com/upstash/context7` at `refs/tags/@upstash/context7-mcp@4.9.0`.

## 7.10.1 — 2026-11-25

**Fixed** — default-branch CI health excludes scheduled failures once GitHub confirms the workflow
was deleted. A failed lifecycle read leaves health unknown.

## 7.10.0 — 2026-11-23

**Added** — `unslop` refines rough drafts and existing screens through an audit and focused design
passes. The maintained skill adapts the method from Damir Sokolovsky's CC BY 4.0
[unslop](https://github.com/heydamir/unslop/tree/620163eedb3529d9cd23a3994ed8d287d06f760d/skills/unslop).
It uses the host's existing tools for authorized visual checks. Screenshots, story rendering, and
image-service setup have no bundled helper.

## 7.9.2 — 2026-11-23

**Changed** — sync `numina-stripe` from `https://github.com/Numina-Technologies/mcp` at `refs/heads/main`.

## 7.9.1 — 2026-11-23

**Fixed** — the `portfolio-surveyor` call-shape rule now says that `--jq` runs once per page. A
result that needs every page at once pipes `--paginate --slurp` into the allowlisted `jq`, because
`gh` refuses `--slurp` together with `--jq`. The rule told runs to reduce in-band with `--paginate`
and `--jq` but never mentioned this, and runs that wanted one cross-page result kept sending the
rejected combination: 98 failed calls in 33 of 54 sessions on 2026-11-22 alone.

## 7.9.0 — 2026-11-22

**Added** — a checkout of a PR's repository becomes one of the session's folders before the PR is
opened or adopted. Claude desktop ties a PR to a session by matching the PR's repository against the
origin of each session folder, not by where the checkout sits on disk. A product checkout made as a
superproject's submodule inside the session worktree, or as a clone in the scratch directory,
matched no folder. The app then refused Auto-fix for its PR and never counted the PR as the
session's work, so the session was not archived when the PR merged. A submodule checkout inside the
worktree, added with `request_directory`, is matched at once. A scratch-directory clone stays
unmatched even after `request_directory`. The `portfolio-maintenance` PR-driving procedure, its
delivery step 1 and the `agentic-engineer` isolation rule now say so.

## 7.8.11 — 2026-11-21

**Changed** — sync `context7-mcp` from `https://github.com/upstash/context7` at `refs/tags/@upstash/context7-opencode@0.2.2`.

## 7.8.10 — 2026-11-21

**Changed** — sync `web-design-guidelines` from `https://github.com/vercel-labs/agent-skills` at `refs/tags/agent-skills-5a37a6329fbad3666c3207392a6a7c0110e92efb`.

## 7.8.9 — 2026-11-21

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.8 — 2026-11-21

**Changed** — sync `golang-pro` from `https://github.com/Jeffallan/claude-skills` at `refs/tags/v0.4.21`.

## 7.8.7 — 2026-11-18

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.6 — 2026-11-16

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.5 — 2026-11-15

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.4 — 2026-11-14

**Changed** — remove the duplicate top-level `plugin.json`. Every supported tool reads
`.claude-plugin/plugin.json` instead, so installs and updates need no action.

## 7.8.3 — 2026-11-14

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.2 — 2026-11-14

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.1 — 2026-11-13

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.8.0 — 2026-11-13

**Added** — a parked PR is owned work, never a terminal state. The `agentic-engineer` definition,
the `portfolio-maintenance` run loop and its PR-driving procedure now say what a run does with a PR
parked through the deployment's blocked-work mechanism. An in-portfolio blocker is finishing work,
claimed and worked ahead of new pulls. An upstream blocker is re-checked against live upstream
state at least every 7 days, and each check weighs an engineering route: adapt, fork or patch,
isolate or replace the dependency, contribute upstream, or split out only the blocked part of a
grouped update. Once a dependency-update PR has been parked for 14 days, waiting stops counting as a
route. The agent takes engineering routes itself and keeps taking them, recording on the PR what it
tried, the next route, and when it will look again. Ownership stays with the agent. A park never
hands work to the maintainer, and no bound makes contacting the maintainer the outcome. A
maintainer-ask is only for a genuine question of direction, with the default the agent will act on,
and the work continues meanwhile. An update ecosystem at or near its open-PR limit with any PR parked
is a stall, and a PR that does not depend on its named blocker is unparked and driven. The
**Cadence** can set another bound. Automation-owned PRs stay outside these rules. A parked PR is
never merged while parked: the pre-merge recheck reads it, and parking disarms auto-merge and
leaves any merge queue. A blocker clears only when its fix is verifiably available to the product
(a scope or design decision once it is recorded and its change is in place), and one that cannot
be read never justifies unparking. A parked PR closes only when a newer update supersedes it or as
a deliberate rejection, never to free a slot. An ignore is tracked on an
in-portfolio issue until it is removed. The `portfolio-surveyor` and the survey procedure keep
every parked PR in the survey and never report it as finished; the deployment's own park
mechanism supplies its park facts. `parked-pr-ownership-contract.test.sh` pins
the clauses.

## 7.7.0 — 2026-11-13

**Added** — the `numina` MCP server, Numina's hosted server at `https://api.numina.app/mcp`. It
lets agents read a Danish company's books in Numina, a registered bookkeeping system, and write
drafts, bank matches, contacts, products and receipt uploads. It never books: a person books every
draft in Numina. It needs a Numina sign-in through OAuth, and the other servers keep working
without one. The README covers its scopes and what to deny.

**Added** — the `numina-stripe` skill from `https://github.com/Numina-Technologies/mcp` at
`refs/heads/main`, tree `9aac97fef5c13d43f1c92b2b76f7182f8d75b48f` (MIT, Numina Technologies). It
drafts each Stripe payout in Numina on the bank line it landed on, split into sales per VAT group,
refunds and fees, and leaves booking to a person. Numina's other skills were deliberately not
taken: Gmail receipts, Pleo, Google Sheets and the migrations.

It is **adopted with known defects** (#698), all reported upstream. Check its drafts before booking
them:

- It checks for the legacy `write:draft` scope, so a connection granted only `journal:write` is
  told to reconnect ([Numina-Technologies/mcp#13](https://github.com/Numina-Technologies/mcp/issues/13)).
- Two unmatched payouts of the same amount can be drafted against the wrong bank line (#13).
- For a manual payout it cannot tell which balance transactions belong to it (#13).
- Read literally, it puts Danish output VAT on EU business and non-EU sales too (#13).
- When a sale was already invoiced in Numina, its payout books that revenue a second time, and
  customer country and VAT number must be read from the charge, not the balance transaction
  ([Numina-Technologies/mcp#4](https://github.com/Numina-Technologies/mcp/issues/4)).
- Its setup link points at an anchor this plugin's README does not have; the Numina setup is under
  *Bundled MCP servers*.

## 7.6.8 — 2026-11-12

**Changed** — sync `code-review` from `https://github.com/coderabbitai/skills` at `refs/tags/v1.2.2`.

## 7.6.7 — 2026-11-12

**Changed** — sync `autofix` from `https://github.com/coderabbitai/skills` at `refs/tags/v1.2.2`.

## 7.6.6 — 2026-11-12

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.6.5 — 2026-11-12

**Changed** — sync `stripe-best-practices` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.6.4 — 2026-11-11

**Changed** — `write-readme` now says what the README of something people call (an action, a
command, a script, a module or a template) holds: what it is for, one working example, what goes
in and what comes out, and the constraints that change what a user does. Each requirement is
stated once, where the reader first needs it. The full contract is linked, not copied. How it works
inside, why it was built that way and how it was tested move to a design note, the contribution
guide or the review, and safety and setup steps stay. `product-documentation` carries the same rule
for user guides, and `product-engineering` for documentation written alongside a change (#687).

## 7.6.3 — 2026-11-11

**Changed** — the `product-engineering` and `agent-improvement` descriptions are shorter (554 and
588 characters, from 601 and 718), so both are inside the 600-character limit for first-party
skills. They name the same work as before; two fresh agents given 20 tasks chose the same skill
for every task with the old and the new text.

**Fixed** — three reference documents were reachable only through another reference:
`shared-code.md` and `tool-maturation.md` in `product-engineering`, and `prioritization-flow.md`
in `agent-improvement`. Each is now linked from its skill's entry file, and both entry files stay
inside their size budget. The authoring check's exception record is empty (#680).

## 7.6.2 — 2026-11-11

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.6.1 — 2026-11-11

**Fixed** — the default-branch CI classifier no longer loses a failed scheduled workflow when
`main` moves on. A scheduled run uses whatever head `main` had at its cron time, so the next merge
used to hide its failure. The classifier now also reads the branch's failed, timed-out and
startup-failed scheduled runs of the last 31 days on any head, plus each such workflow's newest
scheduled success, and keeps the workflow red until a later run of it succeeds. That costs three
reads per repository plus one per failing scheduled workflow, and an incomplete or capped answer
still means unknown. A scheduled workflow whose last failure is older than 31 days is not seen, and
manually dispatched or managed runs keep the current-head rule (#669).

## 7.6.0 — 2026-11-11

**Added** — two first-party skills for the rules around a product, both written from the
official texts and both careful to keep legal duties apart from recommendations.

`privacy-engineering` helps an agent notice personal data in a change and handle it under the
GDPR and the Danish Data Protection Act: what is collected and why, the legal basis, retention,
people's rights, providers and transfers, impact assessments and breach reporting. It marks
each statement as law, authority practice or practice, names when a person has to decide, and
has worked checklists for a contact form, analytics, customer accounts, a new provider and
stored files (#638).

`danish-business-rules` says which Danish rules a customer-facing site brings with it and
whether they apply: cookies, marketing messages, information before a purchase, the right to
withdraw, subscriptions, prices, invoices and accessibility. It starts from who the customer
is, gives each rule's section, and works through a brochure site, a consumer shop, a business
portal and a subscription checkout (#639).

Neither skill gives legal advice or says that anything is compliant. Each lists its sources
with the date they were read, what it does not cover, and a review plan with the next review
due by May 2027. Upstream candidates were compared first for both and none could be adopted;
the comparison is on the coverage page.

## 7.5.0 — 2026-11-10

**Added** — `application-security`, a first-party skill for the security decisions scanners cannot
make: who may read or change which record, how tenants are kept apart, and how to prove both
before code ships. It holds a fifteen-minute threat model with a filled example, the three levels
of access control, tenant isolation in the data layer and everywhere else data rests (with
PostgreSQL row-level security as a second line and its limits), webhook verification, uploads,
request limits and outbound requests, and the two-tenant test design with runnable examples in
Go and TypeScript. It names when to stop and escalate, and it sends scanning, pipeline hardening,
cluster tenancy and incident response to the skills that own them.

Seven upstream candidates were compared first and none could be adopted: each was a code scanner
or a review procedure, failed this marketplace's format validation, or carries share-alike terms
whose redistribution review is still open (#581). The comparison is on the coverage page (#640).

Every example was run before release: the Go and TypeScript tests fail when the tenant check is
removed, and the row-level security statements were checked on PostgreSQL 17.11.

## 7.4.0 — 2026-11-10

**Added** — `skill-lifecycle`, a first-party skill: how to decide whether to adopt, build or reject
an agent skill, and how to carry the decision through. It holds the research brief, the
adopt-or-build scorecard with its four pass-or-fail gates (licence, provenance, supply chain and
the correctness of the examples), the decision record, the rules for writing a first-party skill,
and the checklist for reviewing an update to an adopted skill. It pairs with `find-skills` for
discovery and `check-skills` for the security review, and leaves drafting and evaluation to the
host's own skill-authoring tool. This marketplace's commands and worked examples are in
`docs/skill-lifecycle.md` (#641).

## 7.3.0 — 2026-11-10

**Added** — `promql` and `prometheus` from `https://github.com/grafana/skills` at `refs/heads/main`:
Grafana Labs' guidance on writing and checking PromQL, and on Prometheus alert rules, recording
rules and Alertmanager routing. Both are text only. Their examples name Grafana Cloud and Grafana
Mimir as possible endpoints beside a plain Prometheus; nothing in them needs either. The upstream's
`opentelemetry` and `alerting-irm` skills are deliberately not bundled: the first sends telemetry to
Grafana Cloud by default, and the second configures Grafana's own alerting product.

Known upstream defects: two examples in the `promql` pattern library are wrong. Its "stale exporter"
test matches every healthy target, and its Alloy label-drop snippet is not valid configuration. Do
not copy either; #676 tracks the upstream fix, which the daily skill update will bring in.

## 7.2.9 — 2026-11-10

**Changed** — sync `context7-mcp` from `https://github.com/upstash/context7` at `refs/tags/@upstash/context7-mcp@4.6.0`.

## 7.2.8 — 2026-11-10

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.2.7 — 2026-11-09

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.2.6 — 2026-11-08

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.2.5 — 2026-11-07

**Changed** — sync `git-commit` from `https://github.com/github/awesome-copilot` at `refs/heads/main`.

## 7.2.4 — 2026-11-07

**Fixed** — the README named only one place for the files the `coroot` and GitHub helpers read:
`plugins/data/agentic-engineering-devantler-plugins`. The Code tab of the Claude desktop app can
run its own managed copy of the plugin, which reads `plugins/data/agentic-engineering-inline`
instead, so files put only in the first directory left `coroot` failing there with "Dynamic Client
Registration rejected (HTTP 401)". The README now names both directories, says that
`CLAUDE_CODE_PLUGIN_CACHE_DIR` moves them, and tells that error apart from the one Claude Code
reports when Coroot refuses a key it was sent. Nothing a consumer configures changes.

## 7.2.3 — 2026-11-07

**Changed** — sync `upgrade-stripe` from `https://github.com/stripe/ai` at `refs/heads/main`.

## 7.2.2 — 2026-11-07

**Changed** — sync `dependabot` from `https://github.com/github/awesome-copilot` at `refs/heads/main`.

## 7.2.1 — 2026-11-07

The plugin now passes the Claude plugin directory's blocking checks and carries the listing
details it asks for. Nothing a consumer configures changes.

**Fixed**

- `flux-operator-mcp` and `kubescape` start from POSIX `sh` scripts the plugin ships,
  [`scripts/flux-operator-mcp.sh`](scripts/flux-operator-mcp.sh) and
  [`scripts/kubescape-mcp.sh`](scripts/kubescape-mcp.sh), instead of an inline `sh -c` program the
  directory's validator cannot follow. They resolve `KUBECONFIG` exactly as before:
  `$HOME/.kube/config` when it is unset or empty, any other value unchanged. `.mcp.json` names them
  by `${CLAUDE_PLUGIN_ROOT}`, which Claude Code and VS Code substitute. Codex does not, so it now
  loads [`.codex-plugin/mcp.json`](.codex-plugin/mcp.json), a mirror of `.mcp.json` that runs the
  two scripts by their plugin-relative paths from the plugin's directory. Copilot CLI's handling of
  `${CLAUDE_PLUGIN_ROOT}` there is not verified.
- The `github-mcp-headers.sh` self-test no longer ships stub values shaped like GitHub tokens, which
  the directory's secret scan reported as a secret in a shipped file.

**Changed**

- `kubescape` scans no longer send Kubescape's version check, which carries a cluster ID and the
  node count, to Kubescape's update service: the launcher sets `KS_SKIP_UPDATE_CHECK=true` unless
  you set it yourself.

**Added**

- [`PRIVACY.md`](PRIVACY.md): the plugin collects no data itself; the policy lists what each bundled
  server sends and to whom. The README links it.
- `.claude-plugin/icon.png`, the Devantler Tech orb at 512 × 512, for the directory listing.
- The README's Claude Code install line.

## 7.2.0 — 2026-11-05

**Added** — `coroot`, the MCP endpoint at `/mcp` that Coroot serves itself, which accepts
service-account API keys from Coroot v1.26.8: application topology, alerts, SLO incidents, traces,
PromQL metrics and logs. Coroot checks every tool call against the caller's role, so with a
service account in the Viewer role the agents can investigate but cannot resolve alerts. In the
Enterprise Edition a Viewer's `investigate_anomaly` can still save its analysis onto an incident
when given an `incident_key`. The server reads its address from `COROOT_URL` in Claude Code's
environment. The new `scripts/coroot-mcp-headers.sh` sends the API key from `coroot-api-key` in
the plugin data directory only when Claude Code connects to the address pinned in `coroot-url`
there, followed by `/mcp`, over `https://` or loopback `http://`; so neither the address nor the
key goes into any repository, and a changed `COROOT_URL` cannot redirect the key (someone who
controls Claude Code's whole environment still could, through its proxy settings).

### Upgrading to 7.2.0

Nothing is required. Until `COROOT_URL` and the two files are set, `coroot` shows a
missing-variable warning or a failed connection and the other servers keep working. To use it, set
them up as the README's *Bundled MCP servers* section describes. Copilot CLI, VS Code and Codex
are expected to need their own MCP settings for Coroot.

## 7.1.1 — 2026-11-04

**Fixed** — the README now says why `github` excludes `delete_repository` although a plain probe
never lists it: GitHub offers it only to clients that speak MCP protocol 2026-07-28 and declare
elicitation, as Claude Code 2.1.317 does. A self-test now fails if any excluded tool leaves
`github`'s list, or if `github-ghas-tools` loses its read-only endpoint, its read-only header or
its toolsets.

## 7.1.0 — 2026-11-04

The plugin now carries the agents' wider workspace: design, product management, marketing,
finance and productivity skills beside the engineering ones, servers for more of the platform's
services, and the official mail, calendar, LinkedIn and Codex Security connections, offered by a
new Codex manifest and named by a new skill wherever a plugin cannot switch them on.

**Added — skills**

- 43 skills from `https://github.com/anthropics/knowledge-work-plugins` at `refs/heads/main`:
  - Engineering: `architecture`, `debug`, `deploy-checklist`, `documentation`,
    `incident-response`, `standup`, `system-design`, `tech-debt` and `testing-strategy`.
  - Design: `accessibility-review`, `design-critique`, `design-handoff`, `design-system`,
    `research-synthesis`, `user-research` and `ux-copy`.
  - Product Management: `competitive-brief`, `metrics-review`, `product-brainstorming`,
    `roadmap-update`, `sprint-planning`, `stakeholder-update`, `synthesize-research` and
    `write-spec`.
  - Marketing: `brand-review`, `campaign-plan`, `content-creation`, `draft-content`,
    `email-sequence`, `performance-report` and `seo-audit`.
  - Finance: `audit-support`, `close-management`, `financial-statements`, `journal-entry`,
    `journal-entry-prep`, `reconciliation`, `sox-testing` and `variance-analysis`.
  - Productivity: `memory-management`, `start`, `task-management` and `update`.
- `check-skills` from `https://github.com/openai/codex-security` at `refs/tags/npm-v0.8.3`: a
  read-only safety review of a skill before it is installed.
- `workspace-conventions`, maintained here: the productivity skills keep their state in
  `CLAUDE.md`, `memory/`, `TASKS.md` and `dashboard.html`; this sends it to `AGENTS.md`, the
  agent's native memory and the project's issue tracker instead.
- `connector-setup`, maintained here: which official connector to ask for when a task needs mail,
  calendar, LinkedIn or a Codex Security cloud scan, how to request it in Claude and in Codex, and
  never to work around a missing one.

Not bundled: those plugins' connectors (Asana, Atlassian, Linear, Notion, Slack, Figma, HubSpot,
Snowflake and others), the Productivity dashboard template, Anthropic's Engineering `code-review`
(CodeRabbit's `code-review` has the name) and Marketing's `competitive-brief` (Product
Management's has the name), and Codex Security's other skills, which need that plugin's own server.

**Added — MCP servers** for the platform's services:

- `kubescape`: the Kubescape CLI's own read-only server (`kubescape mcpserver`), for the results
  the in-cluster operator stores, started through the same `KUBECONFIG` wrapper as the Flux server.
  It needs the `kubescape` CLI, and it downloads Kubescape's released policy bundle from GitHub at
  start.
- `terraform-registry`: HashiCorp's `terraform-mcp-server` with only its `registry` toolset, for
  public provider and module documentation. It needs the `terraform-mcp-server` binary.
- `cloudflare-docs` and `aws-knowledge`: Cloudflare's and AWS's hosted documentation servers,
  read-only and needing no account.

Not bundled: FleetDM's `fleet-gitops` skill, whose helper is a Python script; FleetDM is disabled
on the platform. Coroot's MCP endpoint waits for a read-only service account the auth proxy lets
through. Cilium, Kyverno, Crossplane, CloudNativePG, OpenBao, Hetzner and the smaller services have
no official or maintained read-only resource yet.

**Added — Codex manifest.** `.codex-plugin/plugin.json` repeats the portable manifest and adds an
`.app.json` offering iCloud Mail, iCloud Calendar, LinkedIn and Codex Security Cloud as optional
apps, so Codex lists them with the plugin. Each still needs the user's own sign-in.

**Added — `CONNECTORS.md`**, which maps the `~~category` placeholders in Anthropic's skills to what
this plugin provides.

**Changed**

- The marketplace's skill-spec check accepts the `argument-hint` and `user-invocable` frontmatter
  fields Claude Code and VS Code read, which many of the new skills use, and still rejects every
  other field the Agent Skills specification does not define. CI also reads each skill and its
  spec view with `skills-ref read-properties` and fails unless they match.
- `github` also excludes `delete_repository`. A Claude Code session on 7.0.0 received it although
  direct probes of the same toolsets did not, so 7.0.0 exposed it there.
- `validate-manifests.sh` checks a Codex manifest and its app list, and `bump-plugin-version.sh`
  moves a Codex manifest's version with the other four manifests. The daily skill sync stages and
  publishes it too.

### Upgrading to 7.1.0

Nothing is required. Install `kubescape` and `terraform-mcp-server` (for example with Homebrew)
where the agents should use those servers; until then each reports a failed connection. To give
the agents mail, calendar or LinkedIn, connect the official connector `connector-setup` names: in
Claude through claude.ai's connector settings, and in Codex from the apps the plugin now offers.

## 7.0.0 — 2026-11-04

SvelteKit replaces Astro as the frontend stack the agents are equipped for, and the plugin now
carries the GitHub, CodeRabbit, Context7 and Stripe tooling the agents otherwise needed separate
plugins or connectors for.

**Removed** — `astro`, previously from `https://github.com/astrolicious/agent-skills`. The
portfolio this plugin serves builds its sites with SvelteKit.

**Added — skills**

- `svelte-core-bestpractices` from `https://github.com/sveltejs/ai-tools` at
  `refs/tags/@sveltejs/mcp@0.1.30`: the Svelte team's guidance on writing modern Svelte 5 code.
- `code-review` and `autofix` from `https://github.com/coderabbitai/skills` at `refs/tags/v1.1.1`:
  a local review with the CodeRabbit CLI, and working through CodeRabbit's review threads on a pull
  request.
- `context7-mcp` from `https://github.com/upstash/context7` at
  `refs/tags/@upstash/context7-mcp@4.5.0`: looking up current library documentation through the
  `context7` server.
- `stripe-best-practices`, `stripe-docs` and `upgrade-stripe` from `https://github.com/stripe/ai`
  at `refs/heads/main`: Stripe integration guidance, Stripe's documentation through the Stripe CLI,
  and API and SDK upgrades.

**Added — MCP servers**

- `svelte`, the Svelte team's hosted server at `https://mcp.svelte.dev/mcp`: Svelte 5 and SvelteKit
  documentation, the `svelte-autofixer` and playground links, all read-only and needing no
  sign-in. The hosted server is used instead of `npx -y @sveltejs/mcp`, so nothing is downloaded or
  run locally. The autofixer and playground tools send the code they are given to Svelte's service,
  and the playground link carries that code.
- `github`, GitHub's remote server with the `context`, `repos`, `issues`, `pull_requests`, `users`,
  `actions`, `labels` and `projects` toolsets, signed in like `github-ghas-tools`. **It can write to
  GitHub as the signed-in account**: issues and sub-issues, labels, comments and replies, branches,
  new pull requests and project items. Merging, editing or promoting a pull request, writing or
  resolving reviews, updating a pull request branch, creating or forking repositories, writing files
  and running workflows are excluded, so they stay on `gh` and git, where a consumer's rules apply.
- `context7`, Upstash's hosted Context7 server at `https://mcp.context7.com/mcp`, read-only and
  needing no account.
- `stripe`, Stripe's hosted server at `https://mcp.stripe.com`, signed in through OAuth. **Every
  tool is offered, including `stripe_api_write` and the Treasury tools that move money**; grant only
  the accounts and permissions your agents need on Stripe's consent page.

Not bundled: the Svelte plugin's `svelte-code-writer` skill, which drives the same tools through
`npx`, and its `svelte-mcp-feedback` skill, which files reports with the Svelte team; CodeRabbit's
agent and slash command, which come only with its plugin; Context7's `find-docs` and `context7-cli`
skills, which run its CLI through `npx`; and Stripe's paying, purchasing and payee-lookup skills, its
Connect, Metronome and Stripe Apps skills and its plugin's hooks.

**Changed**

- `github-ghas-tools` now uses GitHub's read-only endpoint, `https://api.githubcopilot.com/mcp/readonly`.
  Claude Code loads only the first of two plugin servers with the same URL, so sharing `github`'s
  URL would have dropped it; `validate-manifests.sh` now refuses two servers with one URL.
- Every hosted server reaches its third party on every call, so the documentation now says to
  disable a server, not deny single tools, when your agents must not contact that party.

### Upgrading to 7.0.0

If your agents still work on Astro sites, install the `astro` skill from its upstream yourself, at
user scope and for your agent, for example
`gh skill install astrolicious/agent-skills astro --scope user --agent claude-code`. A
non-interactive install otherwise goes to the current project only, and for GitHub Copilot.

The new `github` and `stripe` servers can change things. Before your agents' next run, decide what
they may do: deny `github` or `stripe` tools in your tool permissions, or disable either server,
where the plugin should not write. Sign in to `stripe` through `/mcp` in Claude Code when you want
it; until then it reports that it needs authentication. If you used CodeRabbit's, Context7's or
Stripe's own plugins or connectors only for what this release bundles, you can remove them.

## 6.8.1 — 2026-11-04

**Fixed** — the bundled Flux tooling now works out of the box:

- `flux-operator-mcp` refuses to start without a `KUBECONFIG` environment variable, so on a host
  that relies on the default `~/.kube/config` it never connected. The plugin now starts it through
  `sh`, which sets `KUBECONFIG` to `$HOME/.kube/config` only when it is unset or empty and keeps
  any non-empty value, including a list of paths. With neither `KUBECONFIG` nor `HOME` set it
  exits with a message. The server still runs `--read-only`.
- **This widens what such a host's sessions can read.** Where the server used to fail to start,
  every session that loads the plugin, unattended runs included, can now read every cluster in
  `~/.kube/config`: the read-only `set_kubeconfig_context` tool switches between its contexts, and
  workload logs are readable (Secret values are masked by default). To narrow it, set `KUBECONFIG`
  to a file holding only the contexts the agents may read, or deny or disable the server.
- **Windows regression:** the server now needs a POSIX `sh` on `PATH`. A Windows host without one,
  which could start the server before when `KUBECONFIG` was set, no longer can.
- `flux-troubleshooter` allowlisted the Flux tools only as `mcp__flux-operator-mcp__<tool>`, which
  matches a server you configured by hand, not the one this plugin bundles, which Claude Code names
  `mcp__plugin_agentic-engineering_flux-operator-mcp__<tool>`. It now lists both
  ([#635](https://github.com/devantler-tech/agent-plugins/issues/635)).

## 6.8.0 — 2026-11-04

**Added** — everything the agents need, in this one plugin
([ADR 0017](../../docs/adr/0017-agentic-engineering-bundles-the-agents-toolbox.md)):

- The skills, agent and MCP server of the retired `github`, `go`, `gitops-kubernetes`,
  `engineering-practices` and `frontend-design` plugins: 19 skills and the `flux-troubleshooter`
  agent, unchanged, and the `flux-operator-mcp` server, which now starts with `--read-only`. The
  `ksail` plugin stays separate; enable it alongside this one when your agents use KSail.
- `github-actions-efficiency`, `github-actions-hardening`, `dependabot`, `secret-scanning` and
  `codeql` from `https://github.com/github/awesome-copilot` at `refs/heads/main`, and
  `dependency-scanning` from `https://github.com/github/copilot-advanced-security-plugin` at
  `refs/heads/main`.
- `siderolabs` (Talos Linux and Omni) from `https://github.com/siderolabs/docs` at `refs/heads/main`.
- `github-ghas-tools`, GitHub's remote MCP server limited to its security toolsets and held
  read-only by `X-MCP-Readonly`, signed in from Claude Code through `scripts/github-mcp-headers.sh`
  with the github.com GitHub CLI login or a `github-token` file in the plugin data directory; and
  `siderolabs-docs`, Sidero Labs' public documentation search. See the
  [README](README.md#bundled-mcp-servers).
- A [stacked pull requests guide](skills/product-engineering/references/stacked-pull-requests.md)
  for `product-engineering` and PR driving: when a stack pays off, and merging one layer at a time,
  bottom first, never with `gh stack merge`.

### Upgrading to 6.8.0

If you installed any of the retired plugins, install and enable `agentic-engineering@devantler-plugins`
and remove the retired ones. The marketplace's `renames` map points every retired name at this
plugin, but do not rely on it alone:

- **Claude Code** may report the migrated plugin as not cached until you install it once:
  `/plugin install agentic-engineering@devantler-plugins`. Check afterwards that it is enabled
  wherever the old plugins were, including at user scope.
- **GitHub Copilot CLI and VS Code** have no record of the rename for you to read here, because this
  note ships inside the plugin you are moving to. The
  [installation guide](../../docs/installation.md#moving-from-the-retired-category-plugins) carries
  the same steps.
- **The migration widens what you run.** Someone who had only `go` or `frontend-design` now also
  gets the four agents, the GitHub sign-in helper (a bash script Claude Code runs on each
  connection), GitHub's remote MCP server carrying your github.com login, and Sidero Labs' public
  documentation server. Review the [bundled MCP servers](README.md#bundled-mcp-servers) and deny
  the servers or tools you do not want in your tool permissions.

## 6.7.2 — 2026-11-02

**Changed** — require each third-party contribution to enable the requested product outcome.
Inherited CI failures stay on the original contribution; unrelated upstream maintenance needs
an explicit request from the consuming maintainer. Required validation and review gates remain.

## 6.7.1 — 2026-11-02

**Changed** — remove deleted upstream references from validation examples and historical notes.
Maintained skill interfaces are unchanged.

## 6.7.0

2026-11-01

- Own and validate maintained first-party skills in this plugin; external skills retain upstream provenance and refresh protection.

Every released version of this plugin, newest first, with the upgrade steps each breaking release
needs. The [plugin README](README.md) describes the plugin as it is today; its history and its
version-to-version upgrade paths live here.

A plugin's **version is its cache key** — runtimes cache plugins by
`<marketplace>/<plugin>/<version>`, so an install that never moves off an old version keeps serving
that version's definitions with no error and no drift signal. Confirm which version a deployment
actually loaded before assuming it has a change listed below.

Only versions that reached `main` are listed; a version number bumped in a pull request that was
superseded before merge was never published and does not appear.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the plugin follows
[semantic versioning](https://semver.org/spec/v2.0.0.html).

**Crossing a breaking release?** Apply the upgrade sections in ascending order —
[2.0.0](#upgrading-to-200) → [3.0.0](#upgrading-to-300) → [4.0.0](#upgrading-to-400) →
[5.0.0](#upgrading-to-500) → [6.0.0](#upgrading-to-600) — and complete every one that lies between the installed version and the
new one before re-enabling unattended writes. Stopping early resumes writes with the retired FinOps
schedule still armed, or with a schedule pointing at an entrypoint that no longer resolves.

## 6.6.10 — 2026-10-31

**Changed** — sync `grilling` from `https://github.com/mattpocock/skills` at `refs/tags/v1.3.2`.

## 6.6.9 — 2026-10-26

**Fixed** — survey review accounting recognizes first-line Bugbot commands with
trailing text or connector-added footers. A command below a disclosure line
neither pairs nor closes the marker window; a longer command-name prefix also
does not count. Request emission, authentication,
head binding and review/readiness gates remain unchanged.

## 6.6.8 — 2026-10-25

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.28.1`.

## 6.6.7 — 2026-10-25

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.28.0`.

## 6.6.6 — 2026-10-25

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.27.3`.

## 6.6.5 — 2026-10-25

**Fixed** — the portfolio surveyor identifies incomplete triage from native issue types and the
consuming contract's required metadata. Optional label absence alone no longer makes an issue or
pull request untriaged. Forges without native issue types retain their declared triage scheme,
and incomplete reads remain unknown ([#599](https://github.com/devantler-tech/agent-plugins/issues/599)).

Update the installed plugin to load this correction; existing versioned caches remain unchanged.

## 6.6.4 — 2026-10-24

**Added** — `resources/THIRD-PARTY-NOTICES.md` records the upstream license, copyright notice
and license text (or the file holding it) of the bundled `find-skills`, `grilling` and `prototype` skills; keep it when you redistribute those skills
([#582](https://github.com/devantler-tech/agent-plugins/issues/582)).

## 6.6.3 — 2026-10-23

**Fixed** — apply testing requirements in proportion to the change. Prefer applicable official
testing frameworks and established tools, assess whether a test can meaningfully establish its
intended result, and avoid redundant committed or scratch harnesses around existing test
infrastructure. Record infeasible automation and validation limits without waiving required checks
([#591](https://github.com/devantler-tech/agent-plugins/issues/591)).

## 6.6.2 — 2026-10-18

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.27.0`.

## 6.6.1 — 2026-10-18

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.27.0`.

## 6.6.0 — 2026-10-17

**Added** — the Engineer's isolation rule covers scratch files. Every worker one session
dispatches shares that session's scratch directory, so the Engineer starts each scratch file's name
with a token unique to its worker (the issue or PR number, plus a worker tag when two workers share
one item) and a purpose word, and gives every worker it dispatches its own token in its brief. A
consuming deployment measured 13 scratch names each written by two to four workers in one day
([#579](https://github.com/devantler-tech/agent-plugins/issues/579)).

## 6.5.0 — 2026-10-16

**Added** — the Engineer reads every dependency update, regardless of author, as a
release range before it promotes or merges one. It runs the bundled `product-engineering` skill's
upstream release review, assessing every announced change against the product. Relevant fixes
retire workarounds, useful capabilities are adopted, and applicable breaking changes, deprecations
and removals receive adaptations. Security fixes, changed defaults, end of life and regressions
also receive a product-specific disposition. The review is recorded on the update pull request
(original upstream review 279).

## 6.4.2 — 2026-10-16

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.26.0`.

## 6.4.1 — 2026-10-15

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.26.0`.

## 6.4.0 — 2026-10-15

**Added** — the supplemental `product-documentation` skill for user documentation sites,
including task-focused writing, verified examples, site navigation and public publication checks.
The Engineer loads it on demand with the relevant framework guidance; its three preloaded skills
and the consuming deployment's authorization boundaries are unchanged.

## 6.3.5 — 2026-10-15

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.24.1`.

## 6.3.4 — 2026-10-12

**Fixed** — the Engineer has an exit when a review keeps returning new findings. When a second
round of fixes still draws new findings, or a review repeats a kind of finding an earlier one raised,
it reads all findings as one set, reshapes the change once and records that on the pull request. If
findings continue two rounds later it parks the pull request until a scope or design decision is
made; a parked pull request gets no further finding fixes or review requests. A part moved to a
follow-up issue keeps the original issue open when that issue requires it. What counts as ready is
unchanged
([#566](https://github.com/devantler-tech/agent-plugins/issues/566)).

## 6.3.3 — 2026-10-09

**Fixed** — the Engineer and Improver use the shared upstream contribution procedure for
third-party PRs: private internal review, an explicit Ready for Review handoff, and plain-English
replies to received maintainer feedback. Routine updates stay in the PR title and description.
Portfolio-owned definition repositories retain the existing promotion and merge gate.

## 6.3.2 — 2026-10-09

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.23.0`.

## 6.3.1 — 2026-10-08

**Changed** — sync `self-improvement` from the former standalone skills source at `refs/tags/v1.22.0`.

## 6.3.0 — 2026-10-08

**Changed** — prioritize important, refined Ready work within downstream Kanban capacity instead of
age-only intake. Finish started work and due verification first, preserve original waiting and
blocked clocks, and compare product outcomes and cost of waiting against end-to-end effort.
Consumers supply board states, WIP ceilings and freshness bounds; missing evidence holds new starts.
Historical prioritization metrics retain their original rubric and denominator; value-pull-v1 is a
separate cohort, not a claim of measured lead-time improvement.

## 6.2.5 — 2026-10-08

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.22.0`.

## 6.2.4 — 2026-10-08

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.22.0`.

## 6.2.3 — 2026-10-08

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.22.0`.

## 6.2.2 — 2026-10-08

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.21.38`.

## 6.2.1 — 2026-10-08

**Fixed** — raw JSON validation uses bounded byte windows so large Actions responses
finish promptly on macOS and Linux. Original-byte retention, UTF-8 checks, surrogate
escape rejection and decoded-key uniqueness remain strict. Regression coverage checks
multi-megabyte responses, window-edge escapes and incomplete or failed pagination.

## 6.2.0 — 2026-10-07

**Added** — two MIT-licensed skills from `mattpocock/skills` at `refs/tags/v1.3.1`:
`grilling` and `prototype`.
Complete upstream resources and native update provenance are retained. The plugin includes Matt
Pocock's copyright and MIT permission notice and documents how the techniques supplement the
existing consumer contract.

**Fixed** — required package validation binds the distributed notice to each imported skill's
recorded upstream tree and source commit. A changed notice, moved source or failed public read
refuses an update until its provenance and licensing have been reviewed.

## 6.1.14 — 2026-10-07

**Fixed** — the portfolio surveyor reads an Advance candidate's labels in its existing blocker and
sub-issue read, reports them on the candidate's row, and judges a label-based skip from that read
only. A missing, cut-short or malformed label list makes the candidate `QUERY-UNKNOWN`; a search
row that dropped a label can no longer make a parked issue read as actionable.

## 6.1.13 — 2026-10-06

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.21.36`.

## 6.1.12 — 2026-10-05

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.21.31`.

## 6.1.11 — 2026-10-05

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.21.29`.

## 6.1.10 — 2026-10-05

**Fixed** — read-only command admission rejects unresolved quoted special parameters, inspects filter programs after option terminators, and requires Git suppression flags to be actual options. Runtime JSON observations reject unpaired Unicode surrogate escapes before comparing identities.

## 6.1.9 — 2026-10-05

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.21.27`.

## 6.1.8 — 2026-10-05

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.21.27`.

## 6.1.7 — 2026-10-05

**Fixed** — intercepted runtime support must exist by the assessment time.
Forge observations reject altered original Unicode and literal NUL bytes before capture,
and duplicate-field refusals survive input without a final newline.
Autonomy recommendations remain offline and advisory.

## 6.1.6 — 2026-10-04

**Fixed** — positive autonomy proof must exist by the assessment time, malformed synthetic
declarations are refused, and incomplete pagination preserves unknown review counts. Installed
evidence commands have integration coverage for valid inputs, malformed bytes and failed reads.
Autonomy recommendations remain offline and advisory.

## 6.1.5 — 2026-10-04

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.21.24`.

## 6.1.4 — 2026-10-04

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.21.24`.

## 6.1.3 — 2026-10-04

**Changed** — sync `self-improvement` from the former standalone skills source at `refs/tags/v1.21.22`.

## 6.1.2 — 2026-10-04

**Fixed** — retained review observations refuse repeated decoded JSON keys before counting threads
or failed workflow results. Survey projections require complete GraphQL envelopes, exact issue
identities, integer summaries and terminal census pagination. Routing verification references need
visible content. Consumer onboarding includes the shared raw JSON observer; all routing remains advisory.

## 6.1.1 — 2026-10-04

**Fixed** — autonomy assessments require distinct stage records, bind protected requests before
retaining the incumbent, and preserve independently bound runtime failures when their counterpart
report is incomplete. Recommendations remain advisory and never admit execution or run recovery.

## 6.1.0 — 2026-10-04

**Added** — optional offline autonomy assessments join consumer classifications, exact capability
scope, immutable plan/method/control identities, current replacement proof, per-report runtime path
coverage and scoped recovery. The packaged command is disabled by default and always advisory: it
never grants execution, authenticates supplied reports, changes runtime settings or runs recovery.
See the [consumer guide](AUTONOMY.md) and synthetic example for the input contract and result meanings.

## 6.0.0 — 2026-10-04

**Breaking** — guarded local Git reads require `GIT_NO_LAZY_FETCH=1` in the process environment
shared by the guard and the admitted command. Missing objects fail locally and remain unknown.

### Upgrading to 6.0.0

Export `GIT_NO_LAZY_FETCH=1` in the runtime process that invokes both the guard and Git before
resuming guarded reads. A missing or different value is denied. Keep the existing telemetry and
pager settings, and verify the new environment with the bundled local-object behavior test before
resuming unattended use. This release does not change installed runtime settings automatically.

**Fixed** — review-thread counting rejects GraphQL errors even when a partial response includes
plausible thread data. Remote default-branch CI reads require complete page envelopes; a bare array
cannot establish that collection finished. Offline array inputs remain supported.

**Fixed** — package validation rejects unterminated desired-state and provenance inventories.
Generated-file helpers serialize destination backups, replacements and recovery under one checkout lock.
Failed batches preserve outside edits detected during recovery and retain the original backup.

## 5.6.11 — 2026-10-04

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.21.16`.

## 5.6.10 — 2026-10-03

**Changed** — sync `agent-improvement` from the former standalone skills source at `refs/tags/v1.21.8`.

## 5.6.9 — 2026-10-03

**Fixed** — review-thread counts require a finished pagination chain, unique thread identities
and the requested repository and PR on every page. Incomplete or contradictory reads stay unknown.

**Fixed** — default-branch CI classification rejects unrecognized outcomes, duplicate run
identities and invalid numeric identifiers before a result can clear a previous failure.
Repeated selectors refuse before collection so later arguments cannot replace the requested target.
Both bundled remote collectors bind their reads to github.com.

## 5.6.8 — 2026-10-02

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.21.0`.

## 5.6.7 — 2026-10-01

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.20.2`.

## 5.6.6 — 2026-10-01

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.20.1`.

## 5.6.5 — 2026-10-01

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.20.0`.

## 5.6.4 — 2026-10-01

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.19.0`.

## 5.6.3 — 2026-10-01

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.18.0`.

## 5.6.2 — 2026-09-30

**Changed** — sync `agent-instructions` from the former standalone skills source at `refs/tags/v1.17.2`.

## 5.6.1 — 2026-09-29

**Fixed** — `portfolio-surveyor` reports `subissues=<completed>/<total>` only on the Advance
candidates its dependency query deepens. 5.6.0 asked for the counts on every ranked candidate, but
only a deepened candidate has them, so the rule asked a surveyor to invent a count or to run one more
query per ranked row.

## 5.6.0 — 2026-09-29

**Added** — `portfolio-surveyor` reads each Advance candidate's sub-issue counts in the same query
as its blocker counts, and reports them as `subissues=<completed>/<total>`. When every child is
closed it adds `DELIVERY-CHECK`, so the consumer checks whether the work already shipped before
starting it. This is evidence only: the surveyor never skips, down-ranks or closes a candidate on it.
A missing or malformed summary makes the candidate `QUERY-UNKNOWN`, like the blocker summary.

## 5.5.5 — 2026-09-25

**Fixed** — `portfolio-surveyor` reads a measurement issue's due date only from the measurement
condition in its body, never from `createdAt`, and reports a relative or unparseable condition as
unresolved rather than past due. It fetches the body of each issue it is about to nominate, and
reports an unresolved measurement on its own digest row as a candidate-scoped unknown.

## 5.5.4 — 2026-09-25

**Changed** — sync `self-improvement` from the former standalone skills source at `refs/tags/v1.17.1`.

## 5.5.3 — 2026-09-25

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.17.1`.

## 5.5.2 — 2026-09-25

**Changed** — sync `portfolio-maintenance` from the former standalone skills source at `refs/tags/v1.17.0`.

## 5.5.1 — 2026-09-25

**Fixed** — the surveyor no longer reports the engineer's own review findings as maintainer
instructions. A review round puts its disclosure on the review body and not on each inline comment,
so the surveyor now attributes an inline review comment by the review it belongs to. Only a top-level
comment inherits that attribution: a reply is judged on its own, so the maintainer's reply inside a
thread the engineer opened still reaches the orchestrator, as does any comment under an undisclosed
review.
([devantler-tech/monorepo#2835](https://github.com/devantler-tech/monorepo/issues/2835))

## 5.5.0 — 2026-09-25

**Added** — the **Trust gate** can declare a **maintainer-PR driving** fact, `hands-off` or
`attribution-only`, and the engineer reads it before updating, rebasing, pushing to, promoting,
merging or closing a PR under the maintainer's own login.

- `hands-off` is the default when the fact is absent or unreadable. The engineer drives such a PR
  only when it created that PR **and** the body carries no interactive-session marker, so a PR the
  maintainer took over interactively is no longer driven just because the engineer opened it.
- `attribution-only` gives the engineer every such PR under the deployment's own active-work rules.
  The creation record and the marker then only decide whose comments are whose, and an actionable
  maintainer comment on a PR the engineer did not create stays a named blocker until it is resolved.

The surveyor's `disclosure` rule now names the same fact, so neither definition reads as settling
the question alone. **A deployment that already lets the engineer drive every PR in its portfolio
should declare `attribution-only`**; without it, the engineer leaves interactive PRs alone.
([#201](https://github.com/devantler-tech/agent-plugins/issues/201))

## 5.4.0 — 2026-09-25

**Added** — the Agentic Engineer's remote-wait rule now covers the waits it used to leave open. A
sleep-and-re-query loop moved into a backgrounded or detached command is still a busy-wait and counts
as the run's one watcher. A watcher whose completion re-invokes the session keeps that session open,
so the run must stop it before ending, or not arm it when nothing depends on it. The engineer never
arms a watcher and then ends its turn with nothing else to do: it either works on something else
while the watcher runs or ends the run and leaves the target to the next invocation.
([devantler-tech/monorepo#3003](https://github.com/devantler-tech/monorepo/issues/3003))

## 5.3.1 — 2026-09-25

**Changed** — sync `product-engineering` from the former standalone skills source at `refs/tags/v1.14.0`.

## 5.3.0 — 2026-09-24

**Added** — the bundled `agent-improvement` skill moves to upstream `v1.13.0`, and the Agent Improver now
scores prioritization and flow on every run, separately from throughput. It counts easy,
substantive and unclassified work, and records how old the oldest actionable issue was whenever easier
work was chosen instead. The entrypoint's scorecard lists the new parameter, and a reference and an
optional offline calculator (`measure-flow.jq`) describe the measurement.

## 5.2.4 — 2026-09-24

**Docs** — the plugin README gives a worked onboarding for the Agent Improver.
([#240](https://github.com/devantler-tech/agent-plugins/pull/240))

## 5.2.3 — 2026-09-23

**Fixed** — the surveyor copies every branch name, head SHA and lane prefix from the values it read
for a PR, and writes `unknown` when it did not read one. It no longer builds a branch name from the
consumer's naming convention, which had attributed another lane's PR to the orchestrator.
([devantler-tech/monorepo#2739](https://github.com/devantler-tech/monorepo/issues/2739))

## 5.2.2 — 2026-09-23

**Fixed** — onboarding installs `scripts/surveyor-forge-readonly.sh` with every other required runtime
asset and makes only its wiring conditional, so a runtime that passes commands as arguments no longer
omits a file the desired state requires. ([#161](https://github.com/devantler-tech/agent-plugins/issues/161))

## 5.2.1 — 2026-09-22

**Fixed** — the surveyor takes its unresolved-review-thread count from a bundled helper that reports
unknown, never zero, when a read fails or stops short of every page; the read-only guard admits that
helper only when it runs alone. Deployments that load runtime assets individually must also install
`scripts/count-unresolved-review-threads.sh`. ([#235](https://github.com/devantler-tech/agent-plugins/pull/235))

## 5.2.0 — 2026-09-22

**Changed** — the plugin README describes the plugin as it is; released versions and the upgrade
steps for each breaking release moved into this changelog.
([#234](https://github.com/devantler-tech/agent-plugins/pull/234))

**Added** — both write-capable roles route a generic improvement to the upstream that authors the
definition rather than into a consumer's own copy of it, and the README states the same routing for
people, with how to send one.
([#234](https://github.com/devantler-tech/agent-plugins/pull/234))

## 5.1.8 — 2026-09-21

**Fixed** — fail closed when an issue row has no issueType key. ([#230](https://github.com/devantler-tech/agent-plugins/pull/230))

## 5.1.7 — 2026-09-21

**Fixed** — keep issue aggregation inside jq. ([#228](https://github.com/devantler-tech/agent-plugins/pull/228))

## 5.1.6 — 2026-09-20

**Fixed** — keep workflow log bodies out of digests. ([#226](https://github.com/devantler-tech/agent-plugins/pull/226))

## 5.1.5 — 2026-09-19

**Fixed** — define classifier output contract. ([#222](https://github.com/devantler-tech/agent-plugins/pull/222))

## 5.1.4 — 2026-09-17

**Fixed** — report GitHub-managed PR check failures as managed-failing. ([#219](https://github.com/devantler-tech/agent-plugins/pull/219))

## 5.1.3 — 2026-09-16

**Changed** — update agent skills. ([#216](https://github.com/devantler-tech/agent-plugins/pull/216))

## 5.1.2 — 2026-09-15

**Fixed** — let the deployment decide whether external PRs may be merged. ([#215](https://github.com/devantler-tech/agent-plugins/pull/215))

## 5.1.1 — 2026-09-15

**Fixed** — fail closed on stale CI runs.

## 5.1.0 — 2026-09-12

**Added** — evaluate subscription routing policy explicitly. ([#210](https://github.com/devantler-tech/agent-plugins/pull/210))

## 5.0.4 — 2026-09-12

**Changed** — update agent skills. ([#211](https://github.com/devantler-tech/agent-plugins/pull/211))

## 5.0.3 — 2026-09-09

**Changed** — update agent skills. ([#208](https://github.com/devantler-tech/agent-plugins/pull/208))

## 5.0.2 — 2026-09-06

**Changed** — guard surveyor review contracts upstream. ([#206](https://github.com/devantler-tech/agent-plugins/pull/206))

## 5.0.1 — 2026-09-06

**Fixed** — expose the guarded classifier path. ([#205](https://github.com/devantler-tech/agent-plugins/pull/205))

## 5.0.0 — 2026-09-06

**Changed (breaking)** — spend stewardship is explicitly opt-in and default-off. ([#204](https://github.com/devantler-tech/agent-plugins/pull/204))

The desired-state schema requires the boolean `spec.roles["agentic-engineer"].spendStewardshipEnabled`.
The presence of a complete Spend contract does not opt a deployment in. Older documents fail
validation, and the engineer treats missing or malformed enablement as disabled while continuing
ordinary engineering. See
[ADR 0007](../../docs/adr/0007-explicit-spend-enablement.md).

### Upgrading to 5.0.0

1. Refresh the complete desired-state document from the reviewed plugin revision, including its
   entrypoint digest and scheduler pointers. Keep the shipped flag `false` unless the maintainer
   explicitly enables spend stewardship.
2. Declare the path to one full effective desired-state JSON document in the consumer's `AGENTS.md`
   **Spend contract**. That document supplies the flag for every lane. If the consumer keeps a
   byte-identical upstream mirror, retain it and declare a separate full effective document through
   its native configuration; do not edit the mirror or invent a partial-override merge.
3. Reconcile the native scheduler from the updated pointers and verify preflight reports the
   effective document, boolean value, and any unresolved Spend contract prerequisites. Keep a
   disabled deployment disabled during reconciliation.

Without a declared document, preflight uses the shipped `false` default. A declared document that
cannot be read or validated also disables spend and reports the gap. Resolve the document and flag
once per run; never search unrelated settings for an enabling value or switch sources mid-run.

Only the maintainer may set the flag to literal `true`. This permits spend analysis and decisions
only when the Spend contract also resolves; it does not bypass the private decision channel,
protected-outcomes floor, or authority boundaries. Setting it back to `false` disables the cost
dimension on the next preflight. There is no additional spend schedule.

## 4.4.29 — 2026-09-06

**Fixed** — report a three-valued disclosure hint matched anywhere in the body. ([#194](https://github.com/devantler-tech/agent-plugins/pull/194))

## 4.4.26 — 2026-09-06

**Fixed** — classify a flag-shaped word a value flag consumes. ([#198](https://github.com/devantler-tech/agent-plugins/pull/198))

## 4.4.25 — 2026-09-05

**Fixed** — forbid transferring a gh --json field name from a REST or GraphQL surface. ([#199](https://github.com/devantler-tech/agent-plugins/pull/199))

## 4.4.24 — 2026-09-05

**Fixed** — state the CI classifier's flag-form argument shape. ([#197](https://github.com/devantler-tech/agent-plugins/pull/197))

## 4.4.23 — 2026-09-05

**Fixed** — require selection evidence before survey completion. ([#193](https://github.com/devantler-tech/agent-plugins/pull/193))

## 4.4.22 — 2026-09-04

**Fixed** — read blockedBy connections. ([#188](https://github.com/devantler-tech/agent-plugins/pull/188))

## 4.4.21 — 2026-09-04

**Fixed** — admit bundled short flags whose every component is allowlisted. ([#187](https://github.com/devantler-tech/agent-plugins/pull/187))

## 4.4.20 — 2026-09-03

**Changed** — update agent skills. ([#185](https://github.com/devantler-tech/agent-plugins/pull/185))

## 4.4.19 — 2026-09-02

**Fixed** — bump version for synced skills. ([#183](https://github.com/devantler-tech/agent-plugins/pull/183))

## 4.4.18 — 2026-09-01

**Fixed** — teach the surveyor the guard's admitted call shape. ([#182](https://github.com/devantler-tech/agent-plugins/pull/182))

## 4.4.17 — 2026-09-01

**Fixed** — validate Surveyor JSON fields at source. ([#177](https://github.com/devantler-tech/agent-plugins/pull/177))

## 4.4.16 — 2026-08-28

**Fixed** — admit consumer-declared stdin-only classifiers. ([#173](https://github.com/devantler-tech/agent-plugins/pull/173))

## 4.4.15 — 2026-08-27

**Fixed** — admit stderr redirection that creates no file. ([#171](https://github.com/devantler-tech/agent-plugins/pull/171))

## 4.4.14 — 2026-08-27

**Fixed** — stop a credential entering the agent's own transcript. ([#170](https://github.com/devantler-tech/agent-plugins/pull/170))

## 4.4.13 — 2026-08-25

**Fixed** — align git status with the read-only guard. ([#160](https://github.com/devantler-tech/agent-plugins/pull/160))

## 4.4.12 — 2026-08-24

**Changed** — name the environment prerequisite the read-only guard enforces. ([#159](https://github.com/devantler-tech/agent-plugins/pull/159))

## 4.4.11 — 2026-08-24

**Security** — scope the surveyor forge guard by agent. ([#158](https://github.com/devantler-tech/agent-plugins/pull/158))

## 4.4.10 — 2026-08-24

**Changed** — update agent skills. ([#157](https://github.com/devantler-tech/agent-plugins/pull/157))

## 4.4.9 — 2026-08-23

**Fixed** — reject write flags placed before the gh subcommand. ([#156](https://github.com/devantler-tech/agent-plugins/pull/156))

## 4.4.8 — 2026-08-21

**Fixed** — withhold only the affected repository's residual on a cap. ([#154](https://github.com/devantler-tech/agent-plugins/pull/154))

## 4.4.7 — 2026-08-21

**Fixed** — require the untyped residual's two operands to cover one population. ([#153](https://github.com/devantler-tech/agent-plugins/pull/153))

## 4.4.4 — 2026-08-21

**Fixed** — require GH_TELEMETRY=0 before certified gh reads. ([#150](https://github.com/devantler-tech/agent-plugins/pull/150))

## 4.4.3 — 2026-08-21

**Fixed** — require the forge-readonly guard on the surveyor. ([#149](https://github.com/devantler-tech/agent-plugins/pull/149))

## 4.4.2 — 2026-08-20

**Fixed** — allow the two read-only search filters the surveyor uses. ([#148](https://github.com/devantler-tech/agent-plugins/pull/148))

## 4.4.1 — 2026-08-20

**Fixed** — allow gh api field arguments under an explicit GET. ([#145](https://github.com/devantler-tech/agent-plugins/pull/145))

## 4.4.0 — 2026-08-17

**Added** — make simplification a core principle in both roles. ([#143](https://github.com/devantler-tech/agent-plugins/pull/143))

## 4.3.7 — 2026-08-16

**Fixed** — declare runtime executability. ([#142](https://github.com/devantler-tech/agent-plugins/pull/142))

## 4.3.6 — 2026-08-16

**Fixed** — pin runtime asset bytes. ([#140](https://github.com/devantler-tech/agent-plugins/pull/140))

## 4.3.5 — 2026-08-16

**Fixed** — classify current-head CI safely. ([#138](https://github.com/devantler-tech/agent-plugins/pull/138))

## 4.3.4 — 2026-08-16

**Changed** — update agent skills. ([#136](https://github.com/devantler-tech/agent-plugins/pull/136))

## 4.3.3 — 2026-08-15

**Fixed** — pin procedure skill digest. ([#135](https://github.com/devantler-tech/agent-plugins/pull/135))

## 4.3.2 — 2026-08-15

**Changed** — update agent skills. ([#134](https://github.com/devantler-tech/agent-plugins/pull/134))

## 4.3.1 — 2026-08-14

**Fixed** — pin deployed definition digest. ([#133](https://github.com/devantler-tech/agent-plugins/pull/133))

## 4.3.0 — 2026-08-14

**Added** — research on evidence-clean runs. ([#132](https://github.com/devantler-tech/agent-plugins/pull/132))

## 4.2.1 — 2026-08-14

**Changed** — update agent skills.

## 4.2.0 — 2026-08-14

**Added** — measure Improver effectiveness.

## 4.1.7 — 2026-08-13

**Changed** — update agent skills. ([#127](https://github.com/devantler-tech/agent-plugins/pull/127))

## 4.1.6 — 2026-08-12

**Fixed** — retire human promotion gate. ([#87](https://github.com/devantler-tech/agent-plugins/pull/87))

## 4.1.5 — 2026-08-12

**Security** — make the surveyor's read-only boundary executable. ([#120](https://github.com/devantler-tech/agent-plugins/pull/120))

## 4.1.4 — 2026-08-08

**Fixed** — make surveys resumable. ([#114](https://github.com/devantler-tech/agent-plugins/pull/114))

## 4.1.3 — 2026-08-03

**Fixed** — forbid foreground remote polling. ([#112](https://github.com/devantler-tech/agent-plugins/pull/112))

## 4.1.2 — 2026-08-03

**Changed** — update agent skills. ([#110](https://github.com/devantler-tech/agent-plugins/pull/110))

## 4.1.1 — 2026-07-28

**Fixed** — publish connector review hardening. ([#104](https://github.com/devantler-tech/agent-plugins/pull/104))

## 4.1.0 — 2026-07-26

**Fixed** — make plugin content changes reach consumers. ([#100](https://github.com/devantler-tech/agent-plugins/pull/100))

## 4.0.0 — 2026-07-25

**Changed (breaking)** — the primary engineer's agent entrypoint is named `agentic-engineer` rather
than `automated-ai-engineer`, so the role's identifier matches the name it is called by. This is a
rename only: nothing about the role's behaviour, contract sections, or guardrails changes. See
[ADR 0006](../../docs/adr/0006-rename-agentic-engineer-entrypoint.md).
([#89](https://github.com/devantler-tech/agent-plugins/pull/89))

### Upgrading to 4.0.0

There is no marketplace-level migration for agent names the way there is for plugin names, so a
deployment that persists the old entrypoint keeps pointing at an agent that no longer resolves.
Update three places before the next scheduled run:

1. **Scheduler pointers** — every plugin-backed schedule that names
   `plugin:agentic-engineering/automated-ai-engineer` becomes
   `plugin:agentic-engineering/agentic-engineer`, and any bootstrap prompt that names the entrypoint
   in prose changes with it.
2. **Qualified agent references** — persisted selections such as
   `agentic-engineering:automated-ai-engineer` become `agentic-engineering:agentic-engineer`.
3. **The consumer's desired state** — `spec.source.entrypoint`, the `spec.roles` key, and the
   `spec.runtime.scheduler.schedules` key all move to `agentic-engineer`.

Sequence this **after** [*Upgrading to 3.0.0*](#upgrading-to-300): retiring the `finops-engineer`
schedule and renaming the engineer's entrypoint are independent changes, and doing them one at a time
keeps a failed reconcile attributable to one cause.

## 3.0.0 — 2026-07-25

**Changed (breaking)** — spend stewardship is a dimension of the primary engineer's own loop; the
separate FinOps role and its schedule are removed. The plugin name, entrypoint names, and agent set
are unchanged. See
[ADR 0005](../../docs/adr/0005-merge-spend-stewardship-into-the-engineer.md).
([#90](https://github.com/devantler-tech/agent-plugins/pull/90))

### Upgrading to 3.0.0

Two consumer-side changes are required before the next scheduled run:

1. **Retire the `finops-engineer` schedule FIRST — before installing or reconciling this version.**
   Its work now happens inside the engineer's loop, so a surviving schedule would run a role this
   plugin no longer defines. Quiesce or atomically replace it with the runtime's native scheduler
   control **ahead of** the new engineer schedule: installing first opens exactly the
   concurrent-stewardship window this upgrade exists to close, and **a briefly missed cost pass is
   much cheaper than two writers proposing against the same spend.** The cost pass is cadence-gated,
   not continuous, so the gap costs at most one pass.
2. **Rename the consumer contract section to `Spend contract`** and the desired-state key
   `spec.consumer.requiredWhenFinOpsEnabled` to `spec.consumer.requiredWhenSpendStewardshipEnabled`
   (value `["Spend contract"]`). Also delete `spec.roles["finops-engineer"]` and
   `spec.runtime.scheduler.schedules["finops-engineer"]`, and add the never-move-money guardrail. The
   validator rejects the old shape, so a stale copy fails closed rather than silently deploying two
   writers over one concern.

A consumer that keeps its FinOps definition as a separate agent is not broken by this release — but
it is no longer the shape this plugin describes. Spend enablement follows the explicit flag and
resolving `Spend contract` introduced in [*Upgrading to 5.0.0*](#upgrading-to-500).

## 2.0.0 — 2026-07-22

**Changed (breaking)** — the autonomous engineering system moves into this plugin and becomes its
centre; the former `automated-ai-engineer` plugin is consolidated here. From the earlier
`agentic-engineering` bundle only the tool-neutral `agent-instructions` and `find-skills` skills
remain; the provider-specific SDK and instruction-blueprint skills are removed. See
[ADR 0004](../../docs/adr/0004-consolidate-agentic-engineering.md).

### Upgrading to 2.0.0

This version deliberately replaces the old marketplace identity instead of keeping a second alias
bundle. The marketplace's append-only rename history maps `automated-ai-engineer` to
`agentic-engineering`. Claude Code 2.1.193 and later automatically migrates the persisted
installed-plugin key when the marketplace refreshes; restart Claude Code or run `/reload-plugins`,
then continue with step 2.

For older Claude Code versions and runtimes that do not implement marketplace rename migration,
complete the plugin-name change manually before the next scheduled run:

1. Remove the installed `automated-ai-engineer` plugin with the runtime's native plugin control, then
   install `agentic-engineering@devantler-plugins` from `devantler-tech/agent-plugins`.
2. Change persisted qualified agent references from the `automated-ai-engineer` plugin namespace to
   `agentic-engineering`. The entrypoint itself is renamed separately in
   [*Upgrading to 4.0.0*](#upgrading-to-400).
3. Copy the [provider-neutral desired state](resources/provider-neutral.desired-state.json) into the
   consumer workspace and reconcile its native agents and schedules. Preserve the consumer's
   canonical `AGENTS.md`; do not copy its organization-specific facts into this plugin.
4. Before re-enabling unattended writes, verify that the installed plugin reports version `5.0.0` or
   later — so [*Upgrading to 3.0.0*](#upgrading-to-300), [*Upgrading to 4.0.0*](#upgrading-to-400),
   and [*Upgrading to 5.0.0*](#upgrading-to-500) must all be complete too. A stop at `2.0.0` would
   resume writes with the retired FinOps schedule still armed, and a stop at `3.0.0` with a schedule
   pointing at an entrypoint that no longer resolves. Verify also that the plugin exposes
   `agentic-engineer`, `portfolio-surveyor`, and `agent-improver`, and that every plugin-backed
   schedule points to `plugin:agentic-engineering/<entrypoint>`. Run the required read-only preflight
   and record the installed source revision and any unsupported capability.

The upgrade is complete only after the old plugin identity no longer resolves in the runtime and the
read-only preflight loads the new namespace successfully.

## 1.0.0 — 2026-06-28

**Changed** — rename the copilot plugin to agentic-engineering. ([#35](https://github.com/devantler-tech/agent-plugins/pull/35))
