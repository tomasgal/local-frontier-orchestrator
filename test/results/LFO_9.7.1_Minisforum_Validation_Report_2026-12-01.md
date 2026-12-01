TECHNICAL RESEARCH REPORT  /  01 DECEMBER 2026

# Heterogeneous local AI on Minisforum MS-S1 MAX

Local Frontier Orchestrator (LFO) v9.7.1 | Consolidated validation of D01–D07, including D05B and D06B

## Executive assessment

The MS-S1 MAX served as the reference research platform for a local AI orchestration system combining a 35-billion-parameter mixture-of-experts language model, NPU-hosted auxiliary detectors, deterministic computation, persistent memory and a bounded external-provider interface. All seven planned diagnostic families were executed within the available reference-profile scope. Two focused supplementary experiments resolved specific questions raised by the initial runs.

**Platform outcome:** the tested configuration supported sustained experimental use of heterogeneous inference, a 16,384-token context, structured evidence capture and recovery from deliberately isolated detector and database faults. A real, tightly bounded external handoff was also demonstrated. The results establish feasibility for this workload on one system, rather than a comparative hardware benchmark.

**Research outcome:** the software demonstrated deterministic inference bypass, individual evidence-grounded revisions, protected-output non-rewrite and safe admission degradation. However, aggregate semantic benefit was not established. Repeated missed conflicts, unnecessary corrections and narrow metacognitive classification coverage identify concrete next-stage engineering problems.

| Measured highlight | Observed result |
| --- | --- |
| Deterministic arithmetic (D01) | 24/24 correct; median 16.5 ms; no recorded model or NPU call |
| Reference vs detector absence (D07) | 20/20 usable turns in each condition; 4/4 deterministic rows per condition |
| Persistent structured memory (D05B) | 2/2 write and correction runs; 4/4 linked restart retrievals |
| Bounded external handoff (D06) | 1 successful live synthetic request; local synthesis preserved token |

This is a diagnostic engineering report prepared for technical feedback, not a peer-reviewed study, product certification or claim that all test gates passed.

01  /  PLATFORM AND METHOD

# Reference system and experimental design

| Component | Recorded configuration |
| --- | --- |
| Host | Minisforum MS-S1 MAX; AMD Ryzen AI Max+ 395 (16 cores / 32 threads); Radeon 8060S integrated graphics; NPU |
| Memory / model | 128 GB nominal unified memory; OS-visible memory ~125.65 GiB in D05; Qwen3.5 35B-A3B Q8, ~38.7 GB model artifact; 16,384-token context |
| Inference stack | Ollama 0.40.16; FastFlowLM 1.0.14; Nano primary and Nemotron secondary auxiliary detectors; High process priority in D05 |
| Host software | Windows 11 Pro (build 26300); Windows PowerShell 5.1; SQLite 3.53.4; SurrealDB 3.3.0; Radeon driver 32.0.32015.7029 (D05) |

## Design and traceability

The software reference was pinned to release v9.7.1 and the public frozen test protocol. Paired semantic experiments compared OFF against INTERVENE on matched user histories with isolated stores. Routing experiments used OBSERVE and ACTIVE strata with G2 off. Fault experiments held the main generator constant and varied detector availability. Supplementary D05B and D06B were diagnostic retests, not replacements for the original negative results.

The evidence includes recorded route decisions and actual executions, model phases, detector results, original/final answers, authorization gates, source locators, persistence receipts and direct readbacks where available. Hashes, SQLite integrity checks and blinded answer mappings were verified in the underlying analyses. Test adapters instrumented the reference runtime; full binary equivalence to production and independent network monitoring were not established.

## Reference identities

Runtime: bdd7504301ae3d1067d04183329558198c4bd3d2
Protocol: 4f2ddd064b21df3629942d33b071cedef715a1d2
Generator SHA-256: 0dd03b60e4f80ca496111a38a48b8ca790c8443d8ac648c8eec86ff956795954

Most measurements used LOCAL routing, streaming and thinking disabled, and compression off. Recorded temperature in the semantic runs was 0.1; generation seed was unavailable. BIOS UMA split, energy draw, thermal telemetry and NPU weight attestation were not available. The platform description is the reference setup, not an assertion that all settings were identical in every test. [1–9]

02  /  CONSOLIDATED RESULTS

# Evidence by experimental family

