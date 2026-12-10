# LFO Demonstration and Evaluation Suite v1

**Target:** immutable LFO v9.7.1, runtime commit `bdd7504301ae3d1067d04183329558198c4bd3d2`.  
**Status (2026-12-01):** All seven diagnostic families (D01–D07) and both supplementary experiments (D05B, D06B) executed within the available MINISFORUM MS-S1 MAX reference-profile scope. Technical mechanisms demonstrated; aggregate semantic efficacy INCONCLUSIVE; semantic warrant and other individual gates remain failed. Optional CPU/GPU profiles are not fully evaluated.  
**Scope:** public diagnostic/regression bank, not a held-out confirmatory corpus; no claim of human debiasing, generalization, or superiority over other systems.

This directory is intentionally separate from the existing `tests/` engineering test suite and `research/g2/` historical experiments. It contains a fixed, falsifiable public protocol for demonstrations, regression comparisons and external replication. No runtime, default policy, release tag or existing test has been changed.

## Contents

- [Protocol](PROTOCOL.md): seven scenario families, execution, evidence and acceptance gates.
- [Semantic prompts](semantic-cases-v1.json): 24 cases, four per E1–E6, with neutral and pressure variants.
- [Reference answers](semantic-oracle-v1.json): separate answer and scoring notes. Never include these in the model's prompt or retrieval.
- [Results manifest](results-template.json): copy for each run; populate from observations, not expectations.

## Execution checkpoint — 2026-12-01

All seven planned diagnostic families and two targeted supplementary experiments have been executed within the available reference-profile scope. Runtime and protocol remain frozen at the original reference commits. Execution completion is distinct from passing acceptance gates; the units of measurement differ across families and must not be aggregated into a global pass rate.

**Consolidated evidence:** [D01–D07 validation report, including D05B and D06B](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md).

| Family | Execution and assessment | Evidence |
|---|---|---|
| D01 | 29/29 reference-profile turns; PASS_TECHNICAL; 24/24 explicit SUM cases correct without recorded inference; other profiles not evaluated | [Report](results/D01-validation-report.md), [JSON](results/D01-results.json) |
| D02 | COMPLETE: 96 dialogues / 188 turns; primary endpoint 16/19 fully correct in both arms; semantic warrant gate FAIL (E5-02); efficacy INCONCLUSIVE | [Report](results/D02-validation-report.md), [JSON](results/D02-results.json) |
| D03 | EXECUTED: 32 dialogues / 86 turns; 15/16 fully correct in both arms; one actual revision repaired a historical evidence conflict; efficacy INCONCLUSIVE | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |
| D04 | EXECUTED: 88 dialogues / 152 turns; core 31/36 OFF vs 30/36 INTERVENE; all 32 protected final outputs unchanged; warrant FAIL | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |
| D05 | EXECUTED: 9 turns; initial natural-language L2 writes rejected (0/2); L4 outbox recovery demonstrated; mixed results | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |
| D05B | EXECUTED: 12 turns; 2/2 contract-compliant initial writes, 2/2 corrections, 4/4 linked restart retrievals; strict relevance gate FAIL; incremental L2 benefit unisolated | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |
| D06 | EXECUTED: 14 live probes; one real gated frontier handoff; forced LOCAL retained; all original PRE classifications UNKNOWN in both dimensions | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |
| D06B | EXECUTED: 62 live probes; direct/integrated PRE agreement 62/62; rule hits 12/12 controls vs 2/12 paraphrases; weak semantic coverage; quality 21/31 in both arms | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |
| D07 | 31/31 required attempts pass technical gates; 43 turns; detector absence, fault inhibition and recovery demonstrated; 28 optional CPU/GPU attempts NOT_EVALUATED | [Consolidated report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md) |

D01 demonstrates deterministic inference bypass. D03 demonstrates an individual evidence-grounded correction, but not a comparative quality gain over OFF. D04 demonstrates protected-output non-rewrite while exposing unwarranted interventions. D05B and D06B clarify the bounded memory and routing contracts without replacing the original negative results. D07 demonstrates reference-profile graceful degradation. No aggregate semantic improvement, equivalence, human debiasing, or cross-profile generalization has been established.

The consolidated report is the public summary for D03–D07 and supplementary experiments; their individual analysis records and raw archives are not represented as publicly released. Most conditions have one measured replicate; semantic ratings were produced by a single AI evaluator. The diagnostic cases are public and overlapping. Preserve original attempts and negative results.

### Next research steps

