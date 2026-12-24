# LFO 9.7.3 — what changed since 9.7.2

**Release retrospective · 16 December 2026**

[Historical maintenance release v9.7.3.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.3.1) · [Pinned installation](RELEASE-v9.7.3.1.md) · [Original v9.7.3 release notes](RELEASE-v9.7.3.md) · [G12 research synthesis](research/LFO_9.7.3_G12_RESEARCH_SYNTHESIS.md)

LFO 9.7.2 introduced the typed knowledge-provider, evidence and adaptive-retrieval architecture on which later work could build. Version 9.7.3 extends the operational system with provider choice, explicit inference budgets and a safer upgrade path. In parallel, G12 investigates when a mediator has sufficient grounds to change an answer and how selective historical evidence can support a local model. Technical implementation, experimental availability and demonstrated epistemic efficacy remain separate claims.

## At a glance

| Area | v9.7.2 / v9.7.2.1 baseline | v9.7.3 / v9.7.3.1 |
|---|---|---|
| Frontier escalation | Codex | Codex (default) or optional direct DeepSeek API |
| Provider web | Existing Codex integration | Additional native web capability for DeepSeek Flash; no admitted Pro web capability |
| Inference budgets | Existing profile and context-admission policy | Explicit user-configurable context and generation limits, subject to runtime admission |
| Credential handling | Existing Codex authentication | Additional account-bound encrypted DeepSeek credential; local readiness status |
| Interactive operation | Model-neutral console and restart from 9.7.2.1 | Active local model identity, clearer credential handling and download progress |
| Epistemic research | Experimental reviewer/detector profiles, typed evidence | Experimental warrant-gated arbitration, H0-DIRECT and source-aware scoped consolidation |
| Longitudinal evidence | Explicit project L4 observations | Research comparison of raw access, source-aware consolidation, SQLite and L4 |
| Distribution | Versioned bootstrap and rollback | Improved bootstrap usability, multi-account SurrealDB discovery fix, production memory readback |

## 1. Operational autonomy: a second frontier provider

The direct DeepSeek adapter makes frontier escalation independent of Codex client availability and usage limits, subject to separate DeepSeek credentials, service availability, cost and authorization. The local orchestrator retains routing, disclosure boundaries, its memory, evidence handling and final local synthesis. An explicitly selected provider owns the external inference; there is no automatic failover.

- `Frontier.Provider`: `CODEX` (default) or `DEEPSEEK`.
- Direct Flash/Pro profiles support explicit reasoning and output-budget settings. Flash native server web tools are admitted; Pro remains no-web in this release.
- Store the API key through `/config` (F6, or `k` in text mode). Windows DPAPI CurrentUser binds it to the account and machine. A readable key need not be re-entered. F9 checks local readiness without issuing a paid request. The direct adapter does not inject the key into a subprocess environment.
- Provider-returned raw answer, tool status, source annotations and usage metadata feed the existing provenance and synthesis path; reasoning-token accounting is distinct from answer content. Hidden reasoning text and secrets are not research artifacts.

The isolated integrated no-web and native-web smokes passed (9/9 and 10/10 checks respectively), and a subsequent ordinary production turn exercised the native-web-to-local-synthesis chain. This is technical integration evidence, not independent verification of a provider's factual claims. The existing final turn-level no-lookup annotation can conflict with provider-reported `OBSERVED` status; a phase-aware status contract is deferred to v9.7.4. No automatic provider fallback is introduced.

## 2. Inference control and user experience

| Setting | Accepted input | Interpretation |
|---|---|---|
| `Context.Length` | `AUTO` or integer 256–131072 | Requested context length; backend, model and prompt admission still govern feasibility |
| `Generation.MaxTokens` | `AUTO` or integer 16–32768 | Requested generation cap; not a guarantee of generated length or model capacity |

AUTO retains existing profile behavior. The console identifies the actually active local model; a pending restart-class model change does not pretend to have taken effect. The installer exposes durable download progress and prioritizes Windows PowerShell 5.1 system modules over inherited incompatible module paths. These are engineering changes, not claims of universally improved speed or accuracy.

## 3. Epistemic research: from detection to justified action

G11 asked whether a reviewer could detect defective content and ground its assessment. G12 separates detection from the authority to change a generated answer. It compares a directional reviewer, evidence-gated variants, bounded deterministic and neural arbitration, and a hybrid. It also examines whether scoped cumulative observations add value beyond ordinary historical evidence access.

Highlights from the development studies:

