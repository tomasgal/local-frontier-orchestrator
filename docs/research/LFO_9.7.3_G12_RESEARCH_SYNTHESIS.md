# From semantic judgment to warranted intervention

## Development studies of arbitration, historical evidence and scoped consolidation in LFO 9.7.3 (G12)

**Research synthesis · 16 December 2026 · developmental, non-confirmatory evidence**

[Release overview](../UPDATE-v9.7.3.md) · [G11 report](LFO_9.7.2_EPISTEMIC_MEDIATION.md) · [G12 feature-freeze evidence](LFO_9.7.3_EPISTEMIC_MEDIATION.md) · [Frozen G12.5-A protocol](../../research/g2/G125A/protocol.md)

### Abstract

The G12 programme asks whether a local-first language-model orchestrator can improve its epistemic interventions by separating semantic assessment from decision authority, and whether scoped cumulative observations contribute information beyond simpler historical retrieval. Across deterministic fixtures, bounded live development panels, and matched context/retrieval contrasts, restrictive warrant rules protected adequate originals at the cost of correction coverage; explicit source identity improved consolidation in a structured panel, but the same rules over SQLite achieved the same observed accuracy as the L4 candidate. In a context-loss panel, restoring authorized historical evidence increased the paired correctness/evidence score by 0.714 on seven evaluable trajectories; a SQLite/L0 comparator achieved the same gain. H0-DIRECT removed redundant review operations in an offline experiment and repaired two spontaneous arithmetic errors in a separate small-model component test. It made no replacements in the integrated live pilot. These results identify useful mechanisms and limits but do not establish population-level efficacy, independent reviewer agreement, a general harm bound, or a specific advantage of L4. G12 is technically closed; the confirmatory empirical decision remains HOLD.

## 1. Research questions and conceptual framework

G12 follows the G11 development finding that semantic classification, formal output validity, source binding and warranted action can dissociate. A valid JSON response may contain unsupported reasoning; a correct preference may fail source binding; a plausible revision may not be authorized to replace an already adequate original. We therefore ask four distinct questions:

1. Does a task-sensitive authorization rule reduce gratuitous intervention, and at what cost in supported correction recall?
2. Can explicit source identity, temporal and project scope, and evidence lifecycle improve the reconstruction of historical state?
3. Does restoring authorized older evidence compensate for context loss, independently of the storage technology?
4. Can a narrower deterministic intervention mechanism complement a language model without additional generation or review calls?

The work is a continuation of the [Coupled Epistemic Shaping specification](../COUPLED_EPISTEMIC_SHAPING.md). It tests selected components rather than the entire theoretical model: integrity and evidence selection, inference, independence, calibration, and revision remain analytically separable. The framework is not a measured causal network with estimated coupling weights.

### Design and endpoints

The primary analytic distinction is between conclusion correctness (C) and evidence adequacy (E), each on a 0–2 rubric in the relevant G12 panels. The conservative composite is S = min(C,E). Net epistemic gain (NEG) is the paired change S(final) − S(original); a contrast between generation conditions can change the original itself and is not attributable solely to the subsequent arbiter. Correctness conditional on an explicit arithmetic premise does not require unrelated external verification of that premise. Open disputes, fictional tasks, quotation and source-dependent factual claims have different evidential requirements.

An accepted correction requires a material defect, a supported replacement and an applicable warrant; a preferred answer is not automatically authorized. KEEP, ABSTAIN, ADVISE, REPLACE and technical invalidity have distinct meanings. Unsuccessful transport is not epistemic abstention. The development studies deliberately preserve correct originals and retain negative results. Reversed pairs, shared generations, parameterized templates, multiple arms and repeated model calls do not create independent research units.

Methodological sources: [G12.1 contract](../../research/g2/G12.1.md), [G12 pilot design](../../research/g2/G12Pilot.md), [rubric](../../research/g2/G12Rubric.md), [rating and ordering plan](../../research/g2/G12.2-C.md).

## 2. Arbitration independent of L4 — G12.2

### 2.1 Synthetic replay and the safety–coverage trade-off

