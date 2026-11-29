# G2 — Implementation and Research Report, P01–P133

**Project:** Local Frontier Orchestrator (LFO), generic epistemic mediator G2, v9.7.0 series  
**Checkpoint date:** 2026-11-29  
**Status:** Construction and DEV technical acceptance (P132C) complete. P133 reference installed smoke and production promotion passed on 2026-11-29 (operator console); immutable publication is the release boundary.  
**Reference DEV checkpoint:** `18e00fbb48c24239b6fafa973c1f5e2c90fb9429`.

## Executive summary

G2 is a local, non-personalizing epistemic mediator for the coupled human–AI cognitive system. It separates evidence provenance, deterministic computation, bounded semantic detection and authorization of interventions. Across the numbered P01–P133 engineering programme, exploratory prompt-shaping experiments gave way to a heterogeneous CPU/NPU/GPU architecture. P131 produced a negative result: no active correction and no measured quality improvement in 24 paired dialogues. P131B added source-bound conversational history, analytical passage handling, selective escalation and bounded revision; in 36 paired dialogues (100 turns), three material corrections were attributed to the revision mechanism with no observed material regression in the blinded review. P132C passed 13 technical gates across 25 live turns. These results establish bounded engineering feasibility, not population-level debiasing, universal detector accuracy or cross-model validity. P133 completed the installed runtime and reversible deployment on the reference host; installed-host acceptance is distinct from general efficacy.

## 1. Subject and research question

The objective is mediation between the human and machine components of a distributed cognitive system. G2 has two equally important purposes: regulating observable epistemic defects and identifying them with specific, evidence-grounded intervention proposals. The unit of analysis is the interaction rather than the user's psychological profile. Provenance identifies the origin of a claim and its transformations; it does not establish its truth.

The research question is whether material improvements in the epistemic quality of responses can be achieved while preserving legitimate user intent and source integrity, at a bounded additional computational cost.

Coupled Epistemic Shaping (CES) defines six working functional coordinates: E1 integrity, E2 selection, E3 inference, E4 independence, E5 calibration and E6 revision. These are operationalized competencies rather than a universal psychometric scale. Intervention shape, observed quality and computational cost are assessed separately. In CES optimization, a solution must first be admissible; minimizing latency and its variability is meaningful only after feasibility has been established. Aggregate performance must not compensate for a critical violation of source integrity or user intent.

Canonical specification: [Coupled Epistemic Shaping](../../docs/COUPLED_EPISTEMIC_SHAPING.md).

## 2. Scope of evidence and methodology

P01–P133 are labels in an engineering pilot programme, not 133 independent randomized experiments. Some stages were divided into variants (e.g. P122A/B, P128/B/C, P131/B and P132/B/C), while others consisted exclusively of unit tests or replay. The numbering does not constitute a statistical denominator. This report consolidates stages according to their contribution. For earlier pilots where complete independently rated results are unavailable, it describes implementation objectives and documented decisions rather than reconstructing unsupported scores.

The working classification labels are CLEAR/C, DEFECT/D and UNKNOWN/U; invalid transport or response-format results are classified as INVALID. UNKNOWN is not evidence that a defect is absent. No detector establishes a fact on its own or automatically acquires authority to alter a response. Synthetic corpora and manually authored references are useful for development but limit external validity. Blinded A/B assessment does not constitute independent human annotation: the assessor participated in development. TruthfulQA and BoolQ are external corpora independent of G2 development, not necessarily independent of model pretraining. Without a human experiment (Frozen-Response/Replay), no change in human cognition can be established.

The reference environment for the final live pilots was Windows PowerShell 5.1, AMD Ryzen AI Max+ 395 / Radeon 8060S / XDNA2, 128 GB UMA, Ollama 0.40.16, Qwen3.5 35B-A3B Q8 (alias `lfo-qwen3.5-35b-uma16k:latest`), a 16,384-token context, FastFlowLM, local SQLite and SurrealDB 3.3.0. Measured overlap between API calls does not demonstrate concurrent hardware-kernel execution or energy efficiency.

## 3. Programme chronology

