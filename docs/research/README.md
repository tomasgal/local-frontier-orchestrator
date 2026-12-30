# Research programme and reproducibility

[Home](../../README.md) · [Documentation index](../README.md)

LFO is a research instrument for studying epistemic mediation, human–AI interaction and evidence-grounded reasoning. Engineering feasibility, epistemic efficacy, and authorization to intervene are separate questions. Development studies and negative outcomes are retained, and confirmatory claims require evidence appropriate to their scope.

## Current studies

| Work | Evidence and status |
|---|---|
| G23 — selective memory and local inference | [M09 acceptance ledger and M10 distribution](G23-M09-M10.md), [M07 methodology](../G23-M07.md) |
| L4 — can a signal be recorded, annotated and used safely? | [Recording](../L4_RECORDING_MANUAL_ANALYSIS.md), [annotation](../L4_R2_FROZEN_BASELINE.md), [detector](../L4_D1_FROZEN_BASELINE.md), [intervention](../L4_P2_FROZEN_BASELINE.md), [integration](../L4_I1_INTEGRATION_EVIDENCE.md). Keep each adjacent frozen manifest with its original paths. |
| Ikhwan — can scoped retrieval retain attribution across graph, passage and comparison queries? | [Lab launcher](../../research/Start-IkhwanDev.ps1), [shared live setup](../../tests/IkhwanLiveFixture.ps1), separate Test-LfoIkhwan* probes for bridge, provider, graph, Rasail, scholarship, retrieval and comparison. Requires the original lab corpus for live checks. |
| G12 — arbitration, historical evidence and scoped consolidation | [Research synthesis](LFO_9.7.3_G12_RESEARCH_SYNTHESIS.md), [feature-freeze evidence](LFO_9.7.3_EPISTEMIC_MEDIATION.md); technical closure, confirmatory empirical HOLD |
| G11 — reviewer calibration and evidence binding | [Research report](LFO_9.7.2_EPISTEMIC_MEDIATION.md), [evaluation contract](../G11_RESEARCH_EVALUATION_CONTRACT.md); technical closure, calibration negative |
| Earlier G2 studies | [Implementation report](../../research/g2/G2_IMPLEMENTATION_REPORT.md), [controller contract](../G2_EPISTEMIC_CONTROLLER_V97.md) |
| Qwen3.5 4B quantization | [Exploratory compatibility and pilot report](QWEN35_4B_Q4_Q6_PILOT_2026-12-15.md) |
| Shishuo corpus research | [Qualitative report](../../test/SHISHUO_QUALITATIVE_RESEARCH_REPORT.md), [evaluation suite](../../test/README.md); independent semantic and cross-book validation remain open |
| Metalogicon literary demonstrator (23 Dec 2026) | [External case study and research transfer](METALOGICON_CASE_STUDY_2026-12-23.md); completed reading edition, negative autonomous arbitration, technical graph import PASS; independent semantic and philological validation open |
| Runtime priority | [Counterbalanced host experiment](../RUNTIME_PRIORITY_EXPERIMENT_V963.md); host-specific scope |

## Conceptual framework and methods

[Balancing the Loop](../HUMAN_AI_BIAS_BALANCER.md) · [Generic epistemic mediator](../GENERIC_EPISTEMIC_MEDIATOR.md) · [Coupled Epistemic Shaping](../COUPLED_EPISTEMIC_SHAPING.md) · [Research tooling](../RESEARCH_TOOLING_V965.md) · [L4 recording and manual analysis](../L4_RECORDING_MANUAL_ANALYSIS.md) · [Proposed propaganda resilience protocol](../RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md).

G12: [G12.1 contract](../../research/g2/G12.1.md), [frozen replay](../../research/g2/G12Replay.md), [pilot](../../research/g2/G12Pilot.md), [rubric](../../research/g2/G12Rubric.md), [rating and ordering plan](../../research/g2/G12.2-C.md), [frozen G12.5-A protocol at release v9.7.3](https://github.com/tomasgal/local-frontier-orchestrator/blob/v9.7.3/research/g2/G125A/protocol.md).

G11: [profile manifest](../../experiments/research/M07.json), [development data](../../experiments/research/M07B-development.json), [paired POST records](../../experiments/research/M07C2.csv), [auxiliary records](../../experiments/research/M07Y/M07Y.csv).

## Reproduction and citation

Record the exact Git tag/commit, model and quantization, backend version, hardware profile, configuration, evaluation unit, prompt/replay protocol and deviations. Preserve the separation of development and confirmatory evidence. Shared generations, reversed pairs and repeated calls are not independent research units.

[Citation metadata](../../CITATION.cff) identifies the archived software release v9.6.2 ([Zenodo DOI](https://doi.org/10.5281/zenodo.23373391)). Cite the actual tested release separately. See [dissemination](../DISSEMINATION.md) for publications and [licensing scope](../../LICENSING.md) for reuse permissions. Do not assume that all experimental data are licensed.

[Historical README and evidence summaries](../archive/README-2026-12-19.md) · [Literary demonstrators](../../case-studies/README.md)
