# Local Frontier Orchestrator (LFO)

**v9.7.2 release candidate | Local review across model families**

[Release and migration](docs/RELEASE-v9.7.2.md) | [Windows bootstrap](docs/BOOTSTRAP_V9.7.2.md) | [Development study](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md) | [Case studies](case-studies/README.md)

A remains the default. Control Token Isolation defaults to ON and blocks recognized markers. Native segment isolation is unavailable. Memory compaction retains pending work on invalid results. No NPU is required. Self-review and auxiliary review remain isolated DEV experiments. Neither met the full calibration criteria. The candidate has no published tag or installer pin yet.

## Published baseline v9.7.1

 Local-first orchestration and research environment for persistent evidence-bound memory, selective frontier escalation, and bounded epistemic mediation of human–AI interactions.

G2 is designed as a **domain-agnostic epistemic mediation layer** for the coupled human–AI cognitive system. It targets structural failures of integrity, evidence selection, inference, independence, calibration, and revision rather than a single bias or application domain. Potential research applications include sycophancy mitigation, misinformation resilience, propaganda susceptibility auditing, source manipulation detection, and calibrated human–AI reliance. These are research directions, not claims of validated cross-domain efficacy or operational propaganda detection. See the [proposed Russian propaganda resilience research project](docs/RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md) for a concrete domain-specific evaluation protocol.

[Release notes](docs/RELEASE-v9.7.1.md) · [Installation](docs/BOOTSTRAP_V9.7.1.md) · [G2 research report](research/g2/G2_IMPLEMENTATION_REPORT.md) · [CES specification](docs/COUPLED_EPISTEMIC_SHAPING.md) · [Roadmap](docs/ROADMAP.md)

## v9.7.1 — quick install (Windows PowerShell 5.1)

Choose one profile. Review the wrapper before execution. The wrapper is maintained on main and pins the immutable v9.7.1 runtime commit and installer blob; it refuses a nonempty install root unless explicitly launching a matching installation.

**UMA (optional NPU)**

~~~powershell
Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/main/install/Install-LFO971.ps1" -OutFile "$env:TEMP\Install-LFO971.ps1" -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO971.ps1" -Profile UMA
~~~

**CPU only**

~~~powershell
Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/main/install/Install-LFO971.ps1" -OutFile "$env:TEMP\Install-LFO971.ps1" -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO971.ps1" -Profile CPU
~~~

**GPU only**

~~~powershell
Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/main/install/Install-LFO971.ps1" -OutFile "$env:TEMP\Install-LFO971.ps1" -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO971.ps1" -Profile GPU
~~~

| Profile | Generator | Context | Installed G2 |
|---|---|---:|---|
| UMA | Qwen3.5 35B-A3B Q8 | 16384 | Deterministic, eligible hybrid, optional Nano + Nemotron |
| CPU | Qwen3.5 4B Q4 | 5120 | Deterministic; semantic NOT_EVALUATED |
| GPU | Qwen3.5 4B Q4 | 8192 | Deterministic; semantic NOT_EVALUATED |

Fresh UMA installation requires running compatible native Ollama and existing 35B weights. FastFlowLM and provisioned NPU models are optional for ordinary use, required for reference semantic mediation. CPU/GPU use one generator without auxiliary models. Existing v9.7.1 installations may use the same wrapper with `-LaunchExisting` to start without reinstalling.

## What is new in v9.7.1

- **Detector-free G2:** typed deterministic competencies on CPU/GPU and graceful NPU degradation on UMA; missing detection is NOT_EVALUATED, not CLEAR.
- **L1-M routing:** independent Complexity and ExternalNeed dimensions, shared PRE/POST routing and explicit decision/execution telemetry. PRE and POST default to OBSERVE; active modes are configurable.
- **Memory authority:** optional separated context authority and selective compression; baseline context and compression OFF remain defaults.
- **Runtime:** improved truthful persistence receipts, streaming and resilience to malformed outputs; no mandatory additional inference for ordinary detector-free turns.
- **Evidence:** preserve L0–L4 provenance, typed D1 and bounded D2b/D3 contracts. No automatic promotion of findings to L2 facts.
- **Configuration and deployment:** existing v9.7.0 user overrides remain compatible; release validation covers CPU/GPU/UMA on one reference host, not general hardware portability.