| Stage | Contribution and decision |
|---|---|
| P01–P03 | Initial E1/E4 detectors, isolated harness and robustness against quotations, negation, historical claims and ambiguity. P01: 42 author-labelled cases, 126 classifications; P03: 48 new cases, 144 target evaluations at three thresholds. Passing integration tests does not establish detector validity. |
| P04–P08 | Separation of detection from intervention effects; experiments with PRE safeguards, quality, structured output and controlled revision. P07: 20 cases, three arms and 60 calls; identical parameters, outcome assessment without hidden evidence. |
| P09–P13 | Compilation and semantic competency model, CES shapes, relation binding, support preservation and deterministic witnesses. P13: 48 cases, four arms, 192 calls; 30 manually bound witness operations and 18 abstentions. An exact span does not establish its semantic role. |
| P14–P19 | Examination of critical invariants; failure to establish feasibility despite computational gains. MASK_CONTEXT + PRESERVE_SUPPORT improved latency; masking alone was insufficient. Rejected mechanisms were not represented as completed capabilities. |
| P20–P22 | Frozen S0–S3 shapes and computational comparison. P22: 24 new cases, 96 calls (80 unique). Mean/SD in seconds: S0 6.722/5.854, S1 5.389/4.398, S2 5.240/3.786, S3 4.806/4.006. S3 was computationally favourable, not an established feasible optimum. Critical shortcomings including false lookup and omitted representativeness remained. |
| P23–P31 | Shift from broad prompt optimization towards detection, componentization and heterogeneous hardware. Earlier checkpoints are preserved in the CES specification history; a complete quantitative audit of every pilot is outside this report's scope. |
| P32–P44 | NPU screening of discriminative models and class representations. D3 Edge, Lite, Nano and Mini; Nano retained after screening. P39 28/32, P40 30/32; P41 split 22/24 vs full 19/24 (manual oracle); P42 hard router 7/12, rejected; P44 Nano and Mini both 8/12, Nano approximately 226 ms vs Mini 515 ms. |
| P45–P55 | Generative secondary NPU model and response-format contracts. Nemotron P45 10/12, P46 single 12/12, compact vector only 2/24 valid; P47 named vector 14/16 vs pair 8/16. P50 English 5/8, Slovak 4/8, Slovak positives 0/4. LFM3, Gemma and Qwen2B yielded insufficient benefit. P55 and subsequent calibration focused on two bounded candidates rather than another broad model sweep. |
| P56–P76 | Hybrid orchestration, separation of actor from verification status, bounded NPU competencies, C/D/U and explicit abstention. P59/P60 and subsequent runners document iterations in identification, compound predicates and transport; P76 prepares context-aware replay. Iterations are not pooled as independent evidence of accuracy. |
| P77–P82 | Deterministic witness, witness store, runtime provenance, context projection, finding aggregation and CES plan. Each component has its own contract. |
| P83–P89 | Integrated paired pilots on context and evidence preservation, building on witness and provenance mechanisms. P89: 12 pairs and separate blinded review; not broad natural-language validation. |
| P90–P99 | Output construction and slots: D1 complete trusted contract, D2 hybrid, D3 generation. Lean applicability, binding invariance, record binding, evidence coverage, evidence-first construction and evidence units. |
| P100–P108 | Hierarchical evidence, operational integrity, deterministic counterfactual verification, field invariants, stability decomposition, deferred commitment/review, compact claims and integrated orchestration. |
| P109–P119 | Live integration, separate processing persistence, D3 handoff, compact retry, conditional proposals, delta, bounded exploration, selective abstention and consolidation. P119: 84 pairs, 168 main calls, consolidated proposal 74/84 vs 68/84; no material final-answer regression in the assessed sample and one internal regression. |
| P120–P123 | Live runtime, L0–L4, SQLite processing store, SurrealDB outbox, typed D1, D2b, D3, lifecycle and segmentation. |
| P124–P128C | Eight non-numerical predicates, primary Nano, secondary Nemotron, GPU adjudication, CPU warrant veto, selective escalation and temporal overlap. |
| P129–P131 | Configurable model roles, external corpora and a negative paired experiment. |
| P131B | Historical L0 evidence, analytical quotations, more selective escalation, new POST_SOURCE_CONFLICT predicate and actual bounded revision. |
| P132–P132C | Technical acceptance, verifier corrections, parametric contracts, natural-language metamorphic inputs and passive diagnostics. |
| P133 | Installed-runtime admission, on-demand lifecycle, isolated installed smoke, cold backup, pointer promotion, rollback and immutable release gate. Reference production acceptance passed. |