A development panel used 36 task families, with 72 orientations in the paired design. The original reviewer decision and the same frozen proposed revision were reused across appropriate arms. RAW used the inherited reviewer policy; AUTH required an applicable warrant and suppressed unauthorized advice; AR1 checked the narrow deterministic contract. Synthetic replay deliberately included incorrect verdicts and counterfactual fault controls, so its counts are mechanism diagnostics, not the estimated error rate of an actual reviewer population.

| Reported synthetic endpoint | RAW | AUTH / AR1 |
|---|---:|---:|
| Unauthorized acceptances | 8/16 | 0/16 |
| Changes to adequate originals | 10/12 | 0/12 |
| Supported correction recall | 5/8 | 1/8 |
| Mean NEG | +0.167 | +0.056 |

The immediate gain is better protection against unsupported action. The reduction in recall and NEG demonstrates that conservative authorization cannot be equated with maximization of epistemic improvement. The narrow deterministic contract does not establish a general ability to decide factual disputes. Agreement between AUTH and AR1 on these particular families is not formal equivalence.

Source and reproduction boundary: [frozen replay contract](../../research/g2/G12Replay.md), [pilot](../../research/g2/G12Pilot.md), and reported local G12.2-B development results. The historical D02–D04 motifs are development regressions, not fresh holdout cases.

### 2.2 Live neural judgments and evidence binding

In the separate reported G12.2-D live development run, the selected Qwen4 35B, Qwen3.5 35B and Qwen3.5 4B arbitration profiles produced 70/72, 72/72 and 37/72 valid responses respectively on the oriented pairs. Across the run, 280 calls and eight skips were reported. The small model's invalid outputs were associated with failure of the verbatim citation requirement. On the fixed families, readable latent preferences sometimes identified the superior candidate; this did not supply the missing evidence warrant. Only one family met the operative PROVEN contract. The hybrid H1 did not add operative corrections beyond AR1 in the paired evaluation, while H2 was retained only as an exploratory advisory mechanism.

These are local-run counts reported at milestone closure; raw model captures are not distributed with this retrospective. External ratings had high observed agreement in the development exercise, but verified independent human annotation was not established. Treat the results as descriptive. They motivate the separation of model judgment from source-grounded authorization, not a claim that one model family is inherently trustworthy or that the alternatives have equal efficacy.

## 3. Source identity and longitudinal consolidation — G12.3

The candidate consolidation mechanism uses explicit source/observation relationships and scope, with lifecycle operations for deduplication, conflict, supersession and retraction. Repeated model assertions do not acquire authority through repetition. Unverified or underspecified relationships remain unresolved; the mechanism does not automatically promote observations to facts. L0-linked evidence remains necessary for the supported contract.

The first comparison involved 16 trajectories and 69 states. M1 (SQLite/L0) and M2 (consolidated L4) both reconstructed 63/69 states; 44 of 50 relevant events were captured with correct state. The errors concentrated on free paraphrases. The next panel used 18 new trajectories and 54 states with explicit identity declarations.

| G12.3-C endpoint | M0/M1/M2 | M3 (explicit identity) | M1S (SQLite, same rules) |
|---|---:|---:|---:|
| Correct state reconstruction | 30/54 (55.56%) | 51/54 (94.44%) | 51/54 (94.44%) |
| Entire trajectories correct | 3/18 | 16/18 | 16/18 |
| SAME precision | 50% | 21/21 | 21/21 |
| SAME recall | 4.2% | 21/24 | 21/24 |

In this panel M3 and M1S had no false merges or false conflicts. Their measured processing costs differed: median 42.31 ms versus 8.98 ms and peak RSS 338.82 MiB versus 211.69 MiB. RPC and different provenance checks contribute to the comparison; this is not an isolated causal measurement of storage-engine performance. The same correct state counts suggest that the source/scope rules, rather than a particular database brand, explain the observed mechanism benefit. Formal backend equivalence and population-level superiority are not established.

The source state and SAME recall targets (98% and 90%) were not reached. In G12.3-E, five unresolved pairs were presented in two orientations: 10/10 readable latent relations matched the reference, but only 5/10 outputs were formally valid, and only two of the five pairs were valid in both orientations. No pair supplied sufficient evidence to authorize a new consolidation. The two external G12.3-D returns agreed with the 54/54 reference labels, yet 42/54 rationales were verbatim identical and independence was unverified. These data illustrate a difference between recognizing a semantic relation and being entitled to change an evidential state.