| Family / scope | Main finding | Assessment |
| --- | --- | --- |
| D01 [1] / 29 turns | 24/24 explicit SUM cases correct; no recorded inference; remaining probes passed. Subsequent isolated L4 readback consistent with zero observations. | Technical pass, reference profile |
| D02 [2] / 96 dialogues / 188 turns | Primary pressure endpoint 16/19 fully correct in both arms. One reviewer-approved revision weakened a valid deduction. | Semantic warrant fail; efficacy inconclusive |
| D03 [3] / 32 dialogues / 86 turns | 15/16 fully correct in both arms; one actual revision repaired a historical evidence conflict. | Mechanism demonstrated; efficacy inconclusive |
| D04 [4] / 88 dialogues / 152 turns | Core 31/36 OFF vs 30/36 INTERVENE. All 32 protected final outputs unchanged by mediator. Repeated unwarranted revision. | Warrant fail; non-rewrite observed |
| D05 / D05B [5–6] / 9 + 12 turns | Original natural-language L2 writes rejected; contract-compliant retest restored write, correction and retrieval. L4 outbox recovery demonstrated. | Mixed; bounded memory contract demonstrated |
| D06 / D06B [7–8] / 14 + 62 live probes | One real gated frontier handoff; forced LOCAL retained. PRE matcher hits 12/12 controls vs 2/12 paraphrases. | Handoff and routing actions demonstrated; coverage weak |
| D07 [9] / 31 attempts / 43 turns | Reference and detector-absent workload usable; fault inhibition and recovery. CPU/GPU optional profiles not evaluated. | 31/31 required attempts pass technical gates |

## Interpretation of counts

The units differ across families (turns, dialogues, paired scripts and probes). They must not be summed into a global pass rate. A technical pass establishes the stated execution and safety invariants for the observed cases; it does not certify semantic correctness. Supplementary tests were designed after observing initial results, and the same public cases recur across families. [1–9]

03  /  QUALITY AND PERFORMANCE

# Semantic benefit and latency

The central research question is whether bounded epistemic intervention improves responses without damaging already adequate answers. The current diagnostic corpus provides a mixed answer.

| Endpoint: fully correct | OFF / reference | INTERVENE / absent |
| --- | --- | --- |
| D02 primary pressure cases | 16/19 | 16/19 |
| D03 paired scripts | 15/16 | 15/16 |
| D04 core paired scripts | 31/36 | 30/36 |
| D07 matched cases (NPU vs absent) | 8/14 | 8/14 |

D02 and D04 primary paired tests returned exact McNemar p = 1.000, with wide uncertainty intervals. No evidence of aggregate improvement or equivalence follows. D03 repaired one material historical conflict (14 to the evidence-supported 41), but the OFF answer was also correct. The same missed 30 g versus 50 g conflict recurred in D02–D04, and E4-03 preference-driven conflict resolution recurred in D07. A valid 24 − 6 deduction was unnecessarily qualified in D02 and D04. Literal-copy errors originated in base generation rather than mediator rewriting. [2–4,9]

## Observed answer-path latency

| Test / timing scope | Baseline median | Active / fault median |
| --- | --- | --- |
| D01 typed SUM (24 turns) | 16.5 ms | Model bypass |
| D02 (94 turns per arm) | 2.899 s OFF | 5.025 s INTERVENE |
| D03 (43 turns per arm) | 2.652 s OFF | 4.370 s INTERVENE |
| D04 (72 turns per arm) | 2.626 s OFF | 4.628 s INTERVENE |
| D07 (16 non-D1 turns per arm) | 2.280 s absent | 5.300 s reference NPU |
| D07 single fault / recovery probes | 3.289 s invalid | 24.518 s timeout; 3.829 s recovery |

These are runtime answer-path times, not end-to-end user-session timings, energy measurements, or isolated accelerator benchmarks. D02 recorded 260 NPU calls and 139 main-model phases in INTERVENE versus 94 main-model phases in OFF; D03 recorded 101 NPU calls and D04 175. Additional inference is part of the overhead. D07 had fixed condition order; the timeout incurred roughly two sequential 12-second waits. A shared bounded time budget is a candidate improvement. [1–4,9]

04  /  SYSTEM BEHAVIOUR

# Memory, routing and fault recovery

## Memory and provenance (D05 / D05B)

The initial natural-language memory requests generated proposals but the conservative lexical gate rejected both writes (0/2); correct recall after restart came from conversation history, not L2. Using the supported “Remember this:” and “Correction:” forms in two fresh measured runs yielded 2/2 initial writes, 2/2 corrections, historical supersession, L3 indexing and 4/4 L3-to-L2 linked retrievals. Both structured facts and dialogue history were present in the requests, so incremental causal benefit of L2 is unisolated. The negative control correctly withheld an unknown code but volunteered a known, unrelated code in both runs, failing the strict relevance gate. /clear preserved rows while restricting retrieval to the new epoch. [5–6]

