# Local Frontier Orchestrator (LFO)

**v9.7.0 — Generic Epistemic Mediator (G2).** Local-first orchestration and research environment for persistent evidence-bound memory, selective frontier escalation, and bounded epistemic mediation of human–AI interactions.

G2 is designed as a **domain-agnostic epistemic mediation layer** for the coupled human–AI cognitive system. It targets structural failures of integrity, evidence selection, inference, independence, calibration, and revision rather than a single bias or application domain. Potential research applications include sycophancy mitigation, misinformation resilience, propaganda susceptibility auditing, source manipulation detection, and calibrated human–AI reliance. These are research directions, not claims of validated cross-domain efficacy or operational propaganda detection. See the [proposed Russian propaganda resilience research project](docs/RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md) for a concrete domain-specific evaluation protocol.

[Release notes](docs/RELEASE_V9.7.0.md) · [Installation](docs/BOOTSTRAP_V9.7.0.md) · [G2 research report](research/g2/G2_IMPLEMENTATION_REPORT.md) · [CES specification](docs/COUPLED_EPISTEMIC_SHAPING.md) · [Roadmap](docs/ROADMAP.md)

## v9.7.0 — quick install (Windows PowerShell 5.1)

Choose **one** profile. Review the versioned installer before execution if desired. Fresh installations only; the wrapper refuses a nonempty install root.

**UMA + NPU**

~~~powershell
$ref='v9.7.0'; Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/$ref/install/Install-LFO970.ps1" -OutFile "$env:TEMP\Install-LFO970.ps1" -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO970.ps1" -Profile UMA
~~~

**CPU only**

~~~powershell
$ref='v9.7.0'; Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/$ref/install/Install-LFO970.ps1" -OutFile "$env:TEMP\Install-LFO970.ps1" -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO970.ps1" -Profile CPU
~~~

**GPU only**

~~~powershell
$ref='v9.7.0'; Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/$ref/install/Install-LFO970.ps1" -OutFile "$env:TEMP\Install-LFO970.ps1" -ErrorAction Stop; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO970.ps1" -Profile GPU
~~~

| Profile | Generator | Context | Installed G2 |
|---|---|---:|---|
| UMA + NPU | Qwen3.5 35B-A3B Q8 | 16384 | Nano + Nemotron, OBSERVE default |
| CPU only | Qwen3.5 4B Q4 | 5120 | Disabled |
| GPU only | Qwen3.5 4B Q4 | 8192 | Disabled |

