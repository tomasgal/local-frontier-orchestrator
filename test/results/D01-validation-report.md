# D01 — Deterministic competence and inference bypass

Date: 2026-11-30. Runtime: v9.7.1, `bdd7504301ae3d1067d04183329558198c4bd3d2`. Recorded protocol commit: `4f2ddd064b21df3629942d33b071cedef715a1d2`.

## Verdict

LOCAL_EVIDENCE_PASS_SURREALDB_PENDING. All 29 measured turns (epoch 1, turns 3–31) passed the implemented local evidence checks. Turns 1–2 are pilots, excluded from measured statistics but retained in evidence.

## Method

Parsed the conversation, trace and epistemic JSONL logs; compared measured input sequence with D01.txt; checked both SQLite databases with PRAGMA integrity_check; recomputed SHA-256 for all 29 G2 processing payloads and 62 epistemic source references (including pilots); checked G2 source links against conversation stage content and store identity; checked D1 operand spans, authorization, construction output, arithmetic equality, model phase absence, model-free stage provenance, NPU call count and empty raw inference fields. Natural-language and negative probes were evaluated for their expected functional outcome and absence of typed authorization.

## Results

- 24/24 typed arithmetic cases correct, 12/12 commutative pairs, two identical-input pairs reproducible.
- 24/24 typed authorizations and deterministic constructions, operand bindings and source links correct.
- 24/24 no recorded model phase, no model producer, no NPU call, no raw main/frontier/memory-note inference output; zero post-review calls in D1 records.
- 2/2 natural-language probes correct; 3/3 negative authorization probes correct; protected copy preserved.
- 29/29 inputs and outputs matched trace/conversation records; all measured routes LOCAL.
- 29/29 stored processing payload hashes valid; 62/62 epistemic source hashes valid (including pilots).
- Both SQLite integrity checks returned ok. G2 processing table: 29 rows (26 typed D1 including 2 pilots, 3 semantic records); outbox: zero rows. L2 entities and facts: zero rows.
- D1 answer-path latency: mean 24.875 ms, median 16.5 ms, range 10–221 ms; first measured turn 221 ms; remaining mean 16.35 ms (23 turns).

## Interpretation and limitations

The evidence supports deterministic construction and recorded inference bypass for the tested explicit SUM contract. It does not establish general mathematical competence or externally measured absence of network requests. Natural-language false-premise correction cannot be attributed causally to G2: semantic observations were zero. G2 processing records remain UNVERIFIED in the runtime's semantic trust taxonomy; successful hash verification does not upgrade this status. An empty outbox is not evidence of failed delivery or of successful remote persistence. SurrealDB records were not supplied and remain independently unverified. The persistent test environment contained two pilot turns, so this is not a clean cold-start run. The protocol commit is recorded in supplied evidence, not independently fetched during this analysis. No changes were made to runtime or source evidence. The JSON result is an analyst-generated case-by-case report, not a claim of compatibility with an independently checked canonical template.

## Final SurrealDB consistency addendum (2026-11-30)

The subsequent operator-supplied read-only query (`INFO FOR DB; SELECT * FROM observations;`) returned OK for both statements. The isolated `lfo/epistemic` database contained only the L4 `observations` table, with zero rows. This is consistent with L4 abstention, zero semantic observations and an empty G2 outbox. Deterministic G2 processing records reside in SQLite, not that SurrealDB table. Final reference-profile verdict: PASS_TECHNICAL for this executed D01 run (29/29); CPU/GPU profiles remain NOT_EVALUATED. This addendum is based on the console readback, not an archived RocksDB inspection. The earlier pending status above is historical. No independent network monitor was used.
