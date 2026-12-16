# LFO v9.7.3 — Windows bootstrap and upgrade

Historical instructions for the immutable [v9.7.3 release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.3), published on 16 December 2026. For a current installation or upgrade, use the [v9.7.3.1 maintenance wrapper](RELEASE-v9.7.3.1.md), which fixes SurrealDB discovery while retaining the v9.7.3 runtime contract. Use Windows PowerShell 5.1. Close running LFO sessions and retain an independent backup of important data. Do not run an upgrade in a production installation just to test it.

## Version identity

- Runtime commit: `5318886949fdf2bdcc75ae8ba907a51aa8cb4fce`
- Base installer Git blob: `efe85957850f69e873c2a4b08aec4b35b7689f2a`
- The versioned wrapper checks the exact runtime commit and raw Git blob before executing the base installer. Historical wrappers and releases remain unchanged.

## Profiles

CPU/GPU provision the reference 4B model aliases; UMA requires compatible existing native Ollama (0.40.16 or later subject to local compatibility) and the existing Qwen3.5 35B Q8 reference base model. The wrapper does not download UMA weights. NPU is optional. Actual device placement and live runtime acceptance must be checked on the target machine. Experimental B/C and H0/H0-DIRECT are not enabled by the release wrapper.

Download and review the versioned wrapper, then run one profile:

```powershell
Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/v9.7.3/install/Install-LFO973.ps1" -OutFile "$env:TEMP\Install-LFO973.ps1" -ErrorAction Stop
if((Get-FileHash "$env:TEMP\Install-LFO973.ps1" -Algorithm SHA256).Hash -ine '246C1B34558C4C407AB5646CE82218765B05EDB3C3C93E0DDFB70B758D172F54'){throw 'Checksum mismatch'}
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\Install-LFO973.ps1" -Profile CPU -PreflightOnly
```

Use `GPU` or `UMA` instead of `CPU` as appropriate. Omit `-PreflightOnly` to install or upgrade. `-SkipLaunch` prepares an installation without launching chat. `-LaunchExisting` selects an already prepared, matching installation. For a managed legacy installation, the wrapper admits the documented v9.6.3, v9.7.1 and v9.7.2 runtime contracts (including v9.7.2.1 maintenance using the v9.7.2 contract); use the existing installed profile. Nonstandard bindings are rejected rather than silently moved. The wrapper snapshots application, configuration and data before mutation and attempts rollback on pre-commit failure. Treat an incomplete rollback as a recovery condition, not permission to start LFO.

## Configuration and credentials

Use `lfo -Configure` or `/config` in chat. CODEX remains the default provider. Selecting DEEPSEEK exposes the direct API profile; F6 (or `k` in text mode) manages the account-bound DPAPI key. F9 reports local readiness and does not make an API call. A missing/unreadable DeepSeek key does not prevent local use, and a readable key need not be re-entered. Do not move DPAPI files to another Windows account and expect them to decrypt. The user-settings JSON does not contain the key. Use authorized FRONTIER routing only; no automatic provider fallback is permitted. Flash native web status is provider-reported evidence, not independent verification. Pro has no accepted native web capability in this release. The turn-level lookup annotation is unchanged pending a later evidence-aware UI milestone.

See [release notes](RELEASE-v9.7.3.md) for the observed acceptance scope and [G12 research status](research/LFO_9.7.3_EPISTEMIC_MEDIATION.md) for empirical limitations. The historical citation archive is not a new DOI for v9.7.3.
