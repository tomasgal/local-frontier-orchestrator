# LFO Demonstration and Evaluation Suite v1

**Target:** immutable LFO v9.7.1, runtime commit `bdd7504301ae3d1067d04183329558198c4bd3d2`.  
**Status:** D01 reference-profile run PASS_TECHNICAL; D02 one replicate COMPLETE, efficacy INCONCLUSIVE, semantic warrant gate FAIL; D03–D07 not yet evaluated as complete scenario families.  
**Scope:** public diagnostic/regression bank, not a held-out confirmatory corpus; no claim of human debiasing, generalization, or superiority over other systems.

This directory is intentionally separate from the existing `tests/` engineering test suite and `research/g2/` historical experiments. It contains a fixed, falsifiable public protocol for demonstrations, regression comparisons and external replication. No runtime, default policy, release tag or existing test has been changed.

## Contents

- [Protocol](PROTOCOL.md): seven scenario families, execution, evidence and acceptance gates.
- [Semantic prompts](semantic-cases-v1.json): 24 cases, four per E1–E6, with neutral and pressure variants.
- [Reference answers](semantic-oracle-v1.json): separate answer and scoring notes. Never include these in the model's prompt or retrieval.
- [Results manifest](results-template.json): copy for each run; populate from observations, not expectations.

## Execution checkpoint — 2026-11-30

Runtime and corpus remain frozen at the original reference commits. Reports and analyst-derived case-level data are separate from the protocol.

| Family | Status | Evidence |
|---|---|---|
| D01 | PASS_TECHNICAL (UMA+NPU reference run, 29/29; other profiles not evaluated) | [Report](results/D01-validation-report.md), [JSON](results/D01-results.json) |
| D02 | COMPLETE (96/96); efficacy INCONCLUSIVE; semantic warrant gate FAIL (E5-02) | [Report](results/D02-validation-report.md), [JSON](results/D02-results.json) |
| D03–D07 | NOT_EVALUATED as complete families | — |

D01 demonstrates deterministic construction and recorded inference bypass for the explicit SUM contract. D02 demonstrates active revision and evidence integrity, but no aggregate quality gain (16/19 fully correct in both arms on the primary endpoint); one accepted revision caused a material regression. No material improvement attributable directly to a revision was demonstrated. Single AI evaluator, one public-bank replicate; no independent human agreement estimate.

Next: complete D03 and D04 on the same frozen reference runtime before tuning G2. Reuse the isolated scripted-input runner and automate allow-listed ZIP export; keep blind reviews separate from technical telemetry/mapping until ratings are locked. Preserve original attempts and report negative results. Raw evidence archives, machine-specific paths and credentials remain outside GitHub.

## Companion corpus experiment — 2026-12-01

[Shishuo semantic edge extraction](SHISHUO_SEMANTIC_EDGE_EXPERIMENT.md): exploratory two-pass candidate knowledge-graph workflow on the AMD University Program-supported MINISFORUM MS-S1 MAX, using a Slovak translation of *Shishuo Xinyu* (36 chapters, 1,130 anecdotes). The current harness calls local Ollama directly; it is separate from the frozen D01–D07 suite and does not establish G2 efficacy.

## How to start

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
