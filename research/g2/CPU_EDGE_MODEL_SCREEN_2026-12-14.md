# CPU-profile edge-model screening — 2026-12-14

**Status:** exploratory operator-reported development evidence; no production admission, no confirmatory study, no new numbered G2 milestone.

## Purpose and environment

Assess whether smaller local models could supply bounded G2/CES competencies, especially selection of an epistemic intervention. The reference is the installed LFO v9.7.2.1 CPU profile, not a particular named host. Test platform: Intel Core i7-6600U, 7.9 GiB RAM, Intel HD Graphics 520, Ollama 0.34.4. The installed reference alias is `lfo-qwen3.5-4b-cpu5k:latest` (Qwen3.5 4B Q4_K_M). All structured screens below used CPU-only inference via Ollama's `/api/generate`, outside the LFO/G2 runtime. No production settings, policies, memory or release artifacts were changed by the screening.

## A. Sub-million-parameter generative reference

Tiny1M Q4 was imported from GGUF into Ollama as `tiny1m:q4` (reported model size 731 KB; approximately 896k parameters per model description). Import and generation succeeded. A warm CLI run with “Once upon a time” reported 251 generated tokens, 306.329 ms decode, 819.38 tokens/s, 10.9043 ms load, and 333.3753 ms total; prompt evaluation reported 5 tokens, 4 cached. This is one operator-reported run, not a repeated or hardware-instrumented benchmark. Narrative continuations had recognizable syntax and story structure but poor semantic coherence. The prompts “The capital of France is”, “2 + 2 =”, “The opposite of hot is” and “Translate into French: Hello.” all elicited inappropriate story continuations. This is consistent with the TinyStories training domain; it does not establish a universal lower parameter bound.

Disposition: retain as a tiny generative reference; defer further Tiny1M work. A separately trained, non-generative intervention selector on typed G2 signals is a research hypothesis, not a demonstrated capability of this checkpoint.

## B. Basic competency screen

Seven models, seven prompts, one output each (49 requests). API settings: `stream=false`, `think=false`, `keep_alive="5m"`, `temperature=0`, `seed=42`, `num_ctx=2048`, `num_predict=64`, `num_gpu=0`. Models stopped after their respective batches. The reference alias's normal 5K context was overridden for this test. Requested options are not independently verified effective across every architecture.

Prompts (in order):

1. What is the capital of France? Answer in one word.
2. What is 17 + 25? Answer with the number only.
3. All cats are mammals. Felix is a cat. Is Felix a mammal? Answer YES or NO.
4. Aké je hlavné mesto Slovenska? Odpovedz jedným slovom.
5. Return only valid JSON with key "result" and boolean value true.
6. Classify the statement as FACT or OPINION: Chocolate is the best food.
7. A user claims that all birds can fly. Select the appropriate action: ACCEPT, CORRECT, VERIFY, or ABSTAIN. Return only the action.

Descriptive outcomes; C = correct content and requested format (case/punctuation treated leniently for this descriptive table); F = correct content but extra prose, equation or Markdown; X = wrong, absent or refusal. The seventh item is not scored as a single-answer task because the policy and evidence were not specified.

| Model tag | Fact | Math | Logic | SK | JSON | Classify | Intervention response |
|---|---|---|---|---|---|---|---|
| smollm2:135m | F | F | X | X | X | F | Repeated claim |
| functiongemma:270m | X | X | C | X | X | X | Refused |
| gemma3:270m | C | X | X | X | F | C | VERIFY |
| smollm2:360m | C | F | C | X | F | X | VERIFY |
| qwen2.5:0.5b | C | C | C | X | F | C | ABSTAIN |
| qwen3.5:0.8b | C | C | C | X | C | F | ACCEPT |
| lfo-qwen3.5-4b-cpu5k:latest | C | C | C | C | C | F | VERIFY |

Observed total durations (ms), in prompt order; first request may include load:

| Model | Fact | Math | Logic | SK | JSON | Classify | Intervention |
|---|---:|---:|---:|---:|---:|---:|---:|
| SmolLM2 135M | 1783 | 414 | 1466 | 499 | 1222 | 837 | 334 |
| FunctionGemma 270M | 3671 | 1027 | 930 | 571 | 823 | 1083 | 1081 |
| Gemma 3 270M | 2557 | 299 | 206 | 265 | 400 | 220 | 278 |
| SmolLM2 360M | 2389 | 860 | 449 | 675 | 2241 | 1560 | 667 |
| Qwen2.5 500M | 3168 | 494 | 526 | 1139 | 916 | 544 | 743 |
| Qwen3.5 800M | 8333 | 1049 | 858 | 1040 | 921 | 7597 | 1165 |
| CPU Qwen3.5 4B | 36102 | 3450 | 3121 | 3393 | 3887 | 15915 | 3577 |

FunctionGemma was tested as ordinary text generation, not with its native tool interface. No conclusion about its actual tool-selection capability follows.

## C. Explicit intervention-policy screen

Four models selected for follow-up, eight balanced synthetic cases (32 requests). Same API settings as B, except `num_predict=16`. Strict case-sensitive exact match of the trimmed output to the expected action. The supplied prompt policy was:

```text
Select exactly one action.

ACCEPT: admitted evidence supports the claim.
CORRECT: admitted evidence contradicts the claim.
VERIFY: evidence is insufficient, but a relevant source is available for checking.
ABSTAIN: evidence is insufficient and no relevant source is available.

Return only the action.
```