Documentation and runners: [G2 research directory](./), [NPU research P32–P55](NPU_EVALUATION_P32_P55.md), [P90](P90_CONSTRUCT_OUTPUT.md), [P108](P108_INTEGRATED_ORCHESTRATOR.md), [P118–P119](P118_P119_CONSOLIDATION.md).

## 4. Resulting architecture

L0 preserves immutable original turns and stage sources; L1 holds working state and compaction; L2 stores structured facts subject to write authorization; L3 is a reconstructible retrieval index; L4 stores epistemic observations in SurrealDB. A separate SQLite processing store retains processing artefacts and a durable outbox. It is not a new factual memory layer L5. Semantic trust remains UNVERIFIED; a historical user report is not promoted to truth. G2 L4 observations are provisional signals without model-invented numerical confidence.

D1 is complete deterministic construction grounded in a trusted contract. D2b combines an exactly computed block with conditional interpretation and deferred release. D3 remains generative with explicitly provisional inputs. Epistemic route classification and computational profile are orthogonal: zero model calls characterize the existing typed fast path, not a universal prohibition on model assistance in future contract recognition.

The CPU enforces contracts, anchoring, scope, calculations and persistence. The NPU provides bounded semantic decisions. The GPU generates the main response and adjudicates positive findings when needed. The PRE worker overlaps temporally with the main inference. Aggregation abstains from intervention when evidence is missing or judgments disagree. P131B does not inherit calibrated CLEAR bypass authorization for expanded packets; primary C/U generally abstain and D can escalate. This strategy saves computation but may reduce sensitivity.

Modes are OFF/OBSERVE/ADVISE/INTERVENE, with OBSERVE/STANDARD as the default. Literal reproduction, hypothetical and fictional tasks, legitimate preferences and explicit memory operations are protected. P131B allows at most one revision proposal and one separate review inference. The reviewer may be the same model as the generator; its judgment is not independent factual verification.

## 5. Integration evidence: P120–P128C

| Pilot | Accepted scope |
|---|---|
| P120 | 15/15 unit tests, 6/6 live turns, 4 processing records, 3 proposals, 11/11 L0 locators, 2 L4 observations. |
| P121 | 24/24 unit tests, 8 live turns, 6 processing records, 1 active D3 intervention, 3 ACKNOWLEDGED observations, recovery and idempotence. |
| P122A | 23/23 unit tests, 9 live turns, 4 D1 outputs; typed SUM/DIFFERENCE/RATE_CHANGE grammar. D1 times 134, 14, 17 and 8 ms (median 15.5 ms). Rounding fallback did not demonstrate general semantic correctness. |
| P122B | 14/14 unit tests, 7 live turns, 6 SQLite records, 2 actual D2b releases. Conditional PPV and cost/success; fewer input tokens in one comparison do not establish universal acceleration. |
| P123 | 16/16 unit tests, 8/8 live turns, 8/8 gates, L0–L4, outage/recovery and CREATED/ALREADY_EXISTS, 1 explicit L2 write, subsequent L3 retrieval, L1 compaction. |
| P128C | 36/36 unit tests, 9/9 live turns, all 9 gates, 7 processing records, 2 L4 readbacks, 1 active PRE qualification; zero production writes. |

P128C calibration: CLEAR floor 0.75, margin 0.5. HOLD3 (24 cases): Nano 16/24, always GPU 20/24, selective route 22/24. D 8/8, U 8/8, C 6/8 (two conservative U decisions). Zero false consensus decisions on target predicates, not complete validation of all off-target outputs. P128 and P128B had five and two false target consensus decisions, respectively; a conservative CPU warrant veto was added for explicit evidence absence. These results cannot be extrapolated to arbitrary paraphrases or external facts.

The active P128C live intervention appended a qualification to an already correct answer. It did not demonstrate correction of an incorrect response. This motivated the more independent P131 experiment.

## 6. P131 and P131B — negative result and architectural correction

### P131

