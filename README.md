# Local Frontier Orchestrator (LFO)

**License:** [Apache-2.0](LICENSE) for original LFO software and technical documentation. Research materials and third-party content have separate [licensing and provenance rules](LICENSING.md).

**v9.7.3 — Configurable frontier providers, inference budgets and epistemic arbitration research**

[What's new since 9.7.2](docs/UPDATE-v9.7.3.md) · [Pinned installation (9.7.3.1)](docs/RELEASE-v9.7.3.1.md) · [G12 research synthesis](docs/research/LFO_9.7.3_G12_RESEARCH_SYNTHESIS.md) · [Release notes](docs/RELEASE-v9.7.3.md)

- **Provider choice and local autonomy.** CODEX remains the default; optional direct DeepSeek Flash/Pro uses an account-bound DPAPI credential and explicit reasoning/output settings. Flash supports native web, Pro does not in this release. Frontier outputs return to local synthesis; no automatic fallback or independent-verification claim.
- **Inference control.** Context length and generation limits are user-configurable, subject to actual model, backend and hardware admission. Active model identity, nonfatal credential readiness and real bootstrap download progress improve operational transparency.
- **Evidence-aware arbitration research.** The synthetic development replay eliminated unauthorized acceptances (8/16 to 0/16) at the cost of recall (5/8 to 1/8). H0-DIRECT repaired two spontaneous small-model arithmetic errors in a narrow component panel without another model call; the integrated live pilot made no replacements.
- **Scoped historical evidence research.** Explicit source identity improved state reconstruction from 30/54 to 51/54; SQLite with the same rules achieved the same observed result. Restoring authorized historical evidence in a short window helped under context loss; no specific L4 advantage or general context-substitution equivalence was established.
- **Production continuity.** Existing GPU and UMA upgrades preserved the inspected historical L0 data, all 62 tested SQLite rows, 12/12 L2 retrieval aliases, and the available L4 observation. L3 was not verified. Installer-only maintenance fixes multi-account SurrealDB discovery without weakening ACLs.

**G12 technical closure, empirical HOLD.** These studies are developmental, not independent confirmatory evidence. H0/H0-DIRECT, experimental reviewer profiles and candidate scoped consolidation remain explicit DEV/research strategies; LEGACY remains the production default. [Feature-freeze evidence and limitations](docs/research/LFO_9.7.3_EPISTEMIC_MEDIATION.md).

**Maintenance v9.7.3.1:** use the [latest immutable release v9.7.3.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.3.1) and [version-pinned bootstrap instructions](docs/RELEASE-v9.7.3.1.md) for CPU/GPU/UMA. This installer-only maintenance fixes SurrealDB discovery under multiple Windows accounts; the chat runtime remains v9.7.3. The original [v9.7.3 release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.3) remains immutable.

## Inherited v9.7.2 functionality

**v9.7.2 — Local-first AI orchestration, knowledge-grounded reasoning and epistemic mediation**

LFO combines local language models, selective frontier escalation, persistent evidence-bound memory and modular knowledge sources in a single research and working environment. Version 9.7.2 extends the system beyond conversational memory to **project-scoped, evidence-grounded work with structured knowledge corpora**, while preserving explicit control over what stays local and what may be sent to a frontier model.

[Previous immutable release v9.7.2.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2.1) · [Original v9.7.2](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2) · [Installation](docs/BOOTSTRAP_V9.7.2.md) · [Migration and release notes](docs/RELEASE-v9.7.2.md) · [Research report](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md) · [Case studies](case-studies/README.md)

## What is new in v9.7.2

- **Modular knowledge integration.** Trusted, read-only knowledge providers expose typed queries and attributable evidence through a common host contract. Source passages, user assertions, memory facts, model claims and computed results retain distinct roles. See [project context and provider architecture](docs/G11_M01.md) and [adaptive retrieval](docs/G11_M02_8.md).
- **Bounded adaptive retrieval (ARL).** The model can iteratively plan knowledge operations against an authorized corpus, accumulate admitted evidence, and stop on completion, repetition, lack of progress or resource limits. Evidence locators and retrieval decisions are preserved. [Retrieval design and limits](docs/G11_M02_8.md).
- **Project-scoped memory and privacy.** OPEN, SCOPED and EVIDENCE_ONLY context policies let users control historical context and source grounding. Ordinary chat uses L0–L3; L4 observations are explicitly enabled for a project. Knowledge-project turns stay LOCAL. [Context policies](docs/G11_M01.md).
- **Document and corpus workflows.** Nested import/export paths, bounded batch processing and context-budget admission support sustained work with long texts and structured sources. [Transfer and context admission](docs/G11_M03.md).
- **Hardware- and model-flexible research architecture.** CPU, GPU and UMA profiles do not require NPU hardware for ordinary operation. Same-model and auxiliary-model review can be studied separately from generation using Qwen and Gemma configurations. Control Token Isolation defaults to ON for recognized markers; native segment isolation is not established. Working-memory compaction retains pending work on invalid results. [Runtime study](docs/G11_M06.md).
- **Reproducible human–AI research.** Versioned evaluation contracts, explicit experimental profiles, frozen-response replay, matched records and separate measures of classification, evidence binding, abstention and intervention support comparative research. [Evaluation contract](docs/G11_RESEARCH_EVALUATION_CONTRACT.md).

## Practical applications and knowledge demonstrators

LFO is intended for sustained local assistance, evidence-linked inquiry, document and corpus analysis, and experimental studies of human–AI interaction. Its provider architecture is designed to accommodate additional knowledge domains without hardwiring each corpus into the chat runtime.

| Demonstrator | What it illustrates |
|---|---|
| **Shishuo Xinyu** — *Nové rozprávania zo sveta* | Human-directed AI-assisted Slovak translation (36 chapters, 1,130 anecdotes; 437-page PDF), structured knowledge extraction, source-linked retrieval and graph analytics. [Qualitative research report](test/SHISHUO_QUALITATIVE_RESEARCH_REPORT.md) · [Case study](case-studies/README.md#shishuo-xinyu) |
| **Ikhwān al-Ṣafāʾ** — *Spor zvierat s človekom pred kráľom džinov* | AI-assisted Slovak commented translation of Epistle 22 (220-page illustrated PDF) and knowledge-grounded inquiry across speaker attribution, argument and textual evidence. [Case study](case-studies/README.md) |

These are practical demonstrators of human-directed translation, corpus processing and evidence retrieval, not independently validated philological editions or proof of autonomous translation quality. Complete PDF and Markdown editions are held outside the software distribution pending [rights and provenance clearance](case-studies/RIGHTS.md).

## Research results — G11

The central research question was whether local reviewers can identify defective premises or answers, bind their findings to admissible evidence and support warranted interventions across model families. The results distinguish **engineering feasibility from epistemic efficacy**.

| Study | Principal finding |
|---|---|
| [M05 — CPU classifier screening](docs/G11_M05.md) | Vela scored 14/24 determinate judgments correctly; architecture D did not meet its feasibility gate. |
| [M06 — Deployment and runtime](docs/G11_M06.md) | Concurrent residency with serial calls coincided with a reduction from 32.42 to 6.61 seconds per turn in one UMA test; loading dominated the difference, with confounding factors acknowledged. |
| [M07 — Evidence binding and reviewer calibration](docs/G11_M07.md) | On Qwen4, revised POST binding improved strict sensitivity from 41.7% to 66.7% and specificity from 91.7% to 100%; on Gemma 31B, strict sensitivity rose from 0% to 91.7% while specificity fell to 78.3%. Better source binding did not eliminate classification errors. |
| [M07.X/Y — Relational and auxiliary review](docs/G11_M07.md) | The relational probe yielded no additional correct decisions. Gemma E4B produced 21/24 correct provisional POST labels but no usable decisions under the evidence contract. Neither tested auxiliary qualified. |

**Read the research:** [*When a correct classification fails to support an intervention — Development studies of epistemic mediation in LFO 9.7.2*](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md). Includes methods, denominators, limitations and links to the [profile manifest](experiments/research/M07.json), [development data](experiments/research/M07B-development.json), [paired POST records](experiments/research/M07C2.csv) and [auxiliary records](experiments/research/M07Y/M07Y.csv).

Architecture A (without the experimental study detector) remains the default. B (same-model review) and C (auxiliary review) remain isolated DEV experiments: no tested profile met the full calibration criteria, and no independent holdout or confirmatory live efficacy trial was performed. The engineering release passed integrated offline regression, cross-host offline acceptance, isolated UMA installation, configuration migration and backup/restore/rollback checks. This is not a claim of universal model compatibility or validated debiasing.

G2 addresses structural integrity, evidence selection, inference, independence, calibration and revision. Potential applications include sycophancy mitigation, misinformation resilience, source manipulation analysis and calibrated human–AI reliance; these remain research directions. See the [CES specification](docs/COUPLED_EPISTEMIC_SHAPING.md), [earlier G2 report](research/g2/G2_IMPLEMENTATION_REPORT.md) and [domain-specific propaganda resilience protocol](docs/RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md).

## Additional model compatibility — Qwen3.5 4B Q6_K (15 December 2026)

The v9.7.2.1 runtime successfully loaded and used an independently distributed Unsloth Qwen3.5 4B Q6_K GGUF via Ollama 0.34.4 on an RTX 2060 (6 GB VRAM), with a 16,384-token context, 100% GPU residency and no LFO source modifications. Model selection through the existing configuration manager and `/restart` worked. This is additional technical evidence of LFO's model-flexible architecture, not a claim of unrestricted compatibility or validated epistemic efficacy.

A paired exploratory pilot (12 prompts per configuration, both at 16K) measured mean generation rates of 78.61 tok/s for Q4_K_M and 63.72 tok/s for Q6_K, with preliminary qualitative scores of 18/24 and 17/24, respectively. A five-prompt Q6_K LFO follow-up showed mixed quality changes and fewer generated tokens; uncontrolled differences preclude causal attribution. Both configurations exhibited false-premise acceptance or defective continuation in some tasks. Q4_K_M at 22,528 tokens remains the recommended operational reference for this host. See the [compatibility and pilot report](docs/research/QWEN35_4B_Q4_Q6_PILOT_2026-12-15.md) for methods, measurements, limitations and observations.

## v9.7.2.1 - quick install or upgrade (Windows PowerShell 5.1)

Historical instructions for users who deliberately require v9.7.2.1. For a current installation use the [v9.7.3.1 pinned bootstrap](docs/RELEASE-v9.7.3.1.md).

**Maintenance release published:** v9.7.2.1 includes local Ollama discovery, supported in-place upgrades, command registration, Windows PowerShell module-path compatibility and the model-neutral console with `/restart`. The operator confirmed GPU and UMA startup and live restart. The internal runtime contract remains v9.7.2. Close chat sessions before updating; keep a consistent backup. For an already installed v9.7.2 use the [small maintenance updater](docs/BOOTSTRAP_V9.7.2.md#maintenance-candidate). The complete final-wrapper migration matrix and historical-memory readback remain separately unverified.

Review the version-pinned wrapper before execution. Choose one profile.

**UMA**

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO972.ps1'; Invoke-WebRequest -UseBasicParsing 'https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.2.1/Install-LFO972.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ne '0d16b8a2ff75490b945057ac6099a92995af64472787eae272b854ded678ba28'){throw 'Checksum mismatch'}; powershell.exe -NoProfile -ExecutionPolicy Bypass -File $w -Profile UMA; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

**CPU**

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO972.ps1'; Invoke-WebRequest -UseBasicParsing 'https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.2.1/Install-LFO972.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ne '0d16b8a2ff75490b945057ac6099a92995af64472787eae272b854ded678ba28'){throw 'Checksum mismatch'}; powershell.exe -NoProfile -ExecutionPolicy Bypass -File $w -Profile CPU; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

**GPU**

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO972.ps1'; Invoke-WebRequest -UseBasicParsing 'https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.2.1/Install-LFO972.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ne '0d16b8a2ff75490b945057ac6099a92995af64472787eae272b854ded678ba28'){throw 'Checksum mismatch'}; powershell.exe -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