## Version history (newest first)

| Release | Principal contribution |
|---|---|
| **[v9.7.1](docs/RELEASE-v9.7.1.md)** | Detector-free G2, L1-M routing, memory authority and runtime stabilization |
| [v9.7.0](docs/RELEASE_V9.7.0.md) | Installed generic G2, CPU/NPU/GPU reference, configuration manager, reversible migration, three bootstrap profiles |
| [v9.6.8](docs/RELEASE_V9.6.8.md) | Runtime-owned epistemic provenance, forced LOCAL policy, separated annotations and progress |
| [v9.6.7](docs/RELEASE_V9.6.7.md) | Interactive streaming, routing and transport |
| [v9.6.6](docs/RELEASE_V9.6.6.md) | Windows UMA profile |
| [v9.6.5](docs/RELEASE_V9.6.5.md) | Mediator sweeps, frozen-response/replay and paired audit tooling |
| [v9.6.4](docs/RELEASE_V9.6.4.md) | Installer security and dependency integrity |
| [v9.6.3](docs/RELEASE_V9.6.3.md) | Controlled Windows runtime, unattended experiments, priority study |
| [v9.6.2](https://github.com/tomasgal/local-frontier-orchestrator/tree/v9.6.2) | Operational Windows L0–L4 bootstrap; Zenodo [10.5281/zenodo.23373391](https://doi.org/10.5281/zenodo.23373391) |
| v9.6.1 | Conservative L4 recording and manual analysis |
| v9.5 / v9.4 | Frozen L3 retrieval / L2 structured memory milestones |

Detailed historical implementation notes remain in versioned release documents and frozen research records, rather than in this entry page.

## Architecture and G2

GitHub renders this v9.7.1 overview directly from Mermaid. It intentionally shows the
stable architectural boundaries rather than every historical P-series research module.

```mermaid
flowchart TD
    U[User] --> L[LFO.ps1]
    L --> Q[QwenChat.ps1]

    Q <--> MR[L1-M metacognitive routing<br/>PRE / POST]
    Q -->|FRONTIER| C[Codex CLI / frontier]
    C -->|frontier result| Q

    Q -->|LOCAL| GE{G2 eligibility / mode}
    GE -->|ordinary or NOT_EVALUATED| O[Ollama / main Qwen]
    GE -->|eligible deterministic / semantic| G2[G2 epistemic mediation<br/>D1 / D2b / D3 + PRE/POST review]
    G2 -->|generator / reviewer when needed| O
    O -->|candidate answer| G2
    O -->|ordinary LOCAL answer| Q
    G2 -->|bounded result| Q

    Q -->|final turn + context| M[QwenMemory.ps1]
    M --> L0[(L0 JSONL<br/>raw evidence + stage provenance)]
    M --> L1[(L1 / L1-M<br/>working + routing state)]
    M --> L2[(L2 SQLite<br/>typed factual memory)]
    M --> L3[(L3 SQLite<br/>retrieval index)]

    M -.->|post-L0| P[G2 / L4 persistence]
    P --> GP[(G2 processing SQLite<br/>+ L4 outbox)]
    P --> ES[L4 EpistemicStore]
    GP -->|reported observations| ES
    ES --> S[(SurrealDB / L4)]
    Q -.->|explicit /analyze| A[L4 runtime / A1-A2 analytics]
    A --> ES
```

The two metacognitive mechanisms have different responsibilities. **L1-M** changes or
observes routing decisions using independent Complexity and ExternalNeed dimensions.
**G2** evaluates eligible explicit LOCAL interactions using detector-free deterministic
competencies and, on the admitted UMA reference profile, optional semantic PRE/POST
mediation. Missing semantic detection is `NOT_EVALUATED`, not evidence that a turn is
clear. G2 processing state remains separate from L2 factual memory.

The detailed source-level topology is maintained in
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md). The interactive repository-level map is
available in [GitDiagram](https://gitdiagram.com/tomasgal/local-frontier-orchestrator).

For architecture/diagram generators, the principal v9.7.1 edges are explicitly:

```text
User -> LFO.ps1
LFO.ps1 -> src/QwenChat.ps1

src/QwenChat.ps1 -> src/LfoMetacognitiveRouting.ps1
src/QwenChat.ps1 -> Ollama runtime
src/QwenChat.ps1 -> Codex CLI
Codex CLI -> src/QwenChat.ps1

src/QwenChat.ps1 -> src/LfoG2InstalledRuntime.ps1
src/QwenChat.ps1 -> src/LfoEpistemicController.ps1
src/QwenChat.ps1 -> src/LfoG2P123Runtime.ps1 [installed deterministic competencies]
src/QwenChat.ps1 -> src/LfoG2P128Runtime.ps1 [reference semantic path when ready]
src/LfoG2P128Runtime.ps1 -> FastFlowLM / optional NPU detectors

src/QwenChat.ps1 -> src/QwenMemory.ps1
src/QwenMemory.ps1 -> L0 JSONL
src/QwenMemory.ps1 -> L1 memory
src/QwenMemory.ps1 -> src/LfoMemoryStore.ps1
src/LfoMemoryStore.ps1 -> L2 SQLite
src/QwenMemory.ps1 -> src/LfoL3Runtime.ps1
src/QwenMemory.ps1 -> src/LfoL3Indexer.ps1
src/LfoL3Runtime.ps1 -> src/LfoL3Planner.ps1
src/LfoL3Runtime.ps1 -> src/LfoL3Store.ps1
src/LfoL3Indexer.ps1 -> src/LfoL3Store.ps1
src/LfoL3Store.ps1 -> L3 SQLite

src/QwenMemory.ps1 -> src/LfoL4Runtime.ps1 [optional post-L0 legacy L4 callback]
src/QwenMemory.ps1 -> src/LfoEpistemicController.ps1 [post-L0 G2 ledger callback]
src/LfoG2P120Runtime.ps1 -> src/LfoG2ProcessingStore.ps1
src/LfoG2ProcessingStore.ps1 -> src/LfoEpistemicStore.ps1 [L4 outbox]
src/LfoL4Runtime.ps1 -> src/LfoEpistemicStore.ps1
src/LfoEpistemicStore.ps1 -> SurrealDB
src/QwenChat.ps1 -> src/LfoL4Runtime.ps1 [/analyze]
src/LfoL4Runtime.ps1 -> src/LfoEpistemicObservatory.ps1 [/analyze]
src/LfoL4Runtime.ps1 -> src/LfoEpistemicInteractionAnalytics.ps1 [/analyze]
```

G2 addresses six epistemic competencies: integrity, selection, inference, independence, calibration and revision (E1–E6). A detector produces provisional defect/clear/unknown judgments; missing or invalid detections cannot establish a clear finding. Reference authorization depends on admitted installation, policy, roles, exact reference Ollama digest and 16k context. Transport identity is checked for NPU responses, not a cryptographic pin of NPU weights. Alternative bindings do not inherit active authorization.

| Mode | Behavior in admitted reference runtime |
|---|---|
| OFF | No installed G2 mediation |
| OBSERVE | Record eligible findings without actively changing the answer |
| ADVISE | Provisional advice when warranted; no automatic semantic rewrite |
| INTERVENE | Bounded authorized correction/revision and typed deterministic paths where eligible |

Active G2 semantic processing is confined to eligible explicit LOCAL turns. L1-M PRE/POST routing is a separate configurable mechanism; explicit LOCAL remains a hard boundary. Protected reproduction and translation remain protected. G2 is not a truth oracle or a user profile. The reviewer reuses the main model in the reference configuration; correlated errors remain a limitation.

### Memory and evidence

| Layer | Responsibility |
|---|---|
| L0 | Authoritative raw JSONL interaction and exact stage provenance |
| L1 / L1-M | Compact semantic working state, notes and bounded metacognitive routing evidence |
| L2 | Typed factual memory in SQLite with scoped write/read constraints |
| L3 | Reconstructible selective SQLite retrieval index |
| L4 | Provisional epistemic observations in SurrealDB, bounded explicit analytics |

G2 processing SQLite is distinct from factual memory. Source locators, hashes and outbox preserve the difference between processing decisions and factual claims. The legacy processing field `production_enabled=false` expresses semantic authorization, not whether the application is installed in production. `/analyze` performs bounded manual L4 analytics; `/clear` resets active conversation but does not erase historical data.

## Configuration manager

Open `/config` or `/epistemic` inside chat, `/model` for model selection, or the standalone `lfo-config.ps1`. Panels: Models, Inference, Routing, Epistemic, Memory, Hardware, Interface, Research, Services.

| Key | Action |
|---|---|
| Tab / arrows / Enter | Switch panels, navigate, edit |
| F1 | Context help |
| F2 | Save persistent settings |
| F4 | Nerd Font / ASCII |
| F5 | Manage profiles |
| F9 | Validate |
| F10 | Exit; apply live changes in chat |
| Esc | Discard unsaved edits |

Hardware, models and restart-marked settings require relaunch. Managed entries are informational.

| Configuration source | Responsibility |
|---|---|
| `config/install-state.json` (installation) | App/source identity, paths, services, profile and G2 admission |
| `config/QwenChat.install.local.psd1` (installation) | Resolved base chat/memory/L4 settings |
| `config/user-settings.json` (installation) | Schema-versioned user overrides, saved atomically |
| `config/G2Hybrid.config.psd1` (app) | Main/reviewer roles, primary FLM SystemOne, up to three configured FLM Chat secondary bindings, catalog |
| `config/EpistemicProfile.json`, `config/EpistemicRegistry.psd1` (app) | Baseline mode, axis/detector settings and registry |
| `config/p128-policy.json` (app) | Packaged semantic policy/calibration |

Main AUTO chooses the device profile unless explicitly overridden; reviewer MAIN reuses the generator. Primary binding is managed, secondary slots choose existing configured bindings or NONE. The catalog does not download models or authorize transferred calibration. Changing model roles may inhibit active semantic mediation.

Example persistent settings on reference UMA (prefer the UI):

~~~json
{
  "schemaVersion": 1,
  "settings": {
    "Runtime.Device": "UMA",
    "Epistemic.Mode": "OBSERVE",
    "Epistemic.InterventionPolicy": "STANDARD",
    "Session.Route": "LOCAL",
    "Session.Think": false
  }
}
~~~

## Published v9.7.1 installation and operation

The [v9.7.1 wrapper](install/Install-LFO971.ps1) pins runtime commit `bdd7504301ae3d1067d04183329558198c4bd3d2` and verifies the installer Git blob before provisioning. The historical v9.7.0 wrapper remains unchanged.

- **UMA:** running native Ollama on loopback 11434 for fresh installation (reference 0.40.16), existing 35B base model, optional FastFlowLM with Nano and Nemotron. No automatic 35B weights or FLM download. Existing reference alias is reused; mismatched alias identity is rejected by the fresh-install wrapper.
- **CPU/GPU:** shared 4B weights and separate CPU/GPU aliases; deterministic G2 admission, no semantic detector or auxiliary model.
- **Options:** `-PreflightOnly`, `-SkipLaunch`, `-InstallRoot`, `-ImportDirectory`, `-ExportDirectory`. Default root: `%LOCALAPPDATA%\LFO`.
- **Existing v9.7.1:** `-LaunchExisting` checks the pinned installation identity and starts the installed launcher in the foreground without provisioning or rewriting settings. It is not an upgrade from earlier releases. Preserve verified cold backups and previous application checkouts when migrating.

### Launch

~~~powershell
& "$env:LOCALAPPDATA\LFO\launch\LFO.ps1"
& "$env:LOCALAPPDATA\LFO\launch\LFO.ps1" -Configure
& "$env:LOCALAPPDATA\LFO\launch\lfo-config.ps1" -Section Models
~~~

Use `-Device CPU|GPU|UMA` and `-Priority Normal|High|Realtime` as explicit overrides. High is the validated inference default; Realtime is not a production recommendation.

Ordinary chat starts with L4 off. Project chat supports scoped context and explicit per-launch L4 activation. [G11 project context](docs/G11_M01.md)

FLM can run independently in a separate terminal:

~~~powershell
flm serve nemotron3.5-bolt-dflash:e4b --decision d3:nano --port 52625
~~~

Otherwise the reference launcher starts FLM on demand when needed and available. A TCP listener alone does not establish successful inference.

### Chat commands

| Command | Purpose |
|---|---|
| `/route local\|auto\|frontier` | Select routing |
| `/epistemic off\|observe\|advise\|intervene` | Select G2 mode |
| `/epistemic status` | Inspect controller |
| `/config`, `/model` | Configuration manager |
| `/think on\|off`, `/stream on\|off` | Inference and display |
| `/analyze` | Bounded L4 analytics |
| `/files`, `/import`, `/export`, `/export-log` | Local file and export workflow |
| `/clear`, `/exit` | Reset active conversation / exit |

In reference INTERVENE mode, `G2-CALC/1 SUM 41 16` returns 57 without calling the main model. Natural-language arithmetic is not automatically equivalent to a trusted typed contract.

## Validation and limitations

- **P128C:** 36/36 unit, 9/9 live, 9/9 gates. The 24-case HOLD3 synthetic comparison scored selective 22/24, always-GPU 20/24, Nano 16/24 (target labels, not full independent gold-vector accuracy).
- **P131/P131B:** initial paired experiment found no active correction or measured quality gain. P131B: 36 paired dialogues, 100 live turns, 50 answer pairs; blinded answer review found OFF 44/50 versus INTERVENE 47/50, three material improvements and no observed material regression, five revision attempts and four accepted revisions (one unnecessary). Review was not independent human annotation.
- **P132C:** 13/13 technical gates, 25/25 live turns.
- **P133:** reference installed smoke, cold backup, production switch and actual installed LOCAL/OBSERVE processing passed on 2026-11-29, as reported by operator console (`P133_PRODUCTION_PASS`). The receipt JSON was not independently inspected; fresh authenticated production L4 readback remains unconfirmed.
- **Windows CI:** [runtime contracts](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46214319894) and [bootstrap packaging](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46214319992) passed. These runs are historical v9.7.0 evidence.

- **v9.7.1 (P134–P145D):** CPU/GPU 22 cases each with targeted D1 telemetry retests; UMA with/without NPU 10 cases each, correct routing 20/20 and no runtime hard failures. P144B completed 125 cases; qualitative mismatches remain. v9.7.0 settings read/overlay and byte preservation passed. Cross-profile tests blocked real FRONTIER, and physical cross-host portability and fresh-install wrapper acceptance remain unverified. The first production startup is separate from deployment.

These establish bounded engineering feasibility, not general detector accuracy, causal human debiasing, cross-model transfer or long-term reliability. See the [complete research report](research/g2/G2_IMPLEMENTATION_REPORT.md).

## Roadmap

- **v9.7.2:** evaluate single-model and serial small/main-model G2 configurations without NPU, with separate calibration. One bounded [research evaluation contract milestone](docs/G11_RESEARCH_EVALUATION_CONTRACT.md) also hardens Human–AI study tooling: phenomenon/correctness/utility separation, study-detector adapter, trial-local A2-compatible harness, design-leakage audit and plateau/operating-region reporting.
- **v9.7.3:** epistemic arbitration and evaluation of longitudinal mediation from cumulative L4 observations (P2 successor). Accept both capabilities independently before integration, or definitively reject the longitudinal candidate. The historical P2 experiment remains frozen.
- **v10.0:** versioned frontier provider/client contract, authentication/readiness and separate OS runtime adapter. Windows/Codex remain the supported reference; full macOS/Linux runtime support is not established.

Other v9.7.x optimization work remains a backlog. v9.8 and v9.9 are not assigned.

## Research and documentation

**Companion corpus research:** [Semantic fidelity in neural–symbolic knowledge workflows — Shishuo qualitative case study](test/SHISHUO_QUALITATIVE_RESEARCH_REPORT.md) (5 December 2026). Exploratory evidence-linked extraction, audit, SurrealDB materialization, knowledge-graph analytics and LFO retrieval diagnostics; independent semantic and cross-book validation remain open. See also the [evaluation suite](test/README.md).

[Human–AI Bias Balancer / Balancing the Loop](docs/HUMAN_AI_BIAS_BALANCER.md) · [Generic Epistemic Mediator](docs/GENERIC_EPISTEMIC_MEDIATOR.md) · [CES](docs/COUPLED_EPISTEMIC_SHAPING.md) · [Research tooling](docs/RESEARCH_TOOLING_V965.md) · [Dissemination](docs/DISSEMINATION.md) · [Proposed Russian propaganda resilience audit](docs/RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md) · [L4 recording and analysis](docs/L4_RECORDING_MANUAL_ANALYSIS.md) · [Security hardening](docs/SECURITY_HARDENING_V964.md) · [Runtime priority study](docs/RUNTIME_PRIORITY_EXPERIMENT_V963.md).

Earlier releases and frozen L2/L3/L4 milestones are immutable evidence. The research runner and frozen-response/replay tooling remain separate from normal production memory. The independent [Codex Frontier Memory project](https://github.com/tomasgal/codex-frontier-memory) provides memory for standalone Codex sessions.

## Security and privacy

### Security assessment — main branch scan (29 November 2026)

An independent automated repository scan using **AI Scan v1.7.8** awarded LFO **grade A — 100/100** on **29 November 2026**.

**Scope note:** the scanner did **not** allow selecting the immutable `v9.7.0` tag directly, so this result reflects a scan of the public repository’s **default `main` branch** at scan time, not a version-attested scan of the exact release tag.

- **Score:** 100/100
- **Grade:** A
- **Scanner version:** v1.7.8
- **Files scanned:** 512
- **Findings:** 0 critical, 0 high, 0 medium, 9 low, 6 informational
- **Checks summary:** 15 passed, 56 not applicable, 1 failed
- **Scan ID:** `PedUqPhTr1tLaOam3maKbJRK`

The low-severity findings are test-fixture/example-file detections (`annotation-plan.json`) rather than live credentials. The informational findings include several GitHub Actions references pinned by version tag rather than full commit SHA. This automated result is useful as a repository-level signal, but it is **not** a penetration test, formal certification, or complete security evaluation of runtime behavior.

See the [AI Scan report](https://aiscan.visionedge.sk/#/scan/PedUqPhTr1tLaOam3maKbJRK) and the machine-readable [JSON report](https://aiscan.visionedge.sk/api/scans/PedUqPhTr1tLaOam3maKbJRK/report.json).

[![Illustrated AI Scan results: grade A, 100/100 (main branch scan, 512 files)](docs/assets/aiscan-100-2026-11-29.webp)](https://aiscan.visionedge.sk/#/scan/PedUqPhTr1tLaOam3maKbJRK)

*Project-generated visual summary based on the 29 November 2026 AI Scan result for the public `main` branch (not an original screenshot). Click the image to open the original report.*

Historical comparison: the repository received A / 98 out of 100 around the v9.6.4 security-hardening release (200 files in the follow-up scan). See [historical security hardening and scan follow-up](docs/SECURITY_HARDENING_V964.md).

### Operational security and privacy

Research logging retains raw interactions, traces and memory snapshots. Protect local data. LOCAL routing prevents ordinary frontier escalation; AUTO and FRONTIER can disclose included context to the external provider. Read-only sandboxing is not a privacy or redaction guarantee. Do not publish production logs, credentials or private paths. Review bootstrap source before executing; the wrapper pins the installer but does not attest every downstream binary or model.

## Acknowledgements

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The AMD University Program donated a Minisforum MS-S1 MAX (128 GB) used as the reference platform for the LFO v9.7.1 validation campaign. This acknowledgement concerns hardware support; the evaluation and its conclusions are the project's own.

## License

No open-source license has been selected yet. Until a license is added, normal copyright rules apply.
