# Local Frontier Orchestrator (LFO)

**Candidate v9.7.4.4** · [Changes, profile commands and rollback](docs/RELEASE-v9.7.4.4.md). The published installation below remains pinned to v9.7.4.3 until release approval.

[Release notes and rollback](docs/RELEASE-v9.7.4.3.md) · [Optional offline knowledge](docs/OFFLINE-KNOWLEDGE-SETUP.md)

**Local-first AI orchestration and an open-source research platform for epistemic mediation, human–AI interaction, and evidence-grounded reasoning.**

[Latest immutable release: v9.7.4.3](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.4.3) · [Apache-2.0](LICENSE) · [Research programme](docs/research/README.md) · [Documentation](docs/README.md) · [Citation](CITATION.cff)

LFO runs language models locally through Ollama, maintains persistent, evidence-linked memory, and can selectively delegate tasks to a frontier AI provider. It is designed for sustained local assistance, document and corpus analysis, and experiments on the reliability of human–AI reasoning.

The project has two complementary purposes: a usable Windows AI environment and a reproducible research instrument. Production features and experimental interventions are explicitly distinguished.

## Quick start

**Reference platform:** Windows PowerShell 5.1 / .NET Framework. Choose one hardware profile:

| Profile | Intended use |
|---|---|
| CPU | Local inference without a dedicated GPU; reference 4B model |
| GPU | Discrete GPU with compatible Ollama; reference 4B model |
| UMA | Unified-memory systems; compatible native Ollama and an existing reference model store required; NPU optional |

Review [Install-LFO9743.ps1](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3/Install-LFO9743.ps1) before running it. Each command verifies the installer SHA-256. The verified installer checks the runtime ZIP against its pinned SHA-256 before extraction.