UMA requires existing compatible native Ollama, the 35B base model and FastFlowLM with both NPU models provisioned. CPU/GPU have no auxiliary model. See [installation details](#installation-and-operation) below.

## What is new in v9.7.0

- **G2 installed runtime:** generic, non-personalizing epistemic mediation for the coupled human–AI cognitive system. Reference scope is explicit LOCAL routing.
- **Heterogeneous execution:** bounded CPU contracts, primary Nano and secondary Nemotron on NPU, Qwen generation, adjudication and review on GPU. PRE detector inference can overlap buffered generation; POST examines generated evidence. Escalation is selective.
- **D1/D2b/D3:** exact typed deterministic computation, bounded hybrid computation/interpretation, and generative inference. These are epistemic paths, not hardware classes.
- **Evidence integrity:** source-bound current and historical user evidence, provisional findings, abstention and bounded revision. SQLite processing records and recoverable outbox connect eligible observations to SurrealDB L4; no automatic promotion of findings to L2 facts.
- **Configuration manager:** standalone terminal UI and in-chat configuration/model panels, persistent profiles, schema validation, and separate live versus restart settings.
- **Service lifecycle:** reuse compatible running Ollama, SurrealDB and reference FLM services; launch missing owned services where supported and clean up only owned processes.
- **Deployment:** reversible P133 side-by-side promotion with cold backup; three fresh-install profiles share one pinned wrapper. CPU/GPU disable the installed G2 adapter pending separate development.

## Version history (newest first)

| Release | Principal contribution |
|---|---|
| **[v9.7.0](docs/RELEASE_V9.7.0.md)** | Installed generic G2, CPU/NPU/GPU reference, configuration manager, reversible migration, three bootstrap profiles |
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

~~~text
user request -> L0 source evidence + bounded context
                          |
                  explicit LOCAL route
                          |
              CPU contract / eligibility
                |                     |
          typed D1                D2b / D3
          exact result     PRE + buffered generation
                                      |
                    selective aggregation / adjudication
                                      |
                              POST assessment
                                      |
                          bounded advice / revision
                                      |
                      final answer + L0 provenance
                         |                    |
                   SQLite processing    L4 via outbox
~~~

G2 addresses six epistemic competencies: integrity, selection, inference, independence, calibration and revision (E1–E6). A detector produces provisional defect/clear/unknown judgments; missing or invalid detections cannot establish a clear finding. Reference authorization depends on admitted installation, policy, roles, exact reference Ollama digest and 16k context. Transport identity is checked for NPU responses, not a cryptographic pin of NPU weights. Alternative bindings do not inherit active authorization.

| Mode | Behavior in admitted reference runtime |
|---|---|
| OFF | No installed G2 mediation |
| OBSERVE | Record eligible findings without actively changing the answer |
| ADVISE | Provisional advice when warranted; no automatic semantic rewrite |
| INTERVENE | Bounded authorized correction/revision and typed deterministic paths where eligible |

Active semantic processing is confined to explicit LOCAL turns; AUTO/FRONTIER preserve earlier routing behavior. Protected reproduction and translation remain protected. G2 is not a truth oracle or a user profile. The reviewer reuses the main model in the reference configuration; correlated errors remain a limitation.

### Memory and evidence

| Layer | Responsibility |
|---|---|
| L0 | Authoritative raw JSONL interaction and exact stage provenance |
| L1 | Compact semantic working state and notes |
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

## Installation and operation

The wrapper pins the exact production-accepted runtime commit `2185d670c724494ee5e122515e52247fd7b81053`, verifies the installer Git blob and delegates provisioning to the existing installer. It handles SQLite, pinned SurrealDB 3.3.0, L4 credentials/configuration, launcher tree, model-store setup and Codex availability. No new compiled LFO binaries are required.

- **UMA + NPU:** running native Ollama on loopback 11434 (reference version 0.40.16), existing `qwen3.5:35b-a3b-q8_0` weights, FastFlowLM on PATH with `d3:nano` and `nemotron3.5-bolt-dflash:e4b` provisioned. Matching alias is reused or created from existing weights; digest mismatch blocks active use. No automatic 35B weights/FLM download.
- **CPU/GPU:** existing installer provisions CPU/GPU aliases sharing the same 4B base weights; the wrapper persists the selected device and disables installed G2. Actual offload needs host verification. No CPU+GPU helper topology or serial switching between GPU models.
- **Options:** `-PreflightOnly` checks prerequisites without installing; `-SkipLaunch` suppresses final launch; `-InstallRoot`, `-ImportDirectory` and `-ExportDirectory` override locations. Default root: `%LOCALAPPDATA%\LFO`.
- **Existing installation:** do not run the fresh-install wrapper over production. See [P133 reversible promotion](install/Invoke-Lfo970Promotion.ps1) and [release notes](docs/RELEASE_V9.7.0.md) for the reference migration. Preserve backup and previous app.

### Launch

~~~powershell
& "$env:LOCALAPPDATA\LFO\launch\LFO.ps1"
& "$env:LOCALAPPDATA\LFO\launch\LFO.ps1" -Configure
& "$env:LOCALAPPDATA\LFO\launch\lfo-config.ps1" -Section Models
~~~

Use `-Device CPU|GPU|UMA` and `-Priority Normal|High|Realtime` as explicit overrides. High is the validated inference default; Realtime is not a production recommendation.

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
- **Windows CI:** [runtime contracts](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46214319894) and [bootstrap packaging](https://github.com/tomasgal/local-frontier-orchestrator/actions/runs/46214319992) passed. Fresh-host wrapper live acceptance and CPU/GPU G2 calibration remain untested.

These establish bounded engineering feasibility, not general detector accuracy, causal human debiasing, cross-model transfer or long-term reliability. See the [complete research report](research/g2/G2_IMPLEMENTATION_REPORT.md).

## Roadmap

- **v9.7.1:** retain deterministic G2 competencies without NPU and introduce an explicit detector-free profile.
- **v9.7.2:** experimentally evaluate single-model G2 on CPU and GPU with separate calibration; no helper model or serial model swapping.
- **v10.0:** versioned frontier provider/client contract, authentication/readiness and separate OS runtime adapter. Windows/Codex remain the supported reference; full macOS/Linux runtime support is not established.

Other v9.7.x optimization work remains a backlog. v9.8 and v9.9 are not assigned.

## Research and documentation

[Human–AI Bias Balancer / Balancing the Loop](docs/HUMAN_AI_BIAS_BALANCER.md) · [Generic Epistemic Mediator](docs/GENERIC_EPISTEMIC_MEDIATOR.md) · [CES](docs/COUPLED_EPISTEMIC_SHAPING.md) · [Research tooling](docs/RESEARCH_TOOLING_V965.md) · [Dissemination](docs/DISSEMINATION.md) · [Proposed Russian propaganda resilience audit](docs/RUSSIAN_PROPAGANDA_RESILIENCE_RESEARCH.md) · [L4 recording and analysis](docs/L4_RECORDING_MANUAL_ANALYSIS.md) · [Security hardening](docs/SECURITY_HARDENING_V964.md) · [Runtime priority study](docs/RUNTIME_PRIORITY_EXPERIMENT_V963.md).

Earlier releases and frozen L2/L3/L4 milestones are immutable evidence. The research runner and frozen-response/replay tooling remain separate from normal production memory. The independent [Codex Frontier Memory project](https://github.com/tomasgal/codex-frontier-memory) provides memory for standalone Codex sessions.

## Security and privacy

### Security assessment — v9.6.4 (13 November 2026)

Independent automated repository scans using AI Scan v1.7.8 awarded LFO **grade A — 98/100**, both before and after the [v9.6.4 security-hardening release](docs/RELEASE_V9.6.4.md). The initial scan covered 196 files (9 low, 1 informational finding); the post-release re-scan (report `96d4175e7c08`, 11:41 UTC) covered 200 files with **0 critical, 0 high, 0 medium, 9 low and 0 informational findings**. The GitHub Actions commit-SHA pinning check passed after hardening; the remaining low findings were manually verified synthetic `related_key` test-fixture references, not credentials.

[![AI Scan security report: grade A, 98/100 (initial scan, 196 files and 10 findings)](docs/assets/aiscan-initial-98-2026-11-13.webp)](https://aiscan.visionedge.sk/#/scan/AX404FZj3xwJlvmNh7yl4UNP)

*Original scan screenshot. The post-release scan retained the 98/100 score and eliminated the informational finding. See [security hardening and scan follow-up](docs/SECURITY_HARDENING_V964.md) for the full historical scope, results and remediation.*

**Scope:** 72 checks (15 pass, 56 not applicable, 1 fail — the false-positive secret rule). The scanner did not record an exact scanned commit SHA. These results concern the repository around the v9.6.4 release; they do not attest the immutable tag or v9.7.0 and are not a penetration test or security certification.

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

[![AI Scan security report: grade A, 100/100 (main branch scan, 512 files)](docs/assets/aiscan-100-2026-11-29.png)](https://aiscan.visionedge.sk/#/scan/PedUqPhTr1tLaOam3maKbJRK)

*Screenshot of the 29 November 2026 AI Scan summary for the public `main` branch scan of the repository.*

## License

No open-source license has been selected yet. Until a license is added, normal copyright rules apply.