| Development study | Observation | Boundary |
|---|---|---|
| G12.2, synthetic replay | Unauthorized acceptances 8/16 to 0/16; changes to adequate originals 10/12 to 0/12 | Recall on admissible corrections also fell from 5/8 to 1/8; no live efficacy estimate from synthetic votes |
| G12.3, source identity | 30/54 to 51/54 correct states with explicit source/scope rules | SQLite with the same rules also reached 51/54; no established L4-specific advantage |
| G12.4, context loss | Paired score gain +0.714 when authorized historical evidence was restored in a short context | Identical score gain for the comparable SQLite/L0 arm; no demonstrated equivalence to long context |
| G12.5, offline H0-DIRECT | 558 to 150 physical replay operations with identical final texts in the fixture | Not a measured 73.1% production inference or latency improvement |
| G12.5-C/E, live development | Integrated pilot: 0 replacements in 192 active cells; separate narrow component panel: two spontaneous 4B arithmetic errors repaired | No independent holdout; no generalized correction or harm-rate claim |

**Production remains LEGACY by default.** H0/H0-DIRECT, experimental reviewer profiles and candidate scoped consolidation remain restricted to explicit development/research use. L4 remains an explicit project archive/observatory; there is no new automatic daily L4 read/write policy or authority to promote L4 observations into L2 facts. Negative and inconclusive variants are retained as reproducible research configurations rather than silently promoted or discarded. The detailed [research synthesis](research/LFO_9.7.3_G12_RESEARCH_SYNTHESIS.md) explains the experimental units, endpoints and limitations.

## 4. Distribution and production continuity

The original v9.7.3 tag and the subsequent installer-only v9.7.3.1 tag are immutable. The maintenance fix prefers the persisted SurrealDB executable, then explicit and managed candidates and ordinary command discovery; it no longer adopts a binary merely because a different Windows account has a running process. Inaccessible, incompatible and failed version probes are rejected as candidates. No ACL weakening or elevation is required.

The equivalent repair was used for the existing GPU and UMA production upgrades. The maintenance wrapper separately passed targeted Windows PowerShell 5.1 regression, CPU/GPU preflight and synthetic migration and byte-identical rollback tests. This is not a new live installation of the final maintenance wrapper or a full fresh-host matrix.

The post-upgrade audit compared historical data with pre-upgrade snapshots and exercised the installed L2 retrieval function. The L4 audit used authenticated SELECT queries, reading the pre-upgrade RocksDB from an isolated copy and the current datastore from its verified loopback listener. No model calls were required for those database checks.

| Acceptance property | GPU installation | UMA installation |
|---|---:|---:|
| Data bindings | Match | Match |
| Historical L0 bytes preserved | 51,819 | 7,204,899 |
| L1 pending notes / working memory | Identical | Identical |
| L1 runtime state | Identical | Changed |
| Historical L2 fact rows | 6/6 | 28/28 |
| Historical L2 entity rows | 2/2 | 12/12 |
| Historical L2 entity-name rows | 2/2 | 12/12 |
| L2 retrieval aliases with identical results | 2/2 | 10/10 |
| L3 historical index | Not verified | Not verified |
| L4 authenticated read | PASS | PASS |
| L4 historical observations | Empty baseline, 0 to 0 | 1/1 complete row preserved |

In total, all 62 inspected historical SQLite rows and 12 tested retrieval aliases were preserved. No historical data loss was identified in the tested scope. Empty L4 history is not evidence of nonempty-history preservation, and database retrieval success is not a separate user-facing generation-quality experiment. The L3 and fresh-host limitations are retained explicitly.

## 5. Release identity and next scope

| Artifact | Immutable reference |
|---|---|
| Original v9.7.3 distribution | `d02a88136be5c6f5e374ab76fbd7acb42eacf173` |
| Original runtime | `5318886949fdf2bdcc75ae8ba907a51aa8cb4fce` |
| v9.7.3.1 distribution | `e8aa39ef9bfd96ab1bb958d05c01f051a54ba419` |
| Maintenance installer source | `6a3f4f941bbff285bacc503718119a452f45937c` |
| Maintenance installer Git blob | `3be94c01c1da22c055b180ce9f71804fc60bacdd` |

The maintenance runtime contract remains v9.7.3. Use the [version-pinned bootstrap](RELEASE-v9.7.3.3.md), rather than moving-main installer code, for new upgrades. An existing functioning v9.7.3 installation upgraded with the local discovery repair does not require another installation solely for that fix.

G12 is technically closed; confirmatory empirical acceptance remains HOLD. G23 reserves the next functional version, v9.7.4 (offline Kiwix knowledge infrastructure and evidence-aware status). General retrieval/generation validation and broader evidence-operation routing remain separate later research goals. This retrospective is documentation on main, not a change to an immutable release, an authorization to run further experiments, or a claim that those future capabilities are already implemented.