Use **64-bit Windows PowerShell 5.1**. From a 32-bit process, launch %SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe. Close LFO sessions and use the same device profile for upgrades. The installer accepts a fresh installation or a direct upgrade from either pinned source, v9.7.4.1 or v9.7.4.2. See the [migration sequence](docs/INSTALL-v9.7.4.md#migration-sequence) for earlier releases.

Manual acceptance on MS1 with `qwen3.5:4b` confirmed an executable Wikipedia plan, retained evidence, a factually correct synthesis and the updated CLI. See [acceptance and known limitations](docs/RELEASE-v9.7.4.3.md#acceptance-and-known-limitations) for the existing Stage A failure, coverage, source selection and latency.

### CPU bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid())); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3'; $w="$d\Install-LFO9743.ps1"; $z="$d\LFO-9.7.4.3.zip"; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9743.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.3.zip" -OutFile $z; if((Get-FileHash $w).Hash -ine '95271f73d6f947c4f8b7d389cd2987f0ffa15085dabd127553692a1f91bdc81d'){throw 'Installer SHA-256 mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile CPU -PublishedUtc 2026-12-28T17:17:57Z -DistributionCommit ed9347c765c87878be93473c9cd294fc5b4d6935; if($LASTEXITCODE){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

### GPU bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid())); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3'; $w="$d\Install-LFO9743.ps1"; $z="$d\LFO-9.7.4.3.zip"; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9743.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.3.zip" -OutFile $z; if((Get-FileHash $w).Hash -ine '95271f73d6f947c4f8b7d389cd2987f0ffa15085dabd127553692a1f91bdc81d'){throw 'Installer SHA-256 mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU -PublishedUtc 2026-12-28T17:17:57Z -DistributionCommit ed9347c765c87878be93473c9cd294fc5b4d6935; if($LASTEXITCODE){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

### UMA bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid())); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3'; $w="$d\Install-LFO9743.ps1"; $z="$d\LFO-9.7.4.3.zip"; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9743.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.3.zip" -OutFile $z; if((Get-FileHash $w).Hash -ine '95271f73d6f947c4f8b7d389cd2987f0ffa15085dabd127553692a1f91bdc81d'){throw 'Installer SHA-256 mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile UMA -PublishedUtc 2026-12-28T17:17:57Z -DistributionCommit ed9347c765c87878be93473c9cd294fc5b4d6935; if($LASTEXITCODE){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

[Privacy Advisor](docs/LFO_CONFIG_V97.md#privacy-advisor) ships OFF. It can mask parts of delegated prompts. Identifying details may survive and Codex can read accessible files. Use LOCAL for sensitive material.

Start LFO with `lfo` after installation. Use `/config` to configure the runtime, `/model` to select a model, and `/restart` to apply restart-required settings without clearing persistent memory.

[Getting started](docs/GETTING_STARTED.md) · [Pinned installation and upgrade details](docs/RELEASE-v9.7.4.3.md) · [Previous release](docs/RELEASE-v9.7.4.2.md)

## Capabilities

- **Local-first interaction:** local model execution and an explicit LOCAL routing boundary.
- **Selective frontier assistance:** Codex CLI by default; optional direct DeepSeek Flash/Pro; bounded escalation and local synthesis. Flash supports provider-reported native web lookup; Pro does not in this release. No automatic provider fallback.
- **Persistent memory:** raw interactions, working state, structured facts, selective retrieval and optional epistemic observations; scoped access and provenance.
- **Knowledge-grounded work:** read-only modular knowledge providers, bounded adaptive retrieval, project scopes, source-linked evidence and local document/corpus workflows.
- **Runtime control:** configurable model, context and generation budgets, hardware profiles and persistent settings.
- **Research instrumentation:** versioned experimental profiles, replay tooling, structured evaluations and separation of findings from factual memory.

The [v9.7.4.3 release note](docs/RELEASE-v9.7.4.3.md) explains the current changes. Actual model, hardware and backend compatibility constrain available features.

## Architecture

```mermaid
flowchart TD
    U["User"] --> L["LFO runtime"]
    L --> R["Routing policy"]
    R --> L
    L -->|LOCAL| O["Ollama / local model"]
    O --> L
    L -->|Authorized escalation| F["Codex / DeepSeek"]
    F -->|Result for local synthesis| L
    L --> K["Scoped knowledge providers"]
    K --> L
    L --> M["Persistent memory L0-L3"]
    M --> L
    L -.->|Eligible LOCAL turns| G["G2 mediation / research"]
    G -.-> E["Optional L4 observations"]
    L --> U
```

Conceptual overview, not a promise that every turn traverses every component. L1-M handles metacognitive routing; G2 handles bounded epistemic mediation. Research reviewers and arbitration candidates are not automatically enabled.

| Layer | Responsibility |
|---|---|
| L0 | Raw interaction and exact stage provenance |
| L1 / L1-M | Working state and bounded routing evidence |
| L2 | Typed factual memory in SQLite |
| L3 | Selective, reconstructible retrieval index |
| L4 | Optional provisional epistemic observations and bounded analytics in SurrealDB |

Missing semantic detection is NOT_EVALUATED, not CLEAR. L4 observations and G2 processing state do not automatically become L2 facts.

[Detailed architecture (v9.7.1 baseline)](docs/ARCHITECTURE.md) · [Knowledge provider and project-context extension](docs/G11_M01.md) · [Adaptive retrieval](docs/G11_M02_8.md) · [Memory and logging](docs/MEMORY_AND_LOGGING.md)

**Interactive repository graph:** [GitDiagram](https://gitdiagram.com/tomasgal/local-frontier-orchestrator) — external, cached architecture snapshot (generated 3 November 2026 when checked on 19 December 2026). It may omit later changes; use the Mermaid overview and versioned architecture documents above for the current design.

## Research programme

LFO studies whether an external mediation layer can improve epistemic behavior in human–AI systems while respecting evidence, uncertainty, decision authority and user control. Its research framework separates six competencies: structural integrity, evidence selection, inference, independence, calibration and revision.

Research directions include sycophancy and false-premise acceptance, warranted correction, evidence-grounded reasoning, misinformation resilience and calibrated human–AI reliance. These are research questions, not established product outcomes.

[Balancing the Loop](docs/HUMAN_AI_BIAS_BALANCER.md) · [Generic epistemic mediator](docs/GENERIC_EPISTEMIC_MEDIATOR.md) · [Coupled Epistemic Shaping (CES)](docs/COUPLED_EPISTEMIC_SHAPING.md) · [Research evaluation contract](docs/G11_RESEARCH_EVALUATION_CONTRACT.md)

### Selected research findings

| Study | Finding and boundary |
|---|---|
| G11 reviewer calibration | Qwen4 POST binding sensitivity rose from 41.7% to 66.7% and specificity from 91.7% to 100%; Gemma 31B sensitivity rose from 0% to 91.7% but specificity fell to 78.3%. No profile met the full calibration criteria. |
| G12 authorization | Synthetic replay reduced unauthorized acceptances from 8/16 to 0/16 and changes to adequate originals from 10/12 to 0/12; supported correction recall fell from 5/8 to 1/8. |
| G12 scoped history | Explicit source identity improved reconstruction from 30/54 to 51/54; SQLite with the same rules achieved the same observed result. No L4-specific advantage was established. |
| G12 context loss | Restoring authorized historical evidence improved the paired correctness/evidence score by 0.714 on seven evaluable trajectories; a SQLite/L0 comparator achieved the same gain. No general context-substitution equivalence was established. |
| Metalogicon external arbitration pilot | 20/25 unambiguous preferences selected the first position; autonomous adoption NO-GO, zero authorized changes. Exploratory external study, not a confirmatory LFO test. [Case-study report](docs/research/METALOGICON_CASE_STUDY_2026-12-23.md) |
| G12 H0-DIRECT | Two spontaneous small-model arithmetic errors were repaired in a narrow component panel without another model call; no replacements occurred in the integrated live pilot. |

These are developmental findings with bounded denominators, not independent confirmatory evidence. The latest [G12 research synthesis](docs/research/LFO_9.7.3_G12_RESEARCH_SYNTHESIS.md) and [G11 research report](docs/research/LFO_9.7.2_EPISTEMIC_MEDIATION.md) provide methods, negative results, provenance and limitations.

### Research and validation status

| Status | Meaning in this project |
|---|---|
| Production | Available in the ordinary supported runtime, subject to configuration and admission |
| Experimental | Isolated research capability, not a production recommendation |
| Technically validated | Passed specified engineering checks within the stated scope |
| Empirically validated | Evidence supports the stated effect within a specified study scope |
| HOLD / inconclusive | Evidence is insufficient for the proposed conclusion or promotion |
| Negative result | A tested candidate failed its defined criterion |

**Current boundary:** G11 and G12 technical integration are closed; G11 calibration closed negative, G12 confirmatory empirical efficacy remains HOLD. LEGACY remains the production default. B/C reviewer profiles, H0/H0-DIRECT and candidate consolidation are explicit DEV/research strategies. No independent confirmatory holdout establishes general debiasing efficacy.

Existing GPU and UMA upgrades preserved inspected historical L0 data, all 62 tested SQLite rows, 12/12 L2 retrieval aliases and the available L4 observation; L3 was not verified. These are bounded engineering observations, not proof of universal compatibility or long-term reliability.

[Feature-freeze evidence](docs/research/LFO_9.7.3_EPISTEMIC_MEDIATION.md) · [Research index and reproduction resources](docs/research/README.md)

## Practical applications and knowledge demonstrators

| Demonstrator | What it illustrates |
|---|---|
| Shishuo Xinyu | Human-directed AI-assisted Slovak translation (36 chapters, 1,130 anecdotes), structured knowledge extraction, source-linked retrieval and graph analytics. [Qualitative study](test/SHISHUO_QUALITATIVE_RESEARCH_REPORT.md) |
| Ikhwān al-Ṣafāʾ, Epistle 22 | AI-assisted Slovak commented translation and evidence-grounded inquiry across speaker attribution, argument and textual evidence. [Case studies](case-studies/README.md) |
| John of Salisbury, *Metalogicon* | Completed 250-page AI-assisted Slovak reading edition; source-bound translation review, negative local arbitration result, and reproducible graph import (19,675 nodes, 32,961 edges). [Research transfer and limits](docs/research/METALOGICON_CASE_STUDY_2026-12-23.md) |

These demonstrators are not independently validated philological editions or proof of autonomous translation quality. Full editions are excluded from software distribution pending [rights and provenance clearance](case-studies/RIGHTS.md).

## Reproducibility and citation

The research record preserves versioned protocols, frozen release tags, development evidence, matched comparisons and negative results. See [research and reproducibility resources](docs/research/README.md).

Use [CITATION.cff](CITATION.cff) for the archived software citation and report the exact release, model, configuration and source revision used in an experiment. The [Zenodo software DOI 10.5281/zenodo.23373391](https://doi.org/10.5281/zenodo.23373391) identifies **v9.6.2**, not v9.7.4.3. See [dissemination](docs/DISSEMINATION.md) for additional publications.

## Security and privacy

- LOCAL routing prevents ordinary frontier escalation; AUTO and FRONTIER can disclose included context to external providers. Read-only sandboxing is not a confidentiality or redaction guarantee.
- Raw interaction logs, traces and memory snapshots may contain sensitive data. Protect local storage; `/clear` resets active conversation, not historical data.
- The installer uses pinned source and integrity checks; these do not attest every downstream binary or model. Review the wrapper before execution.
- Preserve credential isolation, least privilege and full-SHA action pins. Do not publish production logs, credentials or private paths.

### Security assessment — main branch scan (29 November 2026)

AI Scan v1.7.8 reported **grade A — 100/100** (rounded from 99.53), 512 scanned files, 0 critical/high/medium findings, 9 low and 6 informational findings; 15 passed checks, 56 not applicable and 1 failed. Verdict: GO with conditions. This is a historical default-branch scan, not a release-attested scan, penetration test or security certification.

The nine low findings were triaged as fixture references, not live credentials. **Remediation verified 19 December 2026:** the six workflows identified by AIS-BLD-013 now use full commit-SHA checkout pins. This targeted source check is not a new scan or a complete workflow audit.

[AI Scan service](https://aiscan.visionedge.sk/) · [Detailed audit record](docs/security/ASSESSMENT-2026-11-29.md) · [Security guidance](SECURITY.md)

[![Illustrated AI Scan results: grade A, 100/100 (29 November 2026, main branch, 512 files)](docs/assets/aiscan-100-2026-11-29.webp)](docs/security/ASSESSMENT-2026-11-29.md)

*Project-generated visual summary of the historical scan, not an original screenshot. The external per-scan report and JSON are no longer available; the recorded results and scope are preserved in the audit record.*

## Roadmap

- v9.7.5 — systematic retrieval and generation validation.
- v9.7.6 — generalization of evidence-aware retrieval and orchestration.
- v10.0 — versioned frontier provider contract and OS runtime separation; full macOS/Linux support is not established.

These are planned scopes, not delivered features. See [roadmap](docs/ROADMAP.md).

## Documentation and version history

[Documentation index](docs/README.md) · [Version history / changelog](CHANGELOG.md) · [All releases](https://github.com/tomasgal/local-frontier-orchestrator/releases) · [Complete historical README snapshot](docs/archive/README-2026-12-19.md)

## Acknowledgements

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The AMD University Program donated a Minisforum MS-S1 MAX (128 GB) used as the reference platform for the LFO v9.7.1 validation campaign. This acknowledgement concerns hardware support; the evaluation and its conclusions are the project's own.

## License

Original LFO software and technical documentation are licensed under [Apache-2.0](LICENSE). See [licensing scope](LICENSING.md) and [third-party notices](THIRD_PARTY_NOTICES.md) for exclusions and separately licensed research materials.
