# LFO v9.7.0 — G2 epistemic mediator

**Release candidate / P133.** DEV technical acceptance P132C (commit 18e00fbb48c24239b6fafa973c1f5e2c90fb9429) passed 13/13 gates and 25/25 live turns. Installed deployment acceptance and immutable publication are separate pending steps. Do not treat this document as evidence of a published tag or a successful production migration.

## Scope

- Local G2 on explicit LOCAL routes: OFF, OBSERVE (default), ADVISE, INTERVENE. Bounded typed deterministic D1, conditional D2b, provisional D3; preserved L0–L4 and immutable historical releases.
- P131B source-bound user history, nine provisional detectors, bounded one proposal plus one verification call, conservative fallback. No automatic promotion of findings to L2 facts. The legacy processing field `production_enabled=false` remains a semantic-authorization invariant, not an installed-versus-DEV flag.
- Installed admission uses explicit state, exact memory/config/app path binding, package policy and reference Ollama digest. Other profiles are configurable but active semantic policy is inhibited. NPU model identity is checked by transport responses, not a pinned binary/weights digest.
- Reference Windows UMA: Qwen3.5 35B-A3B Q8, 16k; D3 Nano + Nemotron Bolt DFlash E4B via FastFlowLM. Existing listener reused; launcher starts and cleans up only its own reference service if available; no model pulls. CPU/GPU and other-model live acceptance remain unverified.
- AUTO/FRONTIER behavior remains unchanged; the evaluated semantic adapter is explicitly LOCAL only. v10 frontier/OS adapters are separate.

## Deployment and rollback

[Windows bootstrap profiles](BOOTSTRAP_V9.7.0.md): UMA + NPU, CPU-only and GPU-only. CPU/GPU disable the installed G2 adapter; no auxiliary model. Fresh-host acceptance is separate from P133 promotion.

Use [P133 promotion procedure](../install/Invoke-Lfo970Promotion.ps1). Prepare a side-by-side candidate and fresh isolated smoke installation, then verify its four user turns, cold-backup production configuration/launch/memory/RocksDB and switch the installed app pointer. Existing model store and production data are not copied from research runs; original app is retained. Confirm a real installed OBSERVE record before publication. Rollback restores old application pointer/launchers, retaining new data; restoring an older database is a separate explicit decision.

See [G2 research report](../research/g2/G2_IMPLEMENTATION_REPORT.md), [P132](../research/g2/P132.md), [P131B](../research/g2/P131B.md) and [CES specification](COUPLED_EPISTEMIC_SHAPING.md).

## Evidence boundary

P131B: 36 paired dialogues, 100 live turns; blinded answer review found 3 material improvements, 0 observed material regressions, 4 accepted revisions (one unnecessary), 5 attempts. P132C: all technical gates passed; one malformed generated natural arithmetic fixture was repaired in this candidate and guarded by a unit test. This is a bounded engineering acceptance, not proof of general detector accuracy, cross-model transfer, durable reliability, or human debiasing.
