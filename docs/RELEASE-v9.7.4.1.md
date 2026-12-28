# LFO v9.7.4.1

[Immutable release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.4.1) published on 28 December 2026 at 08:04:29 UTC. The release tag and source point to [the same commit](https://github.com/tomasgal/local-frontier-orchestrator/commit/2cf103d3109ffd77556d41a5b8c14d0e81859b64). The runtime contract remains v9.7.4. The bundled manifest describes the build before publication.

LFO tracks missing objects and attributes across retrieval rounds, preserves partial evidence and can retry a planner-qualified title using the original user wording. This update also adds sampling controls, bounded Thinking recovery and more selective context allocation. Missing evidence can still prevent a comparison. Retrieval alone does not establish independent verification.

[Offline knowledge](OFFLINE-KNOWLEDGE-SETUP.md) is optional and disabled by default. Configure a trusted endpoint manually. HOST_ONLY is the default scope. LOCAL keeps inference local, but authorized LAN retrieval can send search terms to the configured endpoint. Privacy Advisor remains optional. FRONTIER and AUTO can transmit context externally.

## Pinned installation

Review the [release installer](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.1/Install-LFO9741.ps1) before running it. Use Windows PowerShell 5.1 and choose one profile. Each command verifies both downloads before running the installer.

**Upgrades** require the pinned v9.7.4 installation and the same profile. Close LFO sessions and retain an independent backup. For v9.7.3.3, follow the [v9.7.4 migration instructions](INSTALL-v9.7.4.md) first.

CPU and GPU use the reference 4B model. UMA requires compatible native Ollama and an existing reference model store. For manual use, keep the two release assets together. Use the release installer instead of the older candidate wrapper in the tag's source archive.

| Asset | SHA-256 |
| --- | --- |
| [Install-LFO9741.ps1](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.1/Install-LFO9741.ps1) | 6294153e5454f58058559f6a39f852388cc4473158a4fd272f6ff5e79c4a8f5c |
| [LFO-9.7.4.1.zip](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.1/LFO-9.7.4.1.zip) | c15855cb78b7473d7e816f91c30cf6e9c3487e2b3741a3cc767b8168ef6822aa |

### CPU bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.1'; $w=Join-Path $d.FullName 'Install-LFO9741.ps1'; $z=Join-Path $d.FullName 'LFO-9.7.4.1.zip'; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9741.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.1.zip" -OutFile $z; if((Get-FileHash -LiteralPath $w -Algorithm SHA256).Hash -ine '6294153e5454f58058559f6a39f852388cc4473158a4fd272f6ff5e79c4a8f5c' -or (Get-FileHash -LiteralPath $z -Algorithm SHA256).Hash -ine 'c15855cb78b7473d7e816f91c30cf6e9c3487e2b3741a3cc767b8168ef6822aa'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile CPU -PublishedUtc '2026-12-28T08:04:29Z' -DistributionCommit '2cf103d3109ffd77556d41a5b8c14d0e81859b64'; if($LASTEXITCODE -ne 0){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

### GPU bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.1'; $w=Join-Path $d.FullName 'Install-LFO9741.ps1'; $z=Join-Path $d.FullName 'LFO-9.7.4.1.zip'; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9741.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.1.zip" -OutFile $z; if((Get-FileHash -LiteralPath $w -Algorithm SHA256).Hash -ine '6294153e5454f58058559f6a39f852388cc4473158a4fd272f6ff5e79c4a8f5c' -or (Get-FileHash -LiteralPath $z -Algorithm SHA256).Hash -ine 'c15855cb78b7473d7e816f91c30cf6e9c3487e2b3741a3cc767b8168ef6822aa'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU -PublishedUtc '2026-12-28T08:04:29Z' -DistributionCommit '2cf103d3109ffd77556d41a5b8c14d0e81859b64'; if($LASTEXITCODE -ne 0){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

### UMA bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.1'; $w=Join-Path $d.FullName 'Install-LFO9741.ps1'; $z=Join-Path $d.FullName 'LFO-9.7.4.1.zip'; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9741.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.1.zip" -OutFile $z; if((Get-FileHash -LiteralPath $w -Algorithm SHA256).Hash -ine '6294153e5454f58058559f6a39f852388cc4473158a4fd272f6ff5e79c4a8f5c' -or (Get-FileHash -LiteralPath $z -Algorithm SHA256).Hash -ine 'c15855cb78b7473d7e816f91c30cf6e9c3487e2b3741a3cc767b8168ef6822aa'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile UMA -PublishedUtc '2026-12-28T08:04:29Z' -DistributionCommit '2cf103d3109ffd77556d41a5b8c14d0e81859b64'; if($LASTEXITCODE -ne 0){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

## Verification and rollback

After installation, run /version in LFO. Check v9.7.4.1, the selected profile and the separate release and installation dates. Verify your settings and memory before resuming work.

During an upgrade the installer prints the cold rollback snapshot path. Keep it private. To roll back, close LFO, stop its database, retain a copy of the current installation and restore app, launch, config and data together from the same snapshot to the original root. A snapshot restores memory as of the backup time. Preserve newer data separately.

RC8 acceptance covered the candidate. Subsequent changes received focused checks. Publication does not establish production acceptance on either target host.