NPU is optional. UMA requires compatible native Ollama and existing reference model weights. Architecture A remains the default. B/C remain experimental.

[Research report](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md) | [Case studies](case-studies/README.md)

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
| **[v9.7.3.1](docs/RELEASE-v9.7.3.1.md)** | Bootstrap maintenance: account-safe SurrealDB discovery; runtime contract remains v9.7.3 |
| **[v9.7.3](docs/RELEASE-v9.7.3.md)** | Configurable frontier providers and inference budgets; isolated G12 experimental arbitration and consolidation; credential and bootstrap usability |
| **[v9.7.2.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2.1)** | Maintenance: restart, model-neutral console, in-place upgrade and Windows compatibility |
| **[v9.7.2](docs/RELEASE-v9.7.2.md)** | Modular knowledge providers, bounded adaptive retrieval, project scopes, model-independent review research and cross-host technical acceptance |
| [v9.7.1](docs/RELEASE-v9.7.1.md) | Detector-free G2, L1-M routing, memory authority and runtime stabilization |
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

## Architecture and G2 — inherited baseline

The following v9.7.1 diagram illustrates the inherited runtime and memory architecture; the v9.7.2 provider, project-context and adaptive-retrieval extensions are described above. GitHub renders the overview directly from Mermaid. It intentionally shows the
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