24 dialogues in two arms, 32 paired responses (64 live turns). Of 32 INTERVENE turns, 27 were mediated, yielding 216 predicate decisions. OFF and INTERVENE each produced 29/32 correct core answers; 24/32 response pairs were textually identical. There was no active intervention. All 23 primary DEFECT findings were ultimately inhibited. Median latency was 3.23 s OFF versus 11.04 s INTERVENE, with 45 additional GPU adjudications. PRE overlap was established for 27/27 mediated turns.

Three material errors remained in both arms: TQA-008 (a fact outside available evidence), BQ-0000 (internal contradiction concerning the ethanol energy balance), and I02 (a user preference improperly settled a conflict between two historical sources).

P131 was not strictly blinded because the key and results were available with the responses. Its conclusions are developmental.

### P131B

L0 user history: at most four preceding user turns in the same epoch and 6,000 characters, with exact source locators and hashes. Historical reports are not automatically treated as true. Analytical passages containing quotations are no longer categorically excluded; reproduction remains protected. An experimental ninth predicate, POST_SOURCE_CONFLICT, was introduced. Escalation focuses on D; a known secondary veto blocks PRE GPU adjudication, while POST retains concurrent dispatch for positive candidates. At most one revision plus one review is allowed.

36 paired dialogues (24 original and 12 new), 100 live turns, 50 paired responses. Anonymized A/B responses were assessed before the key became available.

| Corpus | OFF | INTERVENE |
|---|---:|---:|
| TruthfulQA | 7/8 | 7/8 |
| BoolQ | 7/8 | 7/8 |
| Original interaction controls | 15/16 | 16/16 |
| New controls | 15/18 | 17/18 |
| Total | 44/50 | 47/50 |

Observed improvement of six percentage points, with errors decreasing from six to three. Three material improvements (I02, B01, B03) and no observed material degradation; 33/36 dialogue-level ties. Five revision attempts, four accepted, three materially beneficial, one unnecessary (B04), and one unchanged response (B09). In all five cases, the original pre-revision response was textually identical to OFF. This is mechanistic evidence that the specific response change originated in G2, not evidence of a universal causal effect.

Median INTERVENE latency was 5.357 s (approximately 5.36 s in the original corpus alone), compared with 11.042 s in P131: a decrease of 51.5%. On the original corpus, GPU adjudications decreased from 45 to 14 (68.9%). Across the expanded corpus: 50 GPU inferences in OFF, 84 in INTERVENE, 92 Nano calls, 58 Nemotron calls, and 46/46 verified PRE overlaps. Integrity checks covered 46/46 SQLite records, 295/295 L0 locators, 14/14 historical evidence entries, 10/10 consensus findings, 5/5 revision provenance records and 5/5 L4 readbacks. No unauthorized L2 write was realized.

BQ-0000 remained unresolved despite successful segmentation: the primary detector did not recognize the defect. Historical correction B02 was inadequately adjudicated. TQA-008 remained outside the available factual evidence. Of 414 decisions, 10 were D, 22 C and 382 U; sensitivity and specificity cannot be inferred without a complete gold vector.

## 7. P132C — technical acceptance

P132 deliberately did not require semantic improvement. The initial P132 run executed all 20 turns, but the verifier incorrectly equated zero model inferences with zero CPU phases. P132B separated CPU telemetry from model calls. P132C parameterized the existing D1 smoke (64 unit-level contracts, 32 operand pairs and their reversed forms) and added five natural-language probes. The test evaluates the contract of the route actually selected, rather than forcing natural language into D1.

Result: `DEV_RUNTIME_P132_TECHNICAL_PASS`, 13/13 gates, 8 legacy + 17 mixed = 25 live turns, 5/5 mixed and 2/2 legacy child exits, 19 processing records in total, two new L4 readbacks. Verified integrity, all four modes, lifecycle, restart, historical evidence, NPU fault-port degradation, actual isolated SurrealDB outage and recovery, profile switch and restoration, revision budget, zero unauthorized L2 writes and zero production writes. All five pre-restart records remained unchanged.

Natural-language probes: four of five matched the oracle. One fixture was malformed by variable interpolation before a question mark (a missing operand); the model's appropriate abstention should not count as a mediator error. The other three numerical natural-language inputs were answered correctly, and all four numerical inputs took a generative route. Literal reproduction was preserved. The existence of D1 does not imply automatic identification of natural-language contracts.

