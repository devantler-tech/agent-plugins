# Marketplace tool ownership and callers

This assessment freezes the marketplace at
[`00519de5b7836402c087e99c3e498e8e3ab97ed2`](https://github.com/devantler-tech/agent-plugins/tree/00519de5b7836402c087e99c3e498e8e3ab97ed2)
and the former standalone skill-source revision
`5d61a1157328fd1f84218d2509b085cff64ecd52`.
It records the 2026-10-02 decisions for
[tool maturation](https://github.com/devantler-tech/agent-plugins/issues/102) and the bounded
[shared-code assessment](https://github.com/devantler-tech/agent-plugins/issues/103).
These are the observed repository contracts, not a claim of complete portfolio usage or adoption.
Current maintained-source ownership is recorded in [ADR 0006](adr/0006-maintained-skill-ownership.md);
the standalone source and its links have been retired.

## Coverage and method

The installed census selected every tracked regular non-test `*.sh` file at the frozen revisions:
24 marketplace paths and six source paths. Its complete Git leaf listing agreed with an independent
raw diff. Complete tree listings separately identified three non-test Go entrypoint files across
the two repositories: the source entrypoint classifier, its bundled copy and the marketplace's
guidance decoder. All three were read as source. No surveyed Go program ran during the assessment.
Tests, build tasks, workflows, documentation and direct script calls were traced separately.

The 30 shell paths plus three Go files are file candidates, not 33 independent commands. The bundled
inventory wrapper and parser belong to their skill source. Tests are validation callers, not a second
product. Non-shell companion programs are included below so the extension-based census does not
hide their ownership. Inline workflow commands, test programs and JSON fixtures are calling or
validation surfaces, not separately promoted products.

Only these two repositories were examined. Undeclared dynamic callers, runtime registration and
external operational usage remain UNKNOWN. In particular, a shipped agent instruction or desired-state
registration requirement does not prove that a consumer has installed or exercised it. The
portfolio-wide inventory and real migration requirements on the umbrella issues remain open.

## Repository policy tools

Every path in this table is relative to `scripts/`. The destination is **stay repository-local**.
They compose existing Git, GitHub CLI, jq or a supported parser with marketplace-specific policy.
Their documented interfaces are supported here; none establishes an independent CLI product lifetime.

| Candidate                                                                         | Observed caller and task                                                                               | Ownership rationale                                                                                                                                                                                |
|-----------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [`validate-manifests.sh`](../scripts/validate-manifests.sh)                       | CI and maintainer instructions validate manifests, provenance and resource parity                      | Marketplace schema and consumer promises belong here. A generic schema checker does not replace the parity and provenance policy.                                                                  |
| [`bump-plugin-version.sh`](../scripts/bump-plugin-version.sh)                     | Skill-update workflow and maintainer invocation move the plugin and marketplace manifests together     | Keep version selection with those manifests. The assessment found failed Git observations could be accepted; [#319](https://github.com/devantler-tech/agent-plugins/issues/319) tracks the repair. |
| [`check-plugin-version-bump.sh`](../scripts/check-plugin-version-bump.sh)         | CI compares a change with its merge base and requires changed plugin content to move version           | The cache/version promise is marketplace policy. The same discovery failure is covered by #319; a language migration would not itself correct it.                                                  |
| [`guard-bundled-skill-edits.sh`](../scripts/guard-bundled-skill-edits.sh)         | PR CI checks changed paths against base provenance and the authorized sync writer                      | Retain the source-ownership and writer rules here. Skill installation transport cannot decide this repository's editing exemption.                                                                 |
| [`guard-gh-json-fields.sh`](../scripts/guard-gh-json-fields.sh)                   | CI checks agent-readable guidance for unsupported GitHub CLI fields                                    | Keep the guidance policy and content-bound exemptions here; delegate Go syntax decoding to the adjacent parser.                                                                                    |
| [`gh-json-go/main.go`](../scripts/gh-json-go/main.go)                             | The guidance guard builds this installed decoder and passes retained Go source; CI also runs its tests | Retain Go for syntax/literal interpretation, using the standard library. It decodes source as data; it never builds the inspected package.                                                         |
| [`plugin-changelog.sh`](../scripts/plugin-changelog.sh)                           | Skill update writes notes; CI checks notes for changed plugin versions                                 | Keep version/changelog policy here, reuse the locked CommonMark decoder for heading syntax rather than duplicating that grammar.                                                                   |
| [`refresh-desired-state-digests.sh`](../scripts/refresh-desired-state-digests.sh) | Skill update recomputes declared resource digests; maintainers can check without writing               | The writer must share hashing rules with the manifest validator; keep both under one repository owner.                                                                                             |
| [`sha256.shlib`](../scripts/sha256.shlib)                                         | The validator and digest writer source the same hashing functions                                      | Keep local sharing. Two callers within the marketplace are one product need, not evidence for a separate hashing library.                                                                          |
| [`install-skills-ref.sh`](../scripts/install-skills-ref.sh)                       | Each spec-validation job installs the pinned skill validator with bounded recovery                     | Keep the CI dependency wrapper and its existing installer. Installing a validator is not independent product demand.                                                                               |

## Marketplace release tools

The eight release entrypoints this assessment recorded here (preparation, verification, historical
inspection, version-proposal checking, remote assessment, merged-release preparation, proposal and
publication) and their jq modules were retired in
[#705](https://github.com/devantler-tech/agent-plugins/issues/705). Marketplace releases are now cut
by release-please, as the [release guide](marketplace-releases.md) describes. ADRs 0008 to 0015 keep
the history of that toolchain.

## Installed agent and skill helpers

These paths are relative to `plugins/agentic-engineering/`. Their destination is **stay with the
owning plugin or upstream skill**, released and installed as that resource rather than as a new CLI.

| Candidate                                                                                                                                                   | Declared caller and contract                                                                                                            | Rationale                                                                                                                                                        |
|-------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [`scripts/classify-default-branch-ci-runs.sh`](../plugins/agentic-engineering/scripts/classify-default-branch-ci-runs.sh)                                   | Portfolio-surveyor asks for repository/default-branch/exact-head CI classification through the read-only guard                          | Keep portable classification with the agent contract; GitHub CLI supplies data, not the agent's verdict. Actual runtime wiring is a consumer responsibility.     |
| [`scripts/count-unresolved-review-threads.sh`](../plugins/agentic-engineering/scripts/count-unresolved-review-threads.sh)                                   | Portfolio-surveyor obtains a complete unresolved-thread count through the same guard                                                    | Keep pagination and unknown-evidence behavior with the survey contract. A zero from incomplete data cannot satisfy readiness.                                    |
| [`scripts/pr-status.sh`](../plugins/agentic-engineering/scripts/pr-status.sh)                                                                               | An agent that drives pull requests asks what each one still needs                                                                       | Keep the reading of checks, threads and the merge queue in one tested place. It never judges a review; that stays with the consumer.                             |
| [`scripts/forge-readonly-guard.sh`](../plugins/agentic-engineering/scripts/forge-readonly-guard.sh)                                                         | Agent instructions require a consumer-side pre-execution guard; the portable argument interface evaluates a candidate command           | Keep the execution boundary with the installed agent assets. Moving it to another product would require proving registration and compatibility in each consumer. |
| [`scripts/surveyor-forge-readonly.sh`](../plugins/agentic-engineering/scripts/surveyor-forge-readonly.sh)                                                   | Desired state and the surveyor describe an optional structured-input adapter to the portable guard                                      | Keep the adapter; it translates runtime input and delegates policy. It does not establish another guard implementation or authorize dispatching a surveyor.      |
| [`scripts/evaluate-inference-routing.sh`](../plugins/agentic-engineering/scripts/evaluate-inference-routing.sh)                                             | [Routing reference](../plugins/agentic-engineering/resources/inference-routing.md) evaluates reported policy/task/snapshot JSON offline | Keep the evaluator with the routing contract. A recommendation is not authenticated billing evidence and authorizes no inference launch.                         |
| [`skills/product-engineering/scripts/inspect-shell-helpers.sh`](../plugins/agentic-engineering/skills/product-engineering/scripts/inspect-shell-helpers.sh) | Installed tool-maturation procedure explicitly requests a revision-bound read-only census                                               | Keep source ownership in Agent Skills; use normal sync for distribution. This copied wrapper is not an independent second consumer.                              |
| [`skills/product-engineering/scripts/go-entrypoint.go`](../plugins/agentic-engineering/skills/product-engineering/scripts/go-entrypoint.go)                 | The copied inventory wrapper's explicit Go mode builds only this installed parser                                                       | Keep with the same upstream skill. One source parser copied into a bundle is one policy owner.                                                                   |

## Companion mechanisms and alternatives

The local jq module `marketplace-release` now holds only the canonical stable-version predicates that
the manifest validator and the cache-version tools share; keep it local. The CommonMark companion
[`changelog-headings.cjs`](../scripts/changelog-headings.cjs) is invoked by the changelog wrapper and
uses the locked existing parser; rewriting its grammar merely to change language is not a demonstrated
benefit. This assessment grants no new embedded-language exception.

The `measure-flow.jq`, `check-evidence.jq` and `accountability-brief.jq` resources retain their skill
boundaries and documented installed interfaces; their maintained sources now live in the owning
plugins. Distribution copies do not count as additional independent product needs. The original
source assessment at revision `100ef49575abe177e6275da31331033535714d1f` recorded the contracts and
helper decisions at the time of this frozen assessment.

The two authored Go tools already share the standard library's `go/parser`, `go/ast` and `go/token`.
Keep the different entrypoint-classification and guidance-decoding policies local. No incompatible
common syntax need, module coupling or independent maintenance lifecycle was observed that requires
a new shared module. No shared authoritative state or hosted failure contract justifies a service.

GitHub CLI and Git already fit the observed transport and object-read tasks. KSail's cluster-management
purpose does not fit marketplace release, PR rewriting or agent execution-boundary policy. A new CLI
would require independent users, interface/support needs and distribution evidence not established
here. Existing-library reuse and local policy ownership are the chosen destinations; reconsider
only on a concrete new caller contract or measured coupling, rather than hypothetical demand.

## Delivery and remaining evidence

The version-tool failure was repaired in [#320](https://github.com/devantler-tech/agent-plugins/pull/320),
with before/after regressions and normal workflow callers. Release preparation's separate output
boundary finding was repaired in #323 with real linked-checkout and newline-path fixtures.
The syntax decoder is already adopted by the marketplace's actual guidance gate;
that is repository-local Go adoption, not publication of a standalone command. Retain the existing
wrappers and version pins as recovery paths when proposing any further migration.

The census invocation was exercised from the installed skill against both frozen repositories.
Optional Go execution was not repeated under the host's low-disk rule. Native CI validates syntax
decoders separately; neither it nor this assessment establishes consumer runtime registration,
the deferred comprehension pilot, a full portfolio survey or an independently installed new CLI.
The umbrella issues stay open for those named requirements. No repository, permission, runtime
registration, release-automation flag or service is created by this assessment.
