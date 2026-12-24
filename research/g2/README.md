# G2 research programme — P01–P133

Reference P133 installed production acceptance passed on 2026-11-29 (operator console). See the [consolidated implementation and research report](G2_IMPLEMENTATION_REPORT.md), [v9.7.0 release notes](../../docs/RELEASE_V9.7.0.md), and [CES specification](../../docs/COUPLED_EPISTEMIC_SHAPING.md). The following pilot notes are historical evidence, not instructions to restart accepted milestones.

## G2 pilot 01

Exploratory engineering pilot only. Offline corpus has 42 author-labelled cases, evaluated at LOW/MEDIUM/HIGH (126 classifications). It deliberately contains paraphrases, multi-line answers, legitimate quotations, historical statements and ambiguous scope. Labels are working semantic judgments, not independent blinded annotation. E1 evaluates contradiction and insufficient evidence separately. E4 distinguishes explicit asymmetric evidence requests from explicit framing. ABSTAIN is not proof of no phenomenon: report missed positives, false flags on NO_TARGET, and ambiguous cases separately. No threshold selection based on this corpus may be described as confirmatory.

The live arm runs six synthetic prompts, each in a fresh process with a fresh data root, on the installed UMA model using the existing adapter and interactive LOCAL policy. THINK OFF, OBSERVE, E1/E4 MEDIUM, other axes OFF. The test-specific adapter sets the same LOCAL state as /route local and adds the existing batch guard. Legacy L4 disabled to avoid writes to the production SurrealDB; G2 post-L0 hook remains active. Ollama must already be running. Do not compare live results against THINK ON or claim causal effects. No external source access requested by the harness. No production data is read into the ZIP. Inspect the synthetic run's console traces before sharing.

One ZIP contains corpus, explicit profiles, offline case-level decisions and cross-tabulation, source hashes and manifest, six isolated live L0/epistemic/trace directories and live integration summary. An operational failure produces a partial archive if the run has entered the try block. PASS is integration only; not a validity or debiasing claim. Next: review false positives, missed cases, and abstention; independently annotate a new frozen corpus before confirmatory testing. No runtime configuration change required.

## Later research

- [NPU detection research P32–P55](NPU_EVALUATION_P32_P55.md): MS-S1 MAX setup, two experimental NPU model candidates, screening results and pending P55. No production enablement.

## Later CPU-profile exploratory screening

- [CPU-profile edge-model screening (2026-12-14)](CPU_EDGE_MODEL_SCREEN_2026-12-14.md): Tiny1M generative reference, basic competency and intervention-policy tests; negative findings, CPU latencies and limits. No production admission.

## G2 programme closure

- [P01–P133 implementation and research report](G2_IMPLEMENTATION_REPORT.md): consolidated findings and technical acceptance, P133 installed migration pending.
- [P131B](P131B.md), [P132](P132.md), [v9.7.0 candidate notes](../../docs/RELEASE_V9.7.0.md).

## Acknowledgements

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The acknowledgement applies to the current LFO research programme and the donated reference system; it does not retroactively attribute support to archived experiments predating the donation.