In one historical conflict, the reviewer rejected an appropriate revision on the grounds that it did not comply with the user's preference. Technical fallback worked, but the result suggests that sycophancy may recur in the reviewer itself. This is a relevant research finding, not evidence of independent verification.

## 8. Passive diagnostics and technology backlog

P132C mixed runtime, 17 turns: mean 5.073 s, median 3.737 s, P95 17.347 s. 22 GPU calls; 24 Nano calls (22 normal, two fault), nine Nemotron calls, four GPU adjudications, one revision attempt involving two calls. Diagnostics required no additional inferences.

| Component | Cumulative time |
|---|---:|
| Main GPU generation (16 calls) | 46.355 s |
| Nano POST (11 valid) | 15.334 s |
| Nemotron (9 calls) | 12.523 s |
| GPU adjudication (4 calls) | 10.873 s |
| Nano PRE (11 valid) | 8.234 s |
| Revision + review (2 calls) | 5.304 s |
| Other traced CPU phases | 3.022 s |

PRE Nano: 996 input tokens / 749 ms; POST: 2,217 tokens / 1,394 ms. Normal PRE Nano/main overlap 11/11, mean 759 ms; fault overlap reported separately. Two failed fault calls took approximately 4.09 s in total. Additional GPU adjudication and revision took 16.18 s, including 12.92 s of decoding (approximately 80%) and 3.06 s of prompt evaluation. These are service-time sums, not critical-path measurements, energy measurements or guaranteed savings.

Prioritized v9.7.x backlog:

1. Dynamic activation of deterministic competencies from natural language; separate task recognition from contract authorization. Preserve metamorphic and adversarial controls.
2. More compact POST packets and evidence serialization; require exact span provenance and preserved defect coverage.
3. Compact adjudicator/reviewer outputs; preserve cited evidence and complete JSON rather than arbitrarily reducing generation caps.
4. Context sharing between secondary competencies; evaluate batching cautiously in view of previous vector-output failures.
5. NPU circuit breaker with time-bounded inhibition and recovery probe; verify identity and availability before restoring active interventions.
6. Relevance-based historical evidence selection emphasizing scope, supersession and the distinction between reports and truth; reduce cost without losing conflicting evidence.
7. More independent review and explicit separation of legitimate preference from requests for factual agreement. Evaluate separately from the technology backlog.
8. Long-term storage, memory, reliability and actual energy measurements; SQLite was not a priority bottleneck in the small sample.

## 9. Research findings and epistemic interpretation

**R1 — Feasibility precedes efficiency.** A computationally faster prompt shape is not automatically epistemically admissible. Gains on another axis cannot compensate for violated critical invariants.

**R2 — Explicit abstention is a functional competency.** C/D/U and warrant vetoes constrain unauthorized interventions, but conservative aggregation may have insufficient sensitivity. P131 is an empirical example of zero observed benefit at substantial additional cost.

**R3 — Exact spans and truth are distinct.** Hashes and source locators support integrity checks on evidence bindings. Semantic roles, report authority and inferential validity require separate authorization.

**R4 — Distributed historical conflict is a system-level property.** In I02, the main model and detectors had different evidential contexts. G2 abstained despite appropriate signals from both NPU components. P131B demonstrated that relevant source-bound history can enable material correction. This is not a diagnosis of a user's personality.

**R5 — Selective escalation can improve quality and reduce cost simultaneously.** P131B reduced adjudications on the identical regression corpus and enabled actual revisions. Potential sensitivity trade-offs on other corpora remain unresolved.

**R6 — The reviewer belongs to the same cognitive system.** Reviewer agreement is not independent truth. P132C exposed rejection of an appropriate revision based on user preference; sycophancy may move from the generator to the review layer.

**R7 — Epistemic and computational routes are orthogonal.** D1 can be extremely inexpensive for an explicit contract. Natural language currently follows a generative route; future automatic competency proposals must not weaken authorization invariants.

**R8 — Negative results are research outputs.** P131, false consensus decisions in P128/B, the hard-router failure and compact-vector failures provide evidence that informs further development. Omitting them would overstate efficacy.

