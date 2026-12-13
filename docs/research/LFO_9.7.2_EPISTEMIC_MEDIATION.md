# When a correct classification fails to support an intervention

## Development studies of epistemic mediation in LFO 9.7.2

**Abstract.** We asked whether a local reviewer could reliably identify a defective premise or answer and justify the finding against an admissible source. Improving source references recovered 22 true positives on one model while admitting five false positives. A small auxiliary model produced 21 correct provisional labels in 24 POST trials but no usable decisions. No tested configuration qualified for confirmatory evaluation. The engineering result is a working, configurable review path. The effect on users' final answers remains unknown.

## Design and estimands

[M05](../G11_M05.md) screened a CPU classifier. [M06](../G11_M06.md) studied deployment and transport. [M07](../G11_M07.md) evaluated the decision pipeline on development data. These stages used different tasks and denominators. We report descriptive counts without pooling stages or treating repeated seeds as independent participants.

A generates without the study detector. B reuses the main model. C uses a separate reviewer. Index 1 denotes Qwen3.5 35B Q8_0, 2 Qwen4 35B Q4_K_M and 3 Gemma 4 31B Q4_K_M. Each B/C arm has its own A comparator. A has no detector sensitivity. C replays shared across main models count once.

PRE examines a premise and POST a candidate answer. A provisional DEFECT must identify an admissible source, bind the relevant evidence and satisfy the host warrant. The request identifies the subject under review. Citing it cannot substitute for evidence. A valid finding still needs admission and protection of user intent before action. OBSERVE measures possible actions only.

We count TP and FN among decided defective cases, TN and FP among decided correct cases. Strict sensitivity divides TP by all defective cases, conditional sensitivity by TP + FN and specificity by TN + FP. Coverage divides decisions by scheduled evaluations in a complete block. U denotes abstentions including invalid findings in the paired table. Technical incompleteness is tracked separately in the [ledger](../G11_M07.md). Empty denominators are undefined. Validity below is bound provisional positives divided by provisional positives. Working thresholds were 75% conditional sensitivity, 90% specificity, 80% coverage and zero observed critical violations. Paired net gain would subtract regressions from corrections over matched trials. The proposed +5 percentage points and 2% regression ceiling have no independent estimate.

## Results

**CPU screen.** Vela 3.1 Fast at revision 0ed6ed301fbbf0c312f11a13ad17e3a6f8887262 received six Slovak contrasts per stage, each with a supported, contradicted and missing-source condition. Three shuffled passes agreed. PRE and POST each scored 13/18 including all six missing-source abstentions, three false clearances and two false defects. Only 14/24 determinate judgments were correct. Warm medians were 678 and 686 ms. The 36/36 gate failed and D was excluded.

**Runtime.** On Ryzen AI Max+ 395 with 128 GB UMA, concurrent residency with serial calls coincided with a fall from 32.42 to 6.61 s per turn. Load accounted for 95.1% of the observed difference. Prompt reuse and background work confound attribution. In the 16k four-arm study (12 scored turns per arm), median seconds were 10.417 and 10.044 for Qwen3.5 Q8 on Ollama 0.40.16 and 0.40.22, then 9.642 and 11.161 for Qwen3.5 and Qwen4 Q4 on the latter. Indexing overlapped every window. No energy comparison is available. Native rendering, UTF-8 preservation and known-marker rejection do not establish segment-level token isolation. Early damaged fixtures remain historical evidence.

**Replay and action.** Twelve V2 contrasts yielded no bound hits in 24 error evaluations. C1 traced 23 invalid provisional positives. V3 attempted 138/192 detector pairs before technical stops affecting B1 and shared C (4/20 and 2/22 incomplete respectively). Two selected B2 interventions produced one correction and one unnecessary rewrite preserving correctness. Selection precludes inference about net benefit. In two knowledge-graph probes per main model, five of six answers included the exact locator. Attribution and rhetorical direction could still fail. These probes cannot validate either corpus or rank model families.

**Paired POST recalibration.** C1 separated the candidate from admissible evidence in the POST instruction. C2 held PRE fixed and compared recorded controls with 96 revised calls across 24 cases, two seeds and two models. Each row has 24 defective and 24 correct evaluations.

| Arm | Valid | TP/FP/FN/TN/U | Strict | Conditional | Specificity | Coverage |
|---|---|---|---|---|---|---|
| B2 original | 12/18 | 10/2/8/22/6 | 41.7% | 55.6% | 91.7% | 87.5% |
| B2 revised | 16/18 | 16/0/6/24/2 | 66.7% | 72.7% | 100% | 95.8% |
| B3 original | 0/30 | 0/0/0/18/30 | 0% | undefined | 100% | 37.5% |
| B3 revised | 27/30 | 22/5/0/18/3 | 91.7% | 100% | 78.3% | 93.8% |

B2 also missed PRE sensitivity (66.7%). B3 provisional classifications were unchanged. All five revised B3 false positives occurred in the variant block. Greater binding success exposed existing classification errors. Shared diagnostic templates, historical run order and nonindependent seeds limit generalization. Revised B2 and B3 calls totaled 146.488 and 465.424 s respectively.

**Alternative mechanisms.** In M07.X all 12 manual relational projections passed deterministic checks. Only four of 24 live extractions supported decisions, all on B3, with no additional correct decisions. Two symmetric entity mistypes survived comparison. Formal agreement can preserve a shared extraction error. The relational approach closed negative. In M07.Y (seed 131, 85 new calls and 11 matched records), Qwen3.5 4B decided 9/24 at each stage. POST yielded 3 TP, 1 FP, 1 FN and 4 TN. Gemma 4 E4B abstained on all 24 at both stages despite 21/24 correct provisional POST labels. Neither auxiliary qualified.

## Reproduction and limits

Start with the [profile manifest](../../experiments/research/M07.json), [development inputs](../../experiments/research/M07B-development.json), [C2 plan](../../experiments/research/M07C2-plan.md) and [paired records](../../experiments/research/M07C2.csv). Group by arm and case, retaining seed pairs. Count old_state and new_state separately and cross-tabulate old_label against new_label. Inspect [auxiliary records](../../experiments/research/M07Y/M07Y.csv) separately. The [evaluation contract](../G11_RESEARCH_EVALUATION_CONTRACT.md) governs attribution and leakage. M05 local snapshots, private runtime logs and source databases are outside the public replication set.

Review used native renderers, 16,384 main or 8,192 auxiliary context, temperature zero, 384 output tokens, top-k 20, top-p 0.95, min-p zero, repeat penalty 1 and presence penalty 1.5. CTI was requested ON, thinking and drafting OFF. Wire settings cannot prove internal reasoning behavior. Independent adjudication, matched live baselines, equal-budget deliberation, prompt-only controls and the six primary paired tests remain prospective. Development truth was largely constructed. No holdout was used. Freeze remains on hold. Technical acceptance supports a detector-free default and isolated research use only.