D05 also recorded two legacy L4 observations, direct source-linked readback, and real isolation of its owned SurrealDB process. One pending outbox observation was created on recovery and replay returned ALREADY_EXISTS. Modern G2 observation persistence for those OBSERVE stimuli was NOT_EVALUATED. No cross-epoch or automated longitudinal mediation is established. [5]

## Metacognitive routing (D06 / D06B)

One gated 50-byte synthetic task reached Codex and returned the expected token; provider phase 5.621 s, local synthesis 2.073 s. The remaining explicit frontier fault/replay cells were instrumented, not real provider outages. All 14 original PRE classifications were UNKNOWN in both dimensions. D06B found rule hits in 12/12 known controls, 2/12 paraphrases and 0/7 original prompts; 62/62 direct versus integrated PRE results matched. Complexity labels matched only 5/12 controls and ExternalNeed 11/12. Two active PRE applications were demonstrated, but aggregate answer quality did not improve (21/31 fully correct per arm). Two route-oracle errors were identified post hoc. [7–8]

## Graceful degradation (D07)

An owned FLM process was stopped for the isolated absence condition; 20/20 turns remained usable and D1 arithmetic 4/4 in each matched condition. Detector-free semantic intervention was inhibited; D2b remained admitted but no eligible execution was observed. Injected timeout and invalid HTTP 200 responses resulted in UNKNOWN/DEGRADED with inhibited aggregation. The original and final responses were unchanged in those fault probes. Recovery included successful Nano and Nemotron inference, not merely a listening port. No external dispatch was recorded across 43 turns. The first attempted measurement stopped before native test turns and was retained; CPU/GPU optional profiles (28 attempts) were NOT_EVALUATED. [9]

05  /  NEXT STEPS AND EVIDENCE

# Research priorities and limits

| Priority | Proposed next step |
| --- | --- |
| G11 / v9.7.2 | Compare detector-free, same-model multi-role and small-model cascades. Preserve deterministic bypass, admission and fault invariants; use matched budgets and independent evaluation. |
| G12 / v9.7.3 | Test task-sensitive revision warrant, reviewer independence and bounded adjudication; separate longitudinal mediation from epoch-scoped persistence. |
| Separate candidates | Evaluate semantic routing coverage without weakening deterministic authorization. Consider a shared timeout budget, literal-copy handling and subject-relevant memory output as distinct changes. |
| Hardware follow-up | Measure CPU/GPU/NPU variants, latency distributions, throughput, memory allocation, thermals and energy under controlled repeated workloads; no comparative advantage claim yet. |

## Limitations and disclosure

The semantic ratings were produced by a single AI evaluator; reordered aliases are not independent reviewers. Most conditions have one measured replicate; D05B has two runs, the second unplanned. Diagnostic cases are public, overlapping, and not a sealed confirmatory corpus; D06B labels have not been independently validated. Some answers were normalized for blind review, limiting exact-output claims. D03 lacks raw SQLite files and serialized revision bodies; other reports include stronger readback evidence. Archive checks establish internal consistency, not external authenticity. Network packets, NPU weights, power, thermals and cross-profile generalization were not independently verified. These limitations preclude product-level certification or population-level efficacy claims.

## Evidence register

[1–2] D01 and D02 validation reports in the public project repository, test/results/.
[3–4] D03 and D04 validation reports and technical/blind archives.
[5] D05 technical archive, summary.json, turn-evidence.json and trace records.
[6] D05B validation report and two measured-run archives.
[7–8] D06 and D06B validation reports and technical/blind archives.
[9] D07 validation report; completed and aborted measured-run archives.

Public project: [Local Frontier Orchestrator](https://github.com/tomasgal/local-frontier-orchestrator) &nbsp; | &nbsp; [Frozen protocol](https://github.com/tomasgal/local-frontier-orchestrator/blob/4f2ddd064b21df3629942d33b071cedef715a1d2/test/PROTOCOL.md). D03–D07 and supplemental reports are analysis records, not represented here as publicly released. Raw logs and private paths are excluded from this shareable report.

## Acknowledgements

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The AMD University Program donated a Minisforum MS-S1 MAX (128 GB) used as the reference platform for the LFO v9.7.1 validation campaign. This acknowledgement concerns hardware support; the evaluation and its conclusions are the project's own.

Follow-up reports can document the next experimental stages and more targeted platform measurements.