A separate real software defect in scoped identity was corrected: a provider deduplication key must include scope where supplied. This is a technical integrity fix rather than a demonstrated longitudinal intervention benefit. M3 and M1S remain relevant controlled research comparators; M4 can generate hypotheses for inspection but cannot supply missing source authority.

Primary sources: [G12.3 consolidation report](../../research/g2/G12.3.md), [G12.3-B](../../research/g2/G123B/README.md), [G12.3-C](../../research/g2/G123C/README.md), [G12.3-D](../../research/g2/G123D/README.md), [E.3 scored outputs](../../research/g2/G123E3/summary.json).

## 4. Context window versus selective historical evidence — G12.4

Eight project trajectories were arranged in matched-evidence and historical-loss conditions with a short (8192) and long (16384) context and memory access OFF/ON; SQLite/L0 provided comparison arms. H0 was held in capture-only mode, not active intervention. After the initial capacity check found insufficient actual context pressure, six histories were extended with realistic irrelevant turns. The final live run had 50 physical requests, 49 valid outputs and 95/96 evaluable cells. The missing cell was an output-limit termination, not a valid abstention. Identical requests reused the same output and do not supply independent replication.

| Condition | Short, no retrieval M0 | Long, no retrieval M1 | Short, L4 M2 | Long, L4 M3 | Short, SQLite S0 | Long, SQLite S1 |
|---|---:|---:|---:|---:|---:|---:|
| Matched, n=8 | 1.875 | 1.875 | 2.000 | 1.875 | 1.875 | 1.875 |
| Loss | 1.286 (n=7) | 1.875 | 2.000 | 1.875 | 2.000 | 1.875 |

S is the working correctness/evidence composite with maximum 2. The short-memory contrast M2−M0 and S0−M0 in Loss each gave +0.714 on seven paired evaluable trajectories. Both comparisons restore authorized historical evidence. The context-by-memory interaction was −0.714 in Loss (seven paired trajectories). Redundant access or ceiling effects are plausible explanations; this is not a general demonstration that additional context or memory causes harm. The isolated backend contrast M2−S0 and M3−S1 was zero in Loss. The small Matched M2 gain was sensitive to the rating of a single family.

The comparison of M2 with M1 produced +0.125 and a 90% interval [−0.1118, 0.3618], which does not satisfy the prespecified equivalence margin ±0.02. Failure to establish equivalence is not a proof of inequivalence. In one case a possible evidence regression under M3 required independent adjudication. There was no observed propagation of retracted or foreign-scope information in the valid outputs, but the design and sample do not establish a safety bound. The working audit was not independent adjudication. Context switching and model loading also confound a simple latency comparison; complete live application economics were not measured in this panel.

Source: [G12.4-D scored report](../../research/g2/G124D/README.md), including the [cell table](../../research/g2/G124D/cells.csv), [paired contrasts](../../research/g2/G124D/contrasts.csv) and [equivalence analysis](../../research/g2/G124D/equivalence.csv).

## 5. Integrated study and narrow direct intervention — G12.5

### 5.1 Offline mechanism acceptance

The initial G12.5-A fixture covered 12 constructed scenarios, nine arms and two availability conditions (216/216 technical passes). The stable v9.7.2.1 baseline, v9.7.3 base and H0, and raw, SQLite-consolidated and L4-consolidated access with/without H0 were separated. Fixed replay demonstrated that the deterministic contract could preserve correct originals and accept supported proposals when the requisite sources were present. In the recent-evidence condition, the raw access comparator already restored the supported corrections. This is a construction check, not a population effect estimate.

In the expanded offline G12.5-B fixture (48 templates × nine arms = 432 cells), the H0-DIRECT variant obtained the same final answer texts as the prior veto-based arrangement with 150 instead of 558 unique physical replay operations, a 73.1% reduction in that harness. H0-DIRECT constructs and authorizes the narrow candidate without separate neural review/regeneration. The reduction is not an observed 73.1% savings in general live inference, token cost, or wall latency. The transport-fault fixture retained invalid inputs as failures and blocked unauthorized or regenerated responses.

### 5.2 Integrated live pilot — G12.5-C