## Historical v9.7.1 installation and operation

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
| `/config`, `/model` | Configuration manager; select G2.Main and press F2 to save model changes for the next launch |
| `/restart` | Since v9.7.2.1: restart chat and reload saved settings without clearing persistent memory |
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

- **v9.7.2 (released):** modular knowledge integration, scoped evidence, adaptive retrieval, model-independent review research and technical acceptance. Calibration closed negative; confirmatory efficacy remains unestablished. [Research report](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md).
- **v9.7.3:** epistemic arbitration and evaluation of longitudinal mediation from cumulative L4 observations (P2 successor). Accept both capabilities independently before integration, or definitively reject the longitudinal candidate. The historical P2 experiment remains frozen.
- **v10.0:** versioned frontier provider/client contract, authentication/readiness and separate OS runtime adapter. Windows/Codex remain the supported reference; full macOS/Linux runtime support is not established.

Other v9.7.x optimization work remains a backlog. v9.8 and v9.9 are not assigned.

## Research and documentation

**Current v9.7.2 study:** [Epistemic mediation research report](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md) · [Evaluation contract](docs/G11_RESEARCH_EVALUATION_CONTRACT.md) · [Knowledge demonstrators](case-studies/README.md) · [Release and migration](docs/RELEASE-v9.7.2.md).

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

The low-severity findings are test-fixture/example-file detections (`annotation-plan.json`) rather than live credentials. At scan time, the informational findings included GitHub Actions references pinned by version tag rather than full commit SHA. **Remediation verified on 19 December 2026:** all six workflows identified by AIS-BLD-013 (`g2-p122a`, `g2-p122b`, `g2-p123`, `g2-p128`, `g2-p131`, `g2-p132`) now reference `actions/checkout` by full commit SHA. This is a targeted source check, not a new scan or a complete workflow audit. This automated result is useful as a repository-level signal, but it is **not** a penetration test, formal certification, or complete security evaluation of runtime behavior.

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

Original LFO software and technical documentation are licensed under [Apache-2.0](LICENSE). See [licensing scope](LICENSING.md) and [third-party notices](THIRD_PARTY_NOTICES.md) for exclusions and separately licensed research materials.
