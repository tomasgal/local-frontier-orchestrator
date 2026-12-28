# LFO v9.7.4.3

[Immutable release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.4.3) published at 2026-12-28T17:17:57Z from [commit ed9347c765c87878be93473c9cd294fc5b4d6935](https://github.com/tomasgal/local-frontier-orchestrator/commit/ed9347c765c87878be93473c9cd294fc5b4d6935).

The Wikipedia planner now sends the article title and requested attributes once. LFO derives the coverage pairs locally. The final evidence filter recognizes regular English plurals such as `engines` when the passage contains `engine`. Retaining a candidate does not certify that it answers the question. Diagnostics distinguish final relevance filtering from context budget exclusions.

The CLI aligns startup details, groups log and memory paths, separates the safety notices and reorders the command list. The prompt is `LFO:`. The runtime contract remains **v9.7.4**.

## Acceptance and known limitations

The operator manually accepted DEV-G23 on MS1 with `qwen3.5:4b`. The observed lookup completed without `INVALID_PLAN`, ran the Wikipedia operation, retained evidence and produced a factually correct synthesis. The operator also confirmed the CLI changes. This acceptance covers that configuration. Neither direct upgrade path nor a new 35B run was exercised for this release.

The existing Stage A test stops at `Unattributed measurement`. The same assertion failed on the unchanged v9.7.4.2 baseline. Full Stage A remains unpassed.

- Coverage can merge or miss individual attributes, especially in compound questions.
- Source selection can miss relevant passages or retain tangential ones. Check the cited text.
- Cold starts and repeated retrieval rounds can increase latency.

## Pinned installation

Use 64-bit Windows PowerShell 5.1. Close running LFO sessions. For CPU, GPU and UMA, upgrade directly from the pinned v9.7.4.1 or v9.7.4.2 source using the installed profile. Existing model bindings, configuration, memory and credentials stay in place. The installer rejects mismatched profiles and nonstandard data bindings. Earlier releases follow the [migration sequence](https://github.com/tomasgal/local-frontier-orchestrator/blob/main/docs/INSTALL-v9.7.4.md#migration-sequence).

Fresh CPU and GPU installs use the reference 4B model. UMA requires compatible native Ollama and the existing 35B model store. Use the paired installer and runtime ZIP from this release. GitHub source archives lack the packaged installation layout.

| Release asset | SHA-256 |
| --- | --- |
| [Install-LFO9743.ps1](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3/Install-LFO9743.ps1) | `95271f73d6f947c4f8b7d389cd2987f0ffa15085dabd127553692a1f91bdc81d` |
| [LFO-9.7.4.3.zip](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3/LFO-9.7.4.3.zip) | `af727e8b77b1d7a0fe13055ceabaa98a1199327834c1b16129467fb419f629da` |

[Manifest](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3/MANIFEST.md) and [checksums](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.3/SHA256SUMS). Each command checks the installer digest. The installer checks the ZIP before extraction.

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

## Configuration and credentials

KKM is optional and requires a separately configured endpoint. HOST_ONLY is the default. HOST_LAN_VPN can send search terms to authorized network sources. FRONTIER and AUTO can transmit context externally. Preserve the existing Windows account, credential files and data paths.

## Verification and rollback

Run `/version` in LFO. Check release v9.7.4.3, contract v9.7.4, source and profile. Verify the configured model and memory before resuming work.

For a manual rollback, close LFO and stop only the database bound to this installation. Keep the reported rollback directory private. Restore `original-app` as `app` together with the matching `launch` and `config` directories, including the install record. Keep the current data directory. Reconcile any subsequent settings and credential changes. Restoring older data would lose later memory writes.
