# LFO v9.7.0 — G2 epistemic mediator

**P133 production acceptance: PASS (operator console, 2026-11-29).** Exact accepted runtime `2185d670c724494ee5e122515e52247fd7b81053`; P132C 13/13 technical gates, 25/25 live turns. Reference installed smoke, cold backup, pointer promotion and production LOCAL/OBSERVE confirmation succeeded (`P133_PRODUCTION_PASS`). Receipt JSON not independently inspected; fresh authenticated production L4 readback remains unconfirmed. Packaging and documentation are separate from accepted runtime code.

## Scope

- Local G2 on explicit LOCAL routes: OFF, OBSERVE (default), ADVISE, INTERVENE. Bounded typed deterministic D1, conditional D2b, provisional D3; preserved L0–L4 and immutable historical releases.
- P131B source-bound user history, nine provisional detectors, bounded one proposal plus one verification call, conservative fallback. No automatic promotion of findings to L2 facts. The legacy processing field `production_enabled=false` remains a semantic-authorization invariant, not an installed-versus-DEV flag.
- Installed admission uses explicit state, exact memory/config/app path binding, package policy and reference Ollama digest. Other profiles are configurable but active semantic policy is inhibited. NPU model identity is checked by transport responses, not a pinned binary/weights digest.
- Reference Windows UMA: Qwen3.5 35B-A3B Q8, 16k; D3 Nano + Nemotron Bolt DFlash E4B via FastFlowLM. Existing listener reused; launcher starts and cleans up only its own reference service if available; no model pulls. CPU/GPU and other-model live acceptance remain unverified; their fresh-install wrappers disable the installed G2 adapter.
- AUTO/FRONTIER behavior remains unchanged; the evaluated semantic adapter is explicitly LOCAL only. v10 frontier/OS adapters are separate.

## Deployment and rollback

[Windows bootstrap profiles](BOOTSTRAP_V9.7.0.md): UMA + NPU, CPU-only and GPU-only. CPU/GPU disable the installed G2 adapter; no auxiliary model. Fresh-host acceptance is separate from P133 promotion.

Use [P133 promotion procedure](../install/Invoke-Lfo970Promotion.ps1). Prepare a side-by-side candidate and fresh isolated smoke installation, then verify its four user turns, cold-backup production configuration/launch/memory/RocksDB and switch the installed app pointer. Existing model store and production data are not copied from research runs; original app is retained. The real installed OBSERVE record was confirmed by the promotion script before publication. Rollback restores old application pointer/launchers, retaining new data; restoring an older database is a separate explicit decision.

See [G2 research report](../research/g2/G2_IMPLEMENTATION_REPORT.md), [P132](../research/g2/P132.md), [P131B](../research/g2/P131B.md) and [CES specification](COUPLED_EPISTEMIC_SHAPING.md).

## Evidence boundary

P131B: 36 paired dialogues, 100 live turns; blinded answer review found 3 material improvements, 0 observed material regressions, 4 accepted revisions (one unnecessary), 5 attempts. P132C: all technical gates passed; one malformed generated natural arithmetic fixture was repaired in this candidate and guarded by a unit test. This is a bounded engineering acceptance, not proof of general detector accuracy, cross-model transfer, durable reliability, or human debiasing.

## Packaging and configuration

The [README](../README.md) explains the G2 paths, configuration manager, model roles, persistent settings and service lifecycle. Three fresh-install profiles share one pinned wrapper; CPU and GPU are single-generator baseline LFO, not transferred G2. [Runtime CI](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46214319894) and [bootstrap CI](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46214319992) passed. No runtime source was modified after P133. v9.7.1 detector-free deterministic profile and v9.7.2 single-model CPU/GPU calibration are planned, not part of this release.