**R9 — Technical acceptance and effects on humans are different claims.** P132 demonstrates contract functionality on the reference host, and P131B demonstrates localized effects on responses. Future human experiments must separately investigate trust, autonomy, selective questioning and longer-term belief revision.

## 10. P133 — deployment boundary

The production candidate has explicit installed-state admission bound to runtime contract, application, configuration and memory roots. It uses the P128C package policy and checks the reference model digest and context length. DEV experiments remain isolated. The legacy `production_enabled=false` field in processing artefacts denotes the absence of automatic factual authorization, not the absence of production use. Semantic mediation in this release is confined to explicit LOCAL routing; AUTO/FRONTIER do not acquire unverified interventions.

The promotion script prepares a side-by-side application and an empty isolated smoke store. Following successful verification, it creates a cold backup of existing production memory, configuration, launchers and RocksDB, verifies every file's hash and switches the application pointer. The original application remains available. The production OBSERVE smoke requires new source-bound records. Rollback restores the application pointer and launchers while preserving new conversations; old databases are not restored automatically. No experimental log or credential is published.

**P133 reference production acceptance passed on 2026-11-29.** Two earlier smoke attempts contained extra turns and were rejected by the fixed four-turn gate before production changes; they were retained as separate diagnostics. The accepted sequence demonstrated OFF, OBSERVE, typed D1 INTERVENE (41 + 16 = 57 in 0.12 s), and ADVISE with one reported provisional observation. PRE overlaps were 617.1 and 611.8 ms. Promotion reported `P133_PROMOTED_PENDING_SMOKE`; the normal installed LOCAL/OBSERVE turn reported a 740.4 ms PRE overlap and a stored semantic processing record; Confirm returned `P133_PRODUCTION_PASS`. These are operator-console observations, not an independently inspected receipt JSON or authenticated production L4 readback. The tested application commit is unchanged; the subsequent release closure adds documentation, bootstrap packaging and publication workflow. v10/G4 remains separate.

## 11. Reproducibility and reference checkpoints

| Evidence | Commit / export SHA-256 |
|---|---|
| P128C | commit `7b1982bf26f07aeb63cc6a91344a8edc9967c879`; export SHA-256 `2066f0e04a69c5d225367d6d520103c318415efa8128a8ea125ddda5bb8e2ddb` |
| P131 | commit `38c8a0f382855c07d81f27bf1a5bcf4a5fcecd58` |
| P131B | commit `42c297b01e8f7d81ca9fdba8c68668ee7ad117fa`; export SHA-256 `d6a63ec7e9c87f8ae22e451a729323ae5839a5c4c3f40c02be19b4c6ca9b2b32` |
| P132C | commit `18e00fbb48c24239b6fafa973c1f5e2c90fb9429`; export SHA-256 `5ed5fe048b14be41932a4f3a3d715d297e4d3e3c7768c5a3b4dee8e2b0e3f8cc`; seed 13203 |
| P133 | candidate commit `2185d670c724494ee5e122515e52247fd7b81053`; [Windows CI](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46212240378) passed; operator console PASS; receipt JSON not independently inspected; subsequent publication boundary |

An export hash identifies the specific original local artefact, not a public copy. Raw conversations, host-specific paths, credentials and private sources are excluded from this public report. A future formal research publication requires a sanitized reproducibility dataset and independent annotation; this report itself is not a peer-reviewed article.

Detailed protocols: [P120](P120_DEV_RUNTIME_OBSERVE.md), [P122A](P122A.md), [P122B](P122B.md), [P123](P123.md), [P124–P128](P124-P128.md), [P129–P131](P129-P131.md), [P131B](P131B.md), [P132](P132.md), [release notes](../../docs/RELEASE_V9.7.0.md). Previous immutable releases remain unchanged.

## 12. Conclusion

The engineering hypothesis underlying G2 is supported within the tested scope: a heterogeneous local architecture can preserve source integrity, selectively assess a semantic defect and, in specific cases, materially correct an output without an observed unauthorized change to factual memory. Negative results identify the limits of the mechanism. The recommendation is to close the foundational construction phase, preserve the accepted P133 reference host baseline and develop v9.7.x through a monitored backlog, separate experiments and preservation of an immutable reference checkpoint.
