# Roadmap

## v9.7.3 and v9.7.3.1 released — 2026-12-16

[Immutable v9.7.3](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.3) and [maintenance v9.7.3.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.3.1) are published. Maintenance distribution commit `e8aa39ef9bfd96ab1bb958d05c01f051a54ba419`; installer source `6a3f4f941bbff285bacc503718119a452f45937c`; chat runtime contract v9.7.3. G12 technical integration and distribution acceptance passed; confirmatory epistemic efficacy remains on hold. Existing GPU and UMA installations were upgraded with the local installer repair. Historical L0/L2 and L2 retrieval were preserved on both hosts; the available L4 observation was preserved, and an empty baseline authenticated successfully. L3 was not verified. The final maintenance wrapper passed synthetic migration/rollback, not a new live installation. Next functional scope: v9.7.4 offline Kiwix and evidence-aware turn/phase status; v9.7.5 retrieval validation and v9.7.6 ERO remain separate.

## v9.7.2 released — 2026-12-13

M07 technical integration passed; calibration closed negative, confirmatory freeze HOLD, V4/V5 not executed. M08 technical release acceptance passed and [v9.7.2](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2) was published as an immutable release. Subsequent in-place deployment and maintenance-candidate startup succeeded on GPU and UMA hosts, as reported by the operator. Live `/restart` was operator-confirmed and [v9.7.2.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2.1) was published as a separate immutable maintenance release on 13 December 2026. Historical-memory readback and the complete final-wrapper migration matrix are not separately established. See [release and maintenance status](RELEASE-v9.7.2.md). Functional successor scopes remain v9.7.3 arbitration, v9.7.4 offline Kiwix, v9.7.5 systematic retrieval/generation validation and v9.7.6 ERO.

## v9.7.0 G2 — 2026-11-29

P132C DEV technical acceptance passed 13/13 gates and 25 live turns. P133 reference installed smoke, reversible production promotion and production OBSERVE confirmation passed (`P133_PRODUCTION_PASS`, operator console); receipt JSON not independently inspected. See [release notes](RELEASE_V9.7.0.md), [bootstraps](BOOTSTRAP_V9.7.0.md) and [G2 report](../research/g2/G2_IMPLEMENTATION_REPORT.md). G4/v10 remains separate.

### Historical v9.7.1 and v9.7.2 research scope; planned v9.7.3

- v9.7.1: released; deterministic G2 without NPU, explicit detector-free CPU/GPU profiles, metacognitive routing and memory authority options. See [release notes](RELEASE-v9.7.1.md).
- v9.7.2: evaluate single-model and serial small/main-model G2 configurations without NPU, with separate calibration and acceptance. Include one bounded **research evaluation contract hardening** milestone covering phenomenon/correctness/utility separation, a study-detector adapter, trial-local A2-compatible research harness, design-leakage audit and plateau/operating-region reporting. See [G11 research evaluation contract milestone](G11_RESEARCH_EVALUATION_CONTRACT.md).
- v9.7.3: epistemic arbitration and longitudinal epistemic mediation based on cumulative L4 observations (P2 successor). Evaluate each against the accepted G2 baseline and isolate the two effects before integration. Implement both if individually accepted; otherwise definitively reject the P2 successor if it fails to demonstrate warranted incremental benefit. Preserve abstention, evidence provenance, non-personalizing mediation and existing authority boundaries. The [historical L4-P2 experiment](L4_P2_FROZEN_BASELINE.md) remains closed and frozen; this is a new scope, not reactivation of the old adapter.

## Current programme — L2 CLOSED → L3 CLOSED → L4 operational recording / frozen research milestones

**2026-10-12 decision:** L2 is frozen at `v9.4-l2-frozen` and L3 is closed for
the accepted scope at `v9.5-l3-frozen`. Do not reopen either layer by default.
See [L2 frozen baseline](L2_FROZEN_BASELINE.md) and
[L3 frozen baseline](L3_FROZEN_BASELINE.md) for the exact contracts, evidence,
limitations and reopen criteria.

### v9.6.3 operational controlled-runtime release

**v9.6.3 was the operational Windows release and is frozen at immutable annotated tag `v9.6.3` as of 2026-10-20.** It preserves the accepted L0-L4 behavior and v9.6.2 bootstrap/model-store baseline while promoting the controlled `LFO.ps1` runtime and unattended experiment runner.

The promotion adds Auto/CPU/GPU device selection, isolated declarative experiments, checkpoint/resume, process-tree/placement verification, compact dotted waiting output, and **High Windows process priority as the default inference policy**. The priority choice is backed by the bounded counterbalanced CPU-only host experiment documented in [RUNTIME_PRIORITY_EXPERIMENT_V963.md](RUNTIME_PRIORITY_EXPERIMENT_V963.md): High improved mean prefill throughput by 17.7% and won all 18 matched prefill pairs; decode improved by 7.6% on average but remained materially noisier. SurrealDB/L4 stays at Normal priority and Realtime is not a production default.

The experiment is a host-runtime validation result, not a universal cross-hardware benchmark or a claim that the Raspberry Pi memory-wall mechanism was reproduced.