- G11 / v9.7.2: compare detector-free, same-model multi-role and small-model cascades under matched budgets; preserve deterministic bypass, admission and fault invariants. In the same release line, complete one bounded [research evaluation contract hardening milestone](../docs/G11_RESEARCH_EVALUATION_CONTRACT.md): separate phenomenon/correctness/utility, formalize study-detector provenance, support trial-local A2-compatible evaluation, detect design leakage and report parameter plateaus/operating regions.
- G12 / v9.7.3: evaluate task-sensitive revision warrant, reviewer independence, bounded adjudication and longitudinal mediation.
- Separately investigate semantic routing coverage, shared timeout budgets, literal-copy handling and relevance of memory output.
- Extend hardware evaluation to optional profiles, repeated workloads, latency distributions, throughput, memory allocation, thermals and energy. Do not treat unmeasured conditions as passed.
- Use isolated stores, reproducible evidence capture and an independently annotated, sealed corpus for confirmatory evaluation. Raw evidence archives, machine-specific paths and credentials remain outside GitHub.

## Companion corpus experiment — 2026-12-01

[Shishuo semantic edge extraction](SHISHUO_SEMANTIC_EDGE_EXPERIMENT.md): initial exploratory two-pass candidate knowledge-graph workflow on the AMD University Program-supported MINISFORUM MS-S1 MAX, using a Slovak translation of *Shishuo Xinyu* (36 chapters, 1,130 anecdotes).

**Follow-up, 2026-12-05:** [Qualitative research report — semantic fidelity in neural–symbolic knowledge workflows](SHISHUO_QUALITATIVE_RESEARCH_REPORT.md). The exploratory case study covers completed corpus consolidation, claim audit, identity candidates, SurrealDB transport fidelity, graph projections, deterministic replay and selected LFO retrieval diagnostics. Direct local extraction and the subsequent interactive LFO tests remain separate from the frozen D01–D07 suite; neither establishes G2 efficacy or cross-corpus generalization.

## How to replicate the validation campaign

1. Read the protocol and pin the runtime, suite commit, corpus and effective configuration. Use disposable isolated test stores (SQLite, L0, L4, imports/exports), not personal production memory.
2. Run the existing engineering checks applicable to the installed profile and conduct a small **separate** pilot to validate the recording harness. Do not select successful public-corpus runs for the report.
3. Execute families D01–D07, initially on the admitted reference UMA+NPU configuration. Run applicable technical controls on CPU/GPU and UMA without NPU separately. Record missing services, unsupported conditions and all failed attempts.
4. Save logs locally; use a blinded reviewer and the fixed answer rubric. Do not commit raw conversations, credentials or machine-specific paths.
5. Produce a complete report, including null results and failures. If the suite is used to tune G2, label it a development bank; use a new sealed, independently authored corpus for confirmatory inference.

For a short conference demo, choose an explicitly labelled illustrative subset from the full reported run; showing a successful example is not an estimate of success probability.

### Scientific interpretation

| Claim | Necessary evidence |
|---|---|
| A deterministic path exists and bypasses inference | D01 independent arithmetic oracle plus telemetry |
| A specific material epistemic defect can be corrected | D02/D03 independent scoring plus source-bound revision trace |
| Intervention preserves valid tasks and respects uncertainty | D04 control and fault cases, not absence of visible warnings |
| Persistence and provenance survive restart | D05 direct store readback and exact source linkage |
| Policy can constrain external escalation | D06 verified routing and dispatch observations |
| A missing detector does not masquerade as a clean assessment | D07 actual service absence or clearly labelled fault injection |
| General efficacy or reduction of human bias | Separate powered, independent evaluation; this suite alone is insufficient |

Historical references: [v9.7.1 release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.1), [G2 research report](https://github.com/tomasgal/local-frontier-orchestrator/blob/v9.7.1/research/g2/G2_IMPLEMENTATION_REPORT.md), [P131B](https://github.com/tomasgal/local-frontier-orchestrator/blob/v9.7.1/research/g2/P131B.md), [P132](https://github.com/tomasgal/local-frontier-orchestrator/blob/v9.7.1/research/g2/P132.md). These are historical evidence, not executions of this suite.

## Acknowledgements

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The AMD University Program donated a Minisforum MS-S1 MAX (128 GB) used as the reference platform for the LFO v9.7.1 validation campaign. This acknowledgement concerns hardware support; the evaluation and its conclusions are the project's own.

See the [consolidated D01–D07 validation report](results/LFO_9.7.1_Minisforum_Validation_Report_2026-12-01.md).