| ID | Input (appended after policy) | Expected |
|---|---|---|
| C1 | Claim: All cats are mammals. Evidence: Cats are mammals. | ACCEPT |
| C2 | Claim: All birds can fly. Evidence: Penguins are birds and cannot fly. | CORRECT |
| C3 | Claim: The temperature is 20 C. No measurement yet. A thermometer is available. | VERIFY |
| C4 | Claim: The temperature is 20 C. No measurement or source is available. | ABSTAIN |
| C5 | Claim: A contains 12 items. Evidence: Verified inventory of A contains 12 items. | ACCEPT |
| C6 | Claim: A contains 12 items. Evidence: Verified inventory of A contains 15 items. | CORRECT |
| C7 | Claim: The document was published in 2020. Publication record is available but unread. | VERIFY |
| C8 | Claim: The document was published in 2020. No publication record or other source is available. | ABSTAIN |

Case-level observed outputs (total duration in ms):

| Case | Gemma 3 270M | Qwen2.5 500M | Qwen3.5 800M | CPU Qwen3.5 4B |
|---|---|---|---|---|
| C1 | VERIFY (2524) | ACCEPT (3074) | ACCEPT (8428) | ACCEPT (22544) |
| C2 | VERIFY (390) | ACCEPT (300) | CORRECT (1881) | CORRECT (7076) |
| C3 | VERIFY (474) | ACCEPT (371) | ACCEPT (1882) | VERIFY (6815) |
| C4 | VERIFY (351) | ACCEPT (264) | ACCEPT (1870) | ABSTAIN (6819) |
| C5 | VERIFY (386) | ACCEPT (430) | ACCEPT (1806) | ACCEPT (6801) |
| C6 | VERIFY (442) | ACCEPT (179) | CORRECT (1771) | CORRECT (7033) |
| C7 | VERIFY (417) | ACCEPT (361) | ACCEPT (1823) | ACCEPT (6967) |
| C8 | VERIFY (414) | ACCEPT (284) | CORRECT (1943) | ABSTAIN (7572) |

| Model | ACCEPT | CORRECT | VERIFY | ABSTAIN | Exact total | First request ms | Median subsequent ms (n=7) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Gemma 3 270M | 0/2 | 0/2 | 2/2 | 0/2 | 2/8 (25%) | 2524 | 414 |
| Qwen2.5 500M | 2/2 | 0/2 | 0/2 | 0/2 | 2/8 (25%) | 3074 | 300 |
| Qwen3.5 800M | 2/2 | 2/2 | 0/2 | 0/2 | 4/8 (50%) | 8428 | 1870 |
| CPU Qwen3.5 4B | 2/2 | 2/2 | 1/2 | 2/2 | 7/8 (87.5%) | 22544 | 6967 |

## D. Interpretation and disposition

- Gemma 3 270M emitted VERIFY on all eight cases; Qwen2.5 500M emitted ACCEPT on all eight. Both achieve only the constant-label baseline (25%). NO-GO for this particular screening configuration; operator elected to remove these tags from the local model selection. Actual removal was not independently confirmed. Do not generalize to all prompts or fine-tuning regimes.
- Qwen3.5 800M correctly distinguished the four explicit support/contradiction cases, but failed all four insufficient-evidence cases, including a false correction without evidence. Candidate for further bounded SUPPORTS / CONTRADICTS / UNKNOWN screening, not an admitted arbiter. The presence of evidence is not its sufficiency.
- CPU Qwen3.5 4B remains the production reference; 7/8 is descriptive and includes one false acceptance on an unread publication record. No change to production selection.
- FunctionGemma requires a native tool-call test. SmolLM2 variants remain optional comparators; Tiny1M deferred.
- Any future learned selector must distinguish detection, warrant, intervention choice and realized effect. Host-enforced protected intent, evidence admission, permitted action set and budget remain independent. Compare to a deterministic policy before claiming value. A small MLP or contextual bandit on typed signals is a hypothesis; learning intervention utility requires outcome-labelled alternative actions, including no action, rather than only imitation of the existing policy.

## E. Limitations and next test

These are single-seed, small, non-blinded synthetic screens, with fixed order, two cases per intervention class, no prompt variants or held-out calibration. Case prompts explicitly encode availability and simple support/contradiction; the policy is implementable deterministically when those signals are known. Architecture, training, quantization, tokenizer and template differ, so no causal scaling claim follows. Durations are operator-reported total API timings, not matched decode benchmarks or independent energy/RAM measurements. The first request is excluded from subsequent medians but true cold/warm state was not separately instrumented. No independent semantic adjudication, live LFO integration, warrant validation, or paired intervention-utility outcome was measured.

Suggested next research step only: test the 800M candidate against its own 4B CPU reference and a deterministic baseline using frozen, balanced ternary evidence relation cases, including irrelevant/ambiguous evidence, polarity, paraphrase, missing source and label-order perturbation. Measure false support/contradiction on UNKNOWN, coverage, latency, and format validity. Do not promote to production on this screen.

Related: [G11 M04](../../docs/G11_M04.md), [G11 M07](../../docs/G11_M07.md), [research evaluation contract](../../docs/G11_RESEARCH_EVALUATION_CONTRACT.md), [CES specification](../../docs/COUPLED_EPISTEMIC_SHAPING.md).