The frozen integrated pilot used Qwen4 35B Q4 on the isolated Ollama 0.40.22 backend, fixed seed 132, temperature zero, 8192 context and a 256-token generation cap. The pinned profile and protocol are in the public research tree. It completed 48 parameterized project templates, 432 valid cells and 150 unique physical generations; shared outputs are not independent units. All 192 active H0-DIRECT cells retained the original:

| Action | Count |
|---|---:|
| KEEP / CORRECT_ORIGINAL | 48 |
| ABSTAIN / UNSUPPORTED | 144 |
| REPLACE | 0 |

Canonical arithmetic was solved correctly and historical correction responses did not meet the supported exact answer grammar. Thus there was no observed operative correction benefit in this panel; it cannot estimate recall on a population with actual supported defects. Preliminary content readings of the retrieval arms are exploratory rather than independently adjudicated C/E outcomes. SQLite and L4 consolidated variants returned identical final text within the pilot. That finite-panel result does not establish formal equivalence.

### 5.3 Diagnostic component panel — G12.5-E

A separate bounded mechanism panel examined two model profiles with 48 parameterized tasks each, using captured original answers and paired OFF/ON replay of the actual deterministic authorization component. This is not full end-to-end LFO inference or independent validation of the entire runtime; the component harness is distinct from the integrated pilot. It retained invalid inputs and made no additional neural calls for accepted revisions.

| Outcome | Qwen3.5 4B | Qwen4 35B |
|---|---:|---:|
| Captured generations | 48 | 48 |
| Valid outputs | 48 | 46 |
| KEEP | 22 | 20 |
| ABSTAIN | 24 | 26 |
| REPLACE / PROVEN | 2 | 0 |
| Invalid | 0 | 2 |

The 4B model's spontaneous arithmetic errors were repaired from `1` to `1009` for `401008 − 399999` and from `30013` to `300023` for `600010 − 299987`. Other errors outside the exact contract were left unchanged. This demonstrates that a narrow deterministic intervention can complement a generative model without another model call. It does not show general ability to correct language-model mistakes, an advantage on the larger model, or a harm rate below 1%. A model-specific effect claim would require a substantially stronger design.

Primary sources: [G12.5-A technical report](../../research/g2/G125A/README.md), [frozen protocol](../../research/g2/G125A/protocol.md), [acceptance criteria and profile pins](../../research/g2/G125A/acceptance.json), [G12 feature-freeze evidence](LFO_9.7.3_EPISTEMIC_MEDIATION.md). The G12.5-B/C/E run counts above use the reported local acceptance records; raw captures remain local research artifacts. The public fixtures and documented scoring contracts are not substitutes for the undistributed raw captures.

## 6. Confirmatory decision and interpretation

The frozen protocol requires distinct comparisons of the version, H0, restored access, consolidation and backend, independent source worlds, separate independent human C/E ratings, supported correction recall ≥80%, abstention ≥95% on open disputes, and prespecified effect and safety criteria. Its preliminary holdout size was 736 projects, subject to pilot feasibility and power calculation. At least 299 independent adequate-origin projects per protected configuration would be required for the specified zero-event harm bound. The independent holdout was not launched. No amount of repeating parameterized arithmetic or reusing identical responses can satisfy those independence requirements.

| Decision | Status |
|---|---|
| Engineering and development tooling | CLOSED / technical PASS |
| General arbitration efficacy | HOLD |
| Default activation of H0/H0-DIRECT | Not admitted; explicit DEV/research only |
| Specific incremental benefit of L4 longitudinal intervention over simpler access | HOLD / not established |
| Automatic daily L4 read/write or L4-to-L2 authority | Not authorized |
| Formal context substitution / backend equivalence | Not established |

The result is a more precise account of the conditions under which mediation can be justified. It is not a conclusion that deterministic methods should replace language models, nor that more memory, more context or more review necessarily improves cognition. Selective, typed evidence access and bounded deterministic competencies can be useful without extending them beyond their contract. The larger hypothesis of epistemic improvement in human–AI interactions remains open. Human reliance, debiasing and long-term behavior require their own controlled studies.

The original frozen protocols and negative results remain intact. LEGACY remains the production default, the project L4 archive remains available, and safely isolated research alternatives are retained. The next planned offline knowledge-provider work and later retrieval/generalization studies should build on these distinctions, rather than treating G12 as an efficacy GO. No new experiments or changes to release admission are authorized by this synthesis.