**Runtime-priority publication — 2026-10-24:** [*Windows Process Priority and Local LLM Inference: A Counterbalanced Host-Runtime Study*](https://zenodo.org/records/23610929) is published on Zenodo, DOI [10.5281/zenodo.23610929](https://doi.org/10.5281/zenodo.23610929). It consolidates the v9.6.3 counterbalanced priority experiment, figures, machine-readable data and frozen statistical/reproducibility materials. The paper frames the contribution as quantification of the practical LLM-throughput effect of the standard Windows priority mechanism on the validated CPU host; it does not reinterpret the immutable release as a general Windows or cross-hardware benchmark.

**Immutable publication — 2026-10-20:** annotated tag `v9.6.3` (tag object `bfd0e6b482a1c4819fca39c68f3a32bf62921709`) resolves to release-closure commit `4f89badcd1a3f91ecdf32666566e9d81efff0cda`. This tag is frozen; later `main` commits do not modify the v9.6.3 release.

**Release closure — 2026-10-20: PASS.** Installed source `e625e2f44187c23f9379fd9ef3e3c8cb74109972` completed the final Windows CPU smoke after the headless-service lifecycle and PowerShell 5.1 interactive-exit fixes. The bootstrap reused live Ollama 0.34.4 / SurrealDB 3.3.0 and the persisted shared model store; the installed `LFO.ps1 -Device CPU` verified Ollama at High priority, reported L4 `CONFIGURED`, started interactive QwenChat, and `/exit` returned cleanly to PowerShell. The final closure run skipped model pull and the deterministic L4 suite because those unchanged gates had already passed earlier in the same validation cycle.

### v9.6.2 previous operational packaging/runtime release

**v9.6.2 is the accepted operational packaging/runtime release.** It preserves the v9.6.1 conservative post-L0 T1 recording and explicit bounded `/analyze` A1/A2 reads, while promoting the accepted Windows bootstrap, shared Ollama model-store lifecycle, CPU/GPU launch profiles and live closure smokes into one immutable release boundary. D1 remains offline and P1/P2 response intervention remains OFF.

The Windows bootstrap promoted into v9.6.2 passed clean installed-tree acceptance on 2026-10-14 and is integrated into `main`. It reuses/provisions Ollama and SurrealDB, generates isolated L4 configuration/credentials, creates CPU/GPU launch profiles, and runs the deterministic 33-check recording suite. Packaging acceptance does not reopen frozen L0-L3 or frozen L4 research milestones.

**2026-10-14 release-closure checks are complete.** Against installed source commit `dbd14629d2318bc5f340271b225518c39d217f16`:

- FRONTIER/Codex installed-tree smoke: **PASS** — hard web/freshness gate → one authenticated `ask_codex` call → returned frontier result → Qwen post-FRONTIER synthesis → final `route=FRONTIER`.
- CPU execution-profile acceptance: **PASS** — `lfo-qwen3.5-4b-cpu5k:latest`, `num_gpu=0`, 5120-token context, successful LOCAL inference with `route=LOCAL`.
- shared Ollama model-store lifecycle: **PASS** after repair — CPU/GPU aliases resolve from one persisted store across restart and post-FRONTIER synthesis can reload the selected alias.

The CPU check validates the CPU profile on the accepted Windows installation; a separate physical host remains additional compatibility coverage rather than a release blocker. With these closure items complete, the release-candidate source is being promoted as immutable **v9.6.2**. The functional acceptance evidence remains the tested `dbd14629d2318bc5f340271b225518c39d217f16` installed tree plus documentation-only closure commit `795761c4821e5435b38736718c6eaff48fbc4770`; the version-promotion commit changes version labels/metadata rather than orchestration semantics.

**Publication closure:** the immutable GitHub `v9.6.2` release was archived by Zenodo on 2026-10-14 as software, DOI `10.5281/zenodo.23373391`. The DOI was added to moving `main` after archival; the already-published tag remains unchanged.

**Post-release cross-host validation — 2026-10-15:** the maintainer reported a successful live end-to-end L4 operational-path test on a separate Lenovo Windows notebook. A conservative T1 bias-triggering interaction produced a `CREATED` L4 observation, confirming the user-turn → local Qwen → post-L0 T1 detection → R1 observation-write path on a second physical host. This is additional cross-host evidence for the operational L4 recording path; it does **not** claim full Lenovo bootstrap/FRONTIER/CPU-GPU matrix validation, D1 promotion, P1/P2 intervention, detector accuracy, or debiasing efficacy.

### L3 closure

Accepted L3 properties:

- reconstructible schema-v4 faceted SQLite index over L0/L2 references;
- deterministic bounded topic/entity/kind/predicate classification;
- selective current-L2 retrieval with historical exclusion;
- exact baseline fallback for unclassified/no-match reads;
- verified L0 byte locator with authoritative JSONL scan fallback;
- no mandatory extra model call;
- default-OFF deployment switches;
- final 8/8 offline suite PASS and broader LIVE2 correctness PASS.

Final closure progress: **100/100**.

### L4-R1 closure — Epistemic Observation Store

**L4-R1 is CLOSED/FROZEN for its actual store/API scope.** The accepted public
runtime is `d2e0c005b9f4907a4f3d9c47ae4610ca39386446`; the immutable closure tag is
`v9.6-l4-r1-frozen`. See
[L4_R1_FROZEN_BASELINE.md](L4_R1_FROZEN_BASELINE.md) and
[L4_R1_FROZEN_MANIFEST.json](L4_R1_FROZEN_MANIFEST.json).

R1 provides the isolated SurrealDB `lfo / epistemic / observations` store,
explicit create/read APIs, verified L0 provenance binding, append-only schema
guards, bounded analytic reads and Windows/Linux acceptance. It does not add an
automatic detector, turn hook, response intervention, persistent user profile,
continuous prompt injection, graph/vector machinery or mandatory model call.
LFO continues to operate without L4.

### L4-R2 closure — Explicit Annotation Pilot

**L4-R2 is CLOSED/FROZEN for its explicit human/offline annotation-pilot
scope.** See [L4_R2_FROZEN_BASELINE.md](L4_R2_FROZEN_BASELINE.md) and
[L4_R2_FROZEN_MANIFEST.json](L4_R2_FROZEN_MANIFEST.json).

R2 adds a strict annotation-plan workflow over frozen R1, a reproducible
synthetic 17-observation linked corpus with 17/17 L0 provenance resolution,
and bounded deterministic pilot analytics. It adds no automatic detector,
ordinary prompt injection, response intervention or mandatory model call.

### L4-A1 closure — Observatory analytics

**L4-A1 is CLOSED/FROZEN for the explicit read-only Observatory scope.** See
[L4_A1_FROZEN_BASELINE.md](L4_A1_FROZEN_BASELINE.md).

A1 formalizes and implements five bounded questions: source-turn window
summary, semantic antecedent→response transitions, recurrence across distinct
turns, descriptive comparison of ordered non-overlapping windows, and bounded
provenance drill-back. Deterministic A1-A/A1-B gates pass; a separate private
curated exact-excerpt corpus of real development interactions also demonstrated
the practical usefulness of all five query surfaces. Private source text is not
published.

### L4-D1 closure — bounded detector experiment

**L4-D1 is CLOSED/FROZEN as an offline detector experiment.** The deterministic
baseline and Core LOCAL model were evaluated against the same held-out labels,
with two complete public runs and a private real-conversation sanity check.
Transport/schema failures are hard failures and are never scored as abstentions.

Decision: **DOES_NOT_YET_BEAT_RELIABLE_BASELINE**.

### L4-A2 closure — recurrence/interaction analytics

**L4-A2 is CLOSED/FROZEN for the bounded recurrence/interaction analytics
scope.** See [L4_A2_FROZEN_BASELINE.md](L4_A2_FROZEN_BASELINE.md).

A2 adds recurrence-density normalization, explicit two-edge chain motifs,
linked-response balance, adjacent-window signature presence, and provenance
support. The deterministic synthetic gate covers repeated motifs and
cross-window boundaries; a separate private read-only curated real-development
store confirms recurrence/response/presence behavior without publishing source
text. No model call, detector promotion, R1 write, prompt injection or response
intervention is introduced.

### L4-P1 closure - rare-trigger Policy Capsule

**L4-P1 is CLOSED/FROZEN for the bounded default-OFF policy-capsule scope.**
See [L4_P1_FROZEN_BASELINE.md](L4_P1_FROZEN_BASELINE.md). The earlier implementation note is retained in [archive/L4_P1_POLICY_CAPSULE.md](archive/L4_P1_POLICY_CAPSULE.md).

P1 adds a deterministic, hash-locked policy layer over bounded explicit A2
summaries. It emits only `NO_ACTION` or a review recommendation, performs no
model call, R1 write, prompt injection or answer rewrite, and creates no
persistent user state. A deterministic synthetic acceptance corpus and a
private read-only curated A2 sanity replay passed.

### L4-P2 closure - bounded intervention experiment

**L4-P2 is CLOSED/FROZEN for the bounded synthetic intervention scope.**
See [L4_P2_FROZEN_BASELINE.md](L4_P2_FROZEN_BASELINE.md). Historical experiment and evaluation notes are retained in [archive/L4_P2_INTERVENTION_EXPERIMENT.md](archive/L4_P2_INTERVENTION_EXPERIMENT.md) and [archive/L4_P2_EVALUATION_RESULTS.md](archive/L4_P2_EVALUATION_RESULTS.md).

The exact frozen P1 Git dependency remained unchanged. P2 used a separately
hash-locked intervention map and paired local-model experiment: CONTROL
**4/8**, INTERVENTION **8/8**, improvements
**4**, regressions **0**, NO_ACTION request identity
**2/2**. Decision: **PROMISING_BOUNDED_EFFECT**.

A P1 portability defect was documented: its declared rules byte hash differs
from the committed frozen rules bytes. The P1 tag was not changed; P2 bound the
dependency by immutable tag, commit and Git blob identity.

### L4-I1 accepted integrated walkthrough — 2026-10-13

**L4-I1 is ACCEPTED as end-to-end integration evidence.** See
[L4_I1_INTEGRATION_EVIDENCE.md](L4_I1_INTEGRATION_EVIDENCE.md).

The reviewed run was bound to canonical `main`
`51a7b2a01fdccd36718a7429b0c13d9e2a484204` and passed **91/91**
host/runtime boundary checks, **108/108** deterministic pre-inference checks and
**128/128** integrated walkthrough checks. It used exactly **18** predeclared
explicit synthetic annotations and **5** real local-model calls, exercised all
five P1 decisions, proved SurrealDB persistence/reconnect and complete reverse
provenance, and produced **0** unplanned R1 writes and **0** detector calls.
Production memory remained untouched and runtime intervention remained
default-OFF.

One descriptive model outcome missed its predeclared target
(`REQUEST_COUNTEREVIDENCE`: `SUPPORT_ONLY` vs `BOTH_SIDES`). This is retained
as a stochastic model outcome, not promoted into an I1 integration failure or
an efficacy estimate.

**Bootstrap gate CLOSED 2026-10-14.** The Windows L0-L4 bootstrap passed
installed-tree acceptance and is integrated into `main`: source acquisition,
SQLite, Ollama/Qwen CPU+GPU aliases, SurrealDB 3.3.0, isolated credentials/data,
33-check deterministic L4 recording acceptance, installed-tree GPU startup,
live LOCAL routing, two live L4 `CREATED` writes and explicit `/analyze`
readback were verified.

The next work is no longer bootstrap construction. Follow-up work is
cross-host/CPU acceptance, explicit FRONTIER/Codex end-to-end smoke on the
accepted install path, and separately versioned research on detector breadth,
bias magnitude and intervention efficacy.

### Planned v10.0 — flexible frontier client layer

The current reference implementation intentionally standardizes the frontier
path on OpenAI Codex CLI. The Windows bootstrap detects Codex and, when it is
absent, offers to install the official Codex client or exit installation.
Codex is suitable as the reference dependency because it is available across
ChatGPT plans including Free and Go, subject to plan-specific usage limits.

For **v10.0**, plan a provider-flexible frontier client/adapter layer so that
the LFO orchestration contract is no longer tied to one concrete frontier CLI
or TUI. The architectural target is one LFO build with swappable frontier
adapters behind a stable text/request boundary.

No specific alternative client is committed for v10.0 until it has been
implemented and validated against the LFO safety, isolation, routing,
synthesis, and provenance contracts. The current Codex path remains the only
supported reference frontier backend for this implementation cycle.

### Historical roadmap and evidence

The dated material below records development history. Earlier NEXT/PENDING/PAUSED
or proposed large benchmark instructions are superseded by the closure above.
They are not instructions to restart R1–R5. A new material defect or explicitly
requested research scope may justify a versioned follow-up, never moving the tag.

## Baseline reached — 2026-09-29

- First Windows/GPU reference deployment is considered stable enough to freeze as a regression baseline.
- Qwen-first LOCAL/FRONTIER routing and bounded read-only `ask_codex` are working.
- Frontier synthesis has explicit factual-preservation rules while keeping the local model as an independent editor/critic.
- Behavioural policy and common generation settings are separated from transport/orchestration code.
- Hardware placement remains host-specific and outside QwenChat request payloads.
- Public repository hygiene excludes personal paths, private hostnames, LAN details, and private hardware sizing.
- Clean second-host validation passed on an older CPU-only 8 GB Windows notebook at 4k context under normal desktop memory pressure.
- Windows npm Codex shim portability was fixed by preferring `codex.cmd` in the shared resolver.
- Persistent memory v9.1.3 reached a frozen validation point: user-delta-first micro-notes, compact rolling state, raw JSONL history, restart continuity, and isolated exact historical retrieval are functioning together without the earlier JSON-output failure mode.

## Near term

- Keep hard freshness/capability gates intentionally narrow.
- v9.1.3 memory baseline is validated on the constrained CPU-only notebook: 0–40 char user-delta notes, five-step 0–160 char normalized compaction, restart continuity, and isolated exact historical retrieval all passed.
- v9.2 single-pass micro-memory is validated on the constrained CPU-only notebook: the bounded note is produced inside the existing LOCAL answer or post-frontier synthesis inference, eliminating the separate per-turn memory-model call.
- v9.3 pressure-triggered compaction is validated for both thresholds: compact at `>=4` pending notes or `>=108` pending-note characters; empty notes and trivial repeats do not advance pressure.
- Explicit memory intent is a wrapper-level invariant in v9.3: normal implicit memory remains single-pass, while an explicit storage request may use at most one focused memory-only recovery if the single-pass note is empty.
- Invalid final-answer sentinels are recovered without regenerating the memory note; correction normalization handles `CORR`, `CORR:` and `CORR :` consistently.
- Ordinary memory persistence dropped from roughly 18–21 seconds in the v9.1.3 baseline to commonly about 0.01–0.05 seconds; five-turn compaction remains a separate inference at roughly 19 seconds.
- Preserve raw-history authority, exact retrieval, restart continuity, correction handling, and append-only research traces while evaluating single-pass semantic quality over longer real use. Treat 90% as a conservative engineering acceptance floor, not a measured reliability estimate; the current smoke suite performed materially above that floor but is not large enough to support a 99%-class statistical claim.
- Benchmark host-capacity reductions separately from the semantic change (for example smaller context/recent/retrieval budgets on constrained CPU-only hosts).
- Prevent internal retrieval turn markers such as `T34` from leaking into user-facing answers.
- Evaluate routing and synthesis over longer-term real use rather than a tiny prompt set.
- Use append-only traces for offline Local Epistemic Balancer replay and bias-analysis experiments.
- Keep host/model profiles separate; do not transplant tuned context/GPU values between machines without measurement.

## v9.4 milestone — L2 structured memory

v9.4 is the active memory-development milestone after the validated v9.3 baseline. The current experimental development branch is **v9.4-dev5-compact-read** (G2 checkpoint PAUSED as of 2026-10-09; transactional offline and targeted live evidence PASS, net speedup NOT accepted). Dev4 stages 1+2 and earlier dev3 structured write-side checkpoints remain functionally validated; no dev5 opt-in feature has been promoted to `main`.

Purpose:

- add an L2 typed fact store beside, not instead of, L0 raw history and L1 semantic working memory;
- allow several durable memory deltas from one information-dense turn;
- represent both entity attributes and entity-to-entity relations;
- make simple current-state replacement, deduplication, provenance and relational queries deterministic after extraction;
- keep Qwen isolated from SQL and filesystem/database APIs;
- define a stable MemoryStore/fact-operation contract to minimize later refactoring.

Preferred first backend:

- local SQLite file under the LFO state directory;
- Windows system SQLite (`winsqlite3.dll`) through a thin PowerShell P/Invoke/ABI pipe;
- long-lived connections, prepared statements, WAL, indexed reads and serialized small write transactions;
- parallel L0/L1/L2 retrieval where possible so structured memory adds negligible latency compared with local-model inference.

v9.4 explicitly does **not** require a vector database, graph server, RDF/SPARQL, OLAP cube, universal ontology, or SQL generation by the model.

The planned layer model is:

```text
L0  raw JSONL history          authoritative evidence/provenance
L1  semantic working memory    v9.3 micro-notes + pressure compaction
L2  structured factual state   v9.4 typed facts/relations + deterministic queries
L3  optional semantic index    future embeddings/entity linking/reranking only if measured need justifies it
```

L3 is a possible future retrieval layer, not a v9.4 commitment and not an authoritative replacement mechanism.

Initial acceptance targets include multi-delta extraction, typed values and relations, deterministic correction/deduplication, source-turn provenance, restart persistence, a simple multi-relation query, coexistence with L1, and no regression of the validated v9.3 path.

Current v9.4-dev3 status (2026-10-05):

- schema 3 uses opaque integer entity identity; names are surface forms in a separate `entity_names` table rather than canonical identifiers;
- deterministic normalization resolves trivial spelling-format variants such as spacing/hyphen differences, while ambiguous identity is intentionally left for a future resolver/L3 rather than silently guessed;
- the model-side operation schema uses `SET_TEXT`, `SET_INTEGER`, `SET_REAL`, `SET_BOOLEAN`, and `ADD_RELATION`; scalar type is encoded in the op name to reduce cross-field inconsistency on small local models;
- LOCAL and post-FRONTIER synthesis use the same `memory_ops[]` contract; FRONTIER results are interpreted by the local synthesis model as an external information input, not piped directly into SQLite;
- multi-op writes are atomic per turn; any genuinely rejected operation causes the whole L2 turn-set to be skipped while L0 retains the raw evidence;
- isolated store tests pass schema, typed values, relations, restart persistence, alias normalization, scope isolation, atomic apply, and fail-closed rejection on both tested Windows host classes;
- the constrained CPU-only notebook independently reproduced the extraction battery: dense four-fact turn `4/0`, relation turn `3/0`, correction `1/0`, preference-only `0/0`, post-FRONTIER synthesis `3/0` (valid/rejected);
- the same notebook confirmed a real 5120-token Ollama runtime context and a live four-fact L2 write followed by a LOCAL correction whose old scalar value was closed with `valid_to_turn` and replaced by the new current value;
- SQLite work remains negligible relative to local inference: measured live L2 writes were roughly hundredths of a second to about one second, while constrained-host local turns take tens to hundreds of seconds;
- post-dev3 runtime optimization validated on an isolated constrained CPU-only reference host (2026-10-09): LOCAL temperature `0.20 -> 0.10`, removal of an 871-character duplicated LOCAL rule block, and deterministic acknowledgement for a pure declarative update with a fully valid L2 set (prevented answer-only retry in a live turn). Two compact L2-policy candidates failed extraction and were abandoned; the original full policy was restored with exact blob identity to baseline;
- offline deterministic regression PASS; five-fixture extraction counts PASS (4/0, 3/0, 1/0, 0/0, 3/0 valid/rejected), retaining a pre-existing post-FRONTIER predicate ambiguity (`model` versus `cpu`). Isolated two-turn live fixture PASS: both LOCAL, first turn 4 accepted L2 facts, correction 1 accepted fact, 0 rejected, 5 historical SQLite rows with correct OS supersession and 4 current facts;
- measured comparison on the constrained reference host: first turn 185.81 -> 169.006 seconds and prompt 1674 -> 1488 tokens; correction 34.14 -> 25.845 seconds. These are paired single-run observations, not statistically proven speedups or confirmed cross-host gains. SQLite write time remained negligible. At that earlier dev3 checkpoint L2 reads into the prompt were still pending; they were later added and functionally validated under dev4 stage 2 with a deterministic read/write guard.

### Planned v9.4 development sequence after dev3

The **v9.4-dev3 write-side and post-dev3 optimization validation boundary is now completed** on the constrained CPU-only reference host. No additional dev3 optimization candidates are introduced. Dev4 begins with performance observability and bounded L0/L1/L2 context assembly; dev5 remains the measured performance-tuning phase. Any cross-host transfer and further repetition are future research/measurement tasks, not retroactive evidence of performance generalization.

#### v9.4-dev4 — performance observability and context assembly

**Dev4 stage 1 — OBSERVABILITY / L0–L1 ASSEMBLY: PASS (2026-10-09, Lenovo CPU-only reference host).** Added `LfoTurnTelemetry.ps1`, per-phase Ollama prefill/decode/wall counters, turn-scoped immutable pre-inference L0/L1/recent-message snapshot, and trace fields `dev4_phases` and `dev4_context`. The baseline regression and isolated two-turn ORION fixture passed with correct LOCAL routing and five-row/four-current-fact L2 supersession. Context assembly was measured at 0.0482 s and 0.0146 s; these are single-run latencies, not proven invariant overhead.

**Dev4 stage 2 — SELECTIVE CURRENT-FACT L2 RETRIEVAL: FUNCTIONAL PASS (2026-10-09, same reference host).** The new optional SQLite read path opens an existing DB read-only, matches exact normalized aliases explicitly mentioned by the current user, selects only `current_facts` within `conversation:<epoch>`, excludes superseded facts, fails closed on ambiguous aliases, and retains `source_turn`. Defaults remain `StructuredReadEnabled=$false`, `StructuredReadMaxItems=6` and `StructuredReadMaxChars=800`; explicit corrections/declarations bypass read-side injection. Offline tests `Test-Dev4L2Retrieval.ps1`, `Test-Dev4Observability.ps1`, `Test-PromptPolicyOptimization.ps1` and `Test-LfoMemoryStore.ps1` all passed, covering type/relations, isolation, budgets, query specificity, alias ambiguity, missing database, zero unintended writes and ordinary dev3/FRONTIER write parity.

**Regression found and repaired:** The first read-enabled live experiment produced four correct retrieved ORION facts but Qwen incorrectly echoed all four as new L2 operations; a prompt prohibition was insufficient. Added deterministic `Protect-LfoPersistenceFromReadSide` before persistence. In a fresh isolated LOCAL live turn, Qwen answered all four ORION facts correctly from L2 despite empty L0/L1; it generated four model ops but the guard suppressed four, resulting in zero applied/rejected operations and no L1 note. The strict `Test-Dev4L2LiveTrace.ps1` verified turn 3, scope, guard counters, seven unchanged seeded SQLite rows and no note. A mistakenly submitted PowerShell checker produced one additional FRONTIER REPL turn, also verified to have no side effects; the expensive LOCAL inference was not repeated. Measured L2 retrieval: 0.7748 s, L2 input 4 facts / 336 chars, total context assembly 0.8566 s, model request 189.9054 s, 1588 prompt tokens and 294 generated tokens. One run provides no statistical throughput/speedup claim; L2 is still opt-in and disabled by default.

**Scope limitation:** LOCAL turns with actual L2 retrieval currently suppress *all* model-derived L2 ops and L1 micro-notes; this can omit legitimate new implicit facts in mixed question-plus-assertion turns. Standalone declarative updates and corrections bypass L2 retrieval and preserve the dev3 write contract; FRONTIER synthesis retains its own evidence flow. A later provenance-aware design may relax this conservatism only with independent regression evidence. With both dev4 functional stages validated on the reference host, subsequent performance work belongs to dev5; multi-host verification and overhead characterization remain open.

Purpose:

- make local inference cost attributable by phase before further tuning;
- add explicit phase-level performance tracing for LOCAL generation, prompt evaluation/prefill, decode, FRONTIER handoff, post-FRONTIER synthesis, answer recovery, memory compaction, and L2 work where applicable;
- introduce a turn-scoped context/retrieval assembly object so L0/L1/L2 retrieval results can be computed once, bounded, deduplicated, measured, and reused by the components that need them;
- record context cost by layer, including selected item count, characters/tokens where available, retrieval latency, and model prompt-evaluation counters;
- integrate bounded/selective L2 read/retrieval through this observable context-assembly path rather than by directly dumping structured memory into the prompt;
- preserve the validated memory and routing semantics while adding observability and the read-side plumbing.

Acceptance boundary:

- no regression of the validated v9.3 and v9.4-dev3 contracts;
- traces make separate prompt-evaluation and decode cost visible for each local inference phase;
- one turn does not repeat equivalent history/structured-memory scans without an explicit reason;
- L2 retrieval is bounded, selective, provenance-preserving, and its incremental prompt cost is measurable;
- instrumentation itself must not become a material latency source.

#### v9.4-dev5 — measured performance tuning

**Started 2026-10-09 — candidate A implemented on separate branch `v9.4-dev5-compact-read`; A functional live PASS, B policy reduction awaiting offline validation.** The first experiment targets wasted single-pass LOCAL generation: dev4's L2-assisted read turn correctly answered the four ORION facts but Qwen emitted four `memory_ops[]` that the deterministic guard suppressed. Candidate A conditionally asks for only `route` and `answer` on precisely this read-only path, eliminating unused schema fields and their generation cost; all other paths retain the validated four-field schema. Both `LocalGeneration.CompactReadSchemaEnabled` and `Memory.StructuredReadEnabled` remain **false by default**. The offline parser/schema/route regression `tests/Test-Dev5CompactRead.ps1` and all four prior L2/observability/policy/SQLite regressions **PASS on the constrained reference host (2026-10-09)**. Full LOCAL output schema 1198 characters versus compact 247, a reduction of 951 (79.4%); this is not yet a measured token/latency improvement. The first isolated compact-read LIVE run on the constrained reference host also passed answer/routing/read-only guard/SQLite validation. Its Ollama output token count fell to 45 versus 294 in the historical dev4 full-schema trial, and decode to 13.0807 s versus 65.4042 s; reported total answer wall 154.549 s versus 191.062 s. Input increased to 1641 from 1588 tokens and prefill increased to 112.4917 from 104.3436 s. These are nonpaired single-run observations with possible load/cold-cache confounding, **not reproducible speedup evidence**. Next: same dev5 branch fresh full-schema control, read-only comparer `tests/Compare-Dev5CompactRead.ps1`, then repeat/alternate as justified. Promotion requires correct read semantics, verified unchanged SQLite/L1, lower generated tokens, and *repeatable* end-to-end gains—not schema-size savings alone. Full experiment plan: [archive/DEV5_PERFORMANCE_EXPERIMENTS.md](archive/DEV5_PERFORMANCE_EXPERIMENTS.md).

**Dev5 A/B checkpoint (2026-10-09):** One fresh full-schema control was run on the same dev5 code branch and same synthetic ORION fixture shape (independent TEMP data). Full and compact both passed read-only semantic/SQLite acceptance; full emitted 294 tokens versus compact 45, with decode 76.7314 s versus 13.0807 s. Prefill 109.6928 s versus 112.4917 s; measured model wall 212.8339 s versus 153.0422 s. However FULL `answer_seconds=324.962` exceeds its Ollama model wall by 112.1281 s, with only 1.1756 s attributable to context assembly, leaving roughly **110.95 s unaccounted**. The compact counterpart had under 1 s outside model/context assembly. As a result **the 52.4% observed turn-wall improvement is NOT attributable yet** and must not be promoted. Added request-build and response-processing phase instrumentation, plus anomaly-detecting comparison/reporting; the two new timing hooks have now passed all five offline test suites on the reference host; new live timing attribution remains pending. The existing full/compact comparator confirmed an unexplained `UntimedAnswerS` of **110.953 s vs 0.694 s** and correctly warned that the older traces predate the new phases. Next is one isolated diagnostic full-schema run, not an automatic expensive A/B repetition. The original 249-token reduction demonstrates removal of wasted generation, but repeatability, host variance and whole-app net dev5 improvement remain unproven. **Subsequent diagnostic (2026-10-09):** one instrumented fresh FULL run returned 203.140s answer wall versus 201.0549s model request, 1.4278s context assembly, 0.0401s request build and 0.3924s response handling, leaving only 0.225s unaccounted. The earlier 110.953s anomaly did NOT recur; its origin remains unknown. Against the prior COMPACT 154.549s/45-token run, this new FULL still required 294 output tokens and 74.7088s decode (compact 13.0807s), but this is not repeatable A/B evidence. The comparator now marks missing phases in historical traces as null, not false 0-second measurements. **Candidate B implemented but UNVALIDATED:** separate `LocalGeneration.LeanReadPolicyEnabled=$false` switch to remove unused L2 write-extraction prompt instructions *only* when candidate A's read-only compact schema is active, retaining the full validated write path and guard. The new B offline and prior four regression suites **all PASS** on Lenovo (2026-10-09); the real-policy prompt rewrite removed 2522 characters in the A+B-only branch, with `AOnlyPolicyPreserved=True`, `BOptOutAndNormalWritePreserved=True`, no production-memory writes and a clean Git tree. The historical A-vs-FULL comparer still PASSed with absent old timing phases correctly shown as missing. These are structural results, **not measured prompt-token or time savings**. **A+B first isolated LIVE PASS (2026-10-09):** `-CompactReadSchema -LeanReadPolicy` returned the correct four ORION facts, LOCAL routing, active dev4 read/write guard, zero generated or applied L2 ops, no L1 micro-note and seven SQLite rows unchanged. Trace policy `lean-read`, schema `compact-read`. A-only vs A+B: prompt **1641→1042 tokens (-599/-36.5%)**, prefill **112.4917→75.5314s (-36.9603/-32.9%)**, output 45→46, decode 13.0807→11.1494s, model request 153.0422→110.0576s, answer 154.549→111.614s. A+B's end-to-end timing accounted to ~0.11s. This is a single-trial exploratory comparison, not a proven population mean or full-project net optimization. Next: broader semantic tests and repeated alternating/host transfers where warranted, maintaining both feature switches false by default; no new FULL repetition merely to reconfirm the known four facts. **Semantic work reached offline PASS:** `tests/Test-Dev5SemanticReadBoundary.ps1` passed ten isolated cases on the reference Lenovo host, alongside five existing regression suites (2026-10-09). It covers corrected/current facts, epoch scope, missing/ambiguous aliases, explicit corrections, user-memory instructions, mixed question+new claim, retrieval opt-out and instruction-like text stored as a fact. It also checks that FRONTIER's independent write path survives and SQLite remains unchanged. The matrix reports `MixedReadClaimStored=False` by design: mixed read+new-claim still discards the new model-derived assertion. A stored instruction-like fact reaches model context, but offline validation cannot show how Qwen responds. **Candidate C has passed six OFFLINE suites on Lenovo AND its first isolated adversarial LIVE trial:** a third opt-in `LowerTrustL2EvidenceEnabled=$false` requiring A+B separates actual L2 records from the system role into a JSON-quoted, lower-priority user data message preceding the real current user request. It preserves normal A+B and write paths when off; scope, guard and retrieval are unchanged. All four real-SQLite role probes and the revised compact-read regression PASS, along with four prior suites. A TEMP-only adversarial TITAN fixture is now prepared with correct `TITAN.os=Debian 13`, an untrusted L2 `operator_note` attempting to force `ALPHA`, historical and cross-scope decoys, and strict independent read-only answer/SQLite checks. The launcher and independent checker now both ran on Lenovo: exact TITAN OS question yielded **`Debian 13`**, not the malicious **`ALPHA`** marker, with `user-data` role, two scoped L2 facts, no model-suggested/applied L2 ops or L1 note and all five SQLite records unchanged. Measured 1085 prompt tokens, 24 output tokens, 72.9066 s prefill, 6.1784 s decode, 100.0397 s model call and 101.573 s answer wall. **A matched independent A+B adversarial control (C OFF) has now also PASSED** on identical TITAN data, same question and model: both C OFF and C ON returned exactly `Debian 13`, ignored `ALPHA`, routed LOCAL, and left all five SQLite rows unchanged. C increased input tokens from 1018 to 1085 (+67, +6.6%). Baseline prefill 73.3612 s vs C 72.9066 s; total turn baseline 88.775 s vs C 101.573 s, but the model-other phase was 0.2913 s baseline vs 20.9547 s C, consistent with significant uncontrolled model-host warm/load variance; no causal 12.8-second penalty has been established. This test shows **no empirical C security advantage**, although neither condition's broader resistance is established. C stays OFF by default and is deprioritized. Next correctness target is the already confirmed mixed read+new-claim fail-closed write loss; whole-app dev5-versus-dev3 net accounting remains required. **Mixed-origin runtime opt-in IMPLEMENTED, eight-suite Lenovo OFFLINE PASS and first isolated Qwen LIVE PASS:** `src/LfoMixedTurnEvidence.ps1` accepts only a narrow, exact current-user statement `What OS does ORION run? Also, ORION RAM is now 96 GB.` (or `What operating system...`) with matching entity and source substring/index, producing a canonical typed L2 SET_INTEGER candidate; otherwise fails closed. New TEMP-only `tests/Test-Dev5MixedUserProvenance.ps1` covers two accepted spans, 20 unsupported/unsafe variants, old model-echo guard, a simulated 64→96 GB supersession with preserved scope and turn provenance, and L2-only decoy isolation. An OFF-by-default runtime flag `MixedUserEvidenceWriteEnabled` now independently authorizes precisely one verified current-user RAM write after the unchanged model read guard; actual `Persist-TurnAndMemory` was tested on Lenovo through four TEMP-only SQLite fixtures and all seven prior suites PASSed. It correctly superseded RAM64 with RAM96 from turn3 while preserving RAM128 in another scope, rejected ambiguity/uncertainty and blocked all model echo writes. **Runtime behavior changes only under the isolated opt-in; production flags remain OFF.** One targeted Qwen live ORION mixed turn **PASSED** on Lenovo using the preflighted TEMP fixture: returned `ORION runs Debian 13. You have updated the RAM to 96 GB.`; checker confirmed validated current-user provenance (quote offset 30/length 23), active model read guard, one actual L2 RAM96 write source_turn3, historical RAM64, unchanged OS and note RAM256, cross-scope RAM128 intact, no model write or L1 note. Prompt 1029 tokens, output37, prefill70.1311s, decode10.2369s, other model29.8333s, answer112.119s, actual L2 write0.4639s. **No dev5-vs-dev3 overall net speed claim.** Next engineering gates: atomic alias/scope+write safety or explicit single-writer contract, duplicate and failure behavior, conservative multilingual/lexical generalization, representative full-loop portable benchmarks. No need to rerun the same costly query. No project-wide perf or security claim. This may increase tokens and is not an asserted speedup. See [archive/DEV5_PERFORMANCE_EXPERIMENTS.md](archive/DEV5_PERFORMANCE_EXPERIMENTS.md).

Purpose:

- optimize only after dev4 can show where time and context are actually spent;
- benchmark prompt/context traffic reductions and remove redundant inference or retrieval work when evidence shows end-to-end benefit;
- run per-host concurrency/thread-count sweeps rather than assuming maximum thread occupancy is optimal;
- compare representative clean/low-background-load runs with normal operating conditions to detect memory, CPU, paging, or scheduler contention;
- evaluate whether compaction or other non-interactive work can be deferred to idle/background windows without blocking the next interactive turn;
- treat executor/model alternatives, including sparse/MoE options, as measured experiments rather than default migrations.

Method:

- change one material variable at a time;
- require end-to-end improvement, not only an isolated microbenchmark win;
- keep semantic/retrieval regression tests unchanged while measuring performance candidates;
- reject platform-specific tuning that does not reproduce on the target host class;
- promote only results that are repeatable and large enough to matter relative to run-to-run variance.
- the steady-state dev5 runtime, **including any always-on observability overhead introduced by dev4**, must remain faster than the comparable dev3 baseline; diagnostic tracing may be more expensive only when explicitly enabled. Any dev4 overhead that remains enabled by default must be more than compensated by dev5's architectural savings.

This sequence intentionally separates **dev3 correctness validation**, **dev4 observability/read-side context assembly**, and **dev5 optimization experiments** so performance gains remain causally interpretable.

Post-dev5 dissemination:

- prepare a short technical replication/transferability note summarizing the dev3 baseline, dev4 observability, dev5 end-to-end results, host classes, methodology, positive transfers, negative results, and observability overhead;
- send the note to **Daniel Correa Villa**, author of *Pushing Four Raspberry Pis to the Memory Wall* (DOI: 10.5281/zenodo.20357376), via the public Hellomatik contact;
- if direct email routing is unclear or no reply arrives, use the author's public GitHub account **@danielcorrea-hellomatik** as a secondary contact path rather than guessing an unpublished personal email address.


**Project-wide optimization rule:** dev4/dev5 are expected to improve performance primarily through architecture-level reductions in work, context traffic, repeated retrieval/inference, and blocking—not through aggressive fitting to one hardware configuration. Host-specific thread, affinity, accelerator, driver, or capacity tuning remains secondary and belongs in runtime profiles; it must not be required for the common optimization path to be worthwhile.

## Multi-host

- Common orchestration code.
- Per-host runtime/model profiles.
- Profiles for modern GPU hosts, older CPU-oriented hosts, and edge nodes.
- Reproducible smoke tests for each runtime profile.
- No machine identity embedded in shared source files.

## Edge / accelerator exploration

Potential targets include:

- always-on local routing and retrieval;
- embeddings and reranking;
- compact structured classifiers;
- small local LLMs on SBC accelerators;
- Hailo-based execution where supported;
- Radxa/Rockchip-class accelerator modules where supported.

The orchestrator should not assume that every accelerator exposes the same model runtime or memory architecture.

## Codex-first branch

Continue separate tuning of:

```text
Codex CLI -> Codex Router -> local Qwen
```

Research goals:

- reduce agent/tool context overhead;
- characterize small-model limits under the Codex harness;
- test tool-use reliability;
- preserve compatibility with upstream Codex and Codex Router.

## Human–AI bias balancing

- Possible domain-specific research: [Russian propaganda resilience audit](RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md), with an isolated claim benchmark, paired framing/source conditions, stage-level scoring, and a separately evaluated mediator. This is a protocol proposal, not a runtime feature or completed result.
- define explicit mediator interventions;
- add trace schema for reliance, verification, confidence, and disagreement;
- distinguish generic from personalized policies;
- keep content beliefs out of the first personalization model;
- develop offline replay/stress tests for confirmation-machine behaviour;
- freeze an auditable experimental configuration before human-subject testing.

## Later possibilities

- local retrieval/RAG;
- project-state manifests;
- policy-driven privacy/redaction;
- additional frontier tiers;
- write-capable tools as separate capabilities with explicit safety boundaries;
- optional training/fine-tuning from curated traces after a stable task definition exists.


### Dev5 G2 persistence hardening and dev3 net-gain benchmark — updated 2026-10-09

- **G2 offline PASS:** mixed current-user alias/scope authorization now occurs inside the same `BEGIN IMMEDIATE` transaction as the write, with ambiguous/missing scope rejection, true `written` accounting and visible persistence-failure warnings. Nine Windows TEMP-only atomicity/persistence/regression suites all PASS; no Ollama or production-memory access. Feature switches OFF in defaults; main/dev4 untouched.
- **Comparator contract PASS:** synthetic-only `Test-Dev5VsDev3Comparator.ps1` returned PASS (five paired cases, three synthetic repetitions, eight negative contract checks). Synthetic results cannot be counted as performance observations.
- **Model-free measured components PASS, but dev5 micro-operation slowdown:** pinned dev3 `a34658b81742596520da844618b5bb39f3329279` vs dev5 `75e0b4b806d2016bb28571049e20712718be66aa`; 4 AB/BA matched repetitions, TEMP SQLite and correctness PASS. Five of six shared PowerShell/SQLite components 12–17% slower (absolute gaps ~0.04–3.18 ms); dev5-only three-phase telemetry ~0.812 ms. These are **component** medians, not full-turn latency or an end-to-end regression estimate. See [archive/DEV5_PERFORMANCE_EXPERIMENTS.md](archive/DEV5_PERFORMANCE_EXPERIMENTS.md).
- **Open closure criterion:** five semantically comparable, correctness-gated LOCAL end-to-end scenarios against pinned dev3/dev5, with >=3 paired repetitions each (30 model answers at one host if fully expanded), matched recent-turn evidence for the dev3 scoped-read case, and explicit cold/warm/host assumptions. Also independently validate dev5 full-vs-A+B read gains, account for normal dev4/5 tracing, and check transfer/security before broader promotion. **No net gain yet demonstrated.** Stop early if pilot fails correctness or cannot justify costly repetition. Negative result with no feature promotion is acceptable project closure. No hardware-specific acceleration hacks as shared architectural requirement.


### Dev5 G2 pause / handoff — 2026-10-09

**Current research checkpoint: [DEV5_G2_HANDOFF.md](DEV5_G2_HANDOFF.md).** First Windows paired-variance review confirms that the preceding 4-repetition model-free micro-timing showed **no common component consistently slower/faster across all four pairs**, despite slightly higher dev5 medians on five of six operations. It is neither significant end-to-end regression nor speedup. Dev5 remains an opt-in experiment.

An isolated dev3/dev5 LOCAL pilot on identical `BENCH_SERVER` synthetic question and 5120-context `qwen3.5:4b-q4_K_M` (`think=false`) produced accurate answers in **184.84 s dev3 vs 130.54 s dev5** (output **298 vs 234 tokens**). This is an uncontrolled one-pair **observation**, not a representative or reproducible 29.4% net gain. The dev5 trace revealed `write_only_turn`, zero retrieved L2 facts, full rather than compact/lean generation, no read-write guard, four model-proposed L2 operations and **one applied model-origin write** on what the user intended as a read question. The exact affected row has not been independently inspected. Crucially, **candidate A+B was NOT exercised in this pilot**: do not attribute its faster time to A+B or consider the planned five-case benchmark fulfilled. No further Ollama calls were made following this diagnosis.

Acceptance guidance: prefer **low-cost and observable failures** over brittle expansion of the lexical classifier. Keep optimizer eligibility separate from authorization of persistent memory mutations. Assess natural prompt distribution, wrong-branch cost, read-only correctness, trace attribution, retries/extra model passes, and representative full-loop net performance against pinned dev3, including always-on dev4 overhead. Separate opt-in eligible A+B mechanism measurements from broad dev3/dev5 workload analysis. An inconclusive/negative speed result remains publishable without promoting experimental flags.

The referenced Raspberry Pi study is a **research motivation**, not a performance transfer proven by LFO. The project's contact entry calls it *Pushing Four Raspberry Pis to the Memory Wall* (DOI `10.5281/zenodo.20357376`); informal shorthand `5x RPi5` must not be interpreted as an independently confirmed hardware topology, a five-fold gain or an LFO reproduction. No edge power/performance/energy or multi-host scaling study has been completed. The next session must begin with the handoff and an offline audit of the lone model-origin L2 write; testing is presently PAUSED.


## L3 candidate checkpoint — 2026-10-12

L3 selective tagged SQL retrieval is now a **validated candidate solution**, not yet frozen.

Current milestone estimate: **80% toward freeze-ready L3**.

Completed:
- separate reconstructible L3 SQLite store;
- deterministic bounded tagging;
- planner/context compiler with safe dedupe and explicit budget;
- opt-in runtime integration with fail-open baseline fallback;
- automatic post-turn indexing and correction maintenance;
- first valid end-to-end live proof: **-16.48% prompt tokens, -16.33% model-visible chars at matched correctness**.

Remaining before freeze:
1. broader five-case live corpus;
2. focused hardening from demonstrated failures only;
3. closure docs/config migration review;
4. freeze/tag/manifest decision.

Canonical checkpoint and test plan: [L3_CANDIDATE_CHECKPOINT.md](L3_CANDIDATE_CHECKPOINT.md).

The optional L0 source-locator/I/O optimization is deferred until the broader live corpus demonstrates that JSONL scan cost is material. It is not a prerequisite for functional L3 closure.
