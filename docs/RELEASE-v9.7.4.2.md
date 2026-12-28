# LFO v9.7.4.2

[Immutable release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.4.2) published 28 December 2026 at 12:56:51 UTC. The release tag points to [source commit 5b8d789f7c33f1b004e655b54f2637efb9d5a3a7](https://github.com/tomasgal/local-frontier-orchestrator/commit/5b8d789f7c33f1b004e655b54f2637efb9d5a3a7).

LFO now uses offline knowledge when the question calls for it. The planner can switch to another authorized source when a lookup stalls. Initial model loading has a separate bounded allowance. Planner diagnostics distinguish transport failures, timeouts, invalid plans and model errors.

The model can paraphrase, combine evidence, compare findings and explain inferences in the user's language. LFO displays source excerpts separately and marks answers without supporting retrieval as unverified. The runtime contract remains **v9.7.4**.

## Acceptance and known limitations

Manual acceptance on MS1 with the 35B UMA model confirmed selective KKM use, adaptive fallback, cold start and evidence-based synthesis. Live 4B acceptance and a complete installation migration of this distribution have not been performed.

Source selection can still admit tangential passages or miss useful ones. Coverage estimates can merge or overlook individual attributes. Cold starts and multi-source retrieval can still take time. Check the cited passages for important conclusions.

## Pinned installation

Use 64-bit Windows PowerShell 5.1. Choose CPU or GPU for the reference 4B model, or UMA for the existing compatible native Ollama installation and 35B model store. Close LFO sessions before upgrading. Keep the same device profile. Use the installer and ZIP attached to this release together. The GitHub-generated source archives do not replace the runtime ZIP.

The previously verified migration sequence is **v9.7.2 ? v9.7.3.2 ? v9.7.3.3 ? v9.7.4 ? v9.7.4.1**. Start at the installed version and use the destination wrapper at each step. The new **v9.7.4.1 ? v9.7.4.2** step requires the pinned v9.7.4.1 source. It preserves configuration, model bindings, credentials and memory in place.

The bootstrap uses native PowerShell and Robocopy, targets the SurrealDB process bound to the installation datastore, and retains the original app once for rollback. The L4 recording check recognizes the main loop inside try/finally. The updated development wrapper for the earlier v9.7.4 step accepts either PSD1 quotation style. Published older assets remain unchanged.

| Asset | SHA-256 |
| --- | --- |
| [Install-LFO9742.ps1](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2/Install-LFO9742.ps1) | a17298c2657d515c381b22f200cd29d3fd4749c02c894adcdcf9ccf799876a69 |
| [LFO-9.7.4.2.zip](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2/LFO-9.7.4.2.zip) | ed5bdac8ada5523c8c7fc504fb5d90eb14162dde1783f7fe9b7f097f21cd0664 |

[Manifest](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2/MANIFEST.md) and [checksums](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2/SHA256SUMS). The commands verify the installer, which checks the ZIP before extraction.

### CPU bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid())); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2'; $w="$d\Install-LFO9742.ps1"; $z="$d\LFO-9.7.4.2.zip"; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9742.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.2.zip" -OutFile $z; if((Get-FileHash $w).Hash -ine 'a17298c2657d515c381b22f200cd29d3fd4749c02c894adcdcf9ccf799876a69'){throw 'Installer SHA-256 mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile CPU -PublishedUtc 2026-12-28T12:56:51Z -DistributionCommit 5b8d789f7c33f1b004e655b54f2637efb9d5a3a7; if($LASTEXITCODE){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

### GPU bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid())); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2'; $w="$d\Install-LFO9742.ps1"; $z="$d\LFO-9.7.4.2.zip"; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9742.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.2.zip" -OutFile $z; if((Get-FileHash $w).Hash -ine 'a17298c2657d515c381b22f200cd29d3fd4749c02c894adcdcf9ccf799876a69'){throw 'Installer SHA-256 mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU -PublishedUtc 2026-12-28T12:56:51Z -DistributionCommit 5b8d789f7c33f1b004e655b54f2637efb9d5a3a7; if($LASTEXITCODE){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

### UMA bootstrap

```powershell
& { $ErrorActionPreference='Stop'; $d=New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid())); try { $u='https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.4.2'; $w="$d\Install-LFO9742.ps1"; $z="$d\LFO-9.7.4.2.zip"; Invoke-WebRequest -UseBasicParsing "$u/Install-LFO9742.ps1" -OutFile $w; Invoke-WebRequest -UseBasicParsing "$u/LFO-9.7.4.2.zip" -OutFile $z; if((Get-FileHash $w).Hash -ine 'a17298c2657d515c381b22f200cd29d3fd4749c02c894adcdcf9ccf799876a69'){throw 'Installer SHA-256 mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile UMA -PublishedUtc 2026-12-28T12:56:51Z -DistributionCommit 5b8d789f7c33f1b004e655b54f2637efb9d5a3a7; if($LASTEXITCODE){throw "Bootstrap failed ($LASTEXITCODE)"} } finally { Remove-Item -LiteralPath $w,$z -Force -ErrorAction SilentlyContinue; $d.Delete() } }
```

## Configuration and credentials

KKM is optional and requires a separately configured endpoint. HOST_ONLY is the default. HOST_LAN_VPN can send search terms to authorized network sources. FRONTIER and AUTO can transmit context externally. Preserve the existing Windows account, credential files and data paths.

## Verification and rollback

Run `/version` in LFO. Check release v9.7.4.2, contract v9.7.4, source and profile. Verify the configured model and memory before resuming work.

For a manual rollback, close LFO and stop only the database bound to this installation. Keep the reported rollback directory private. Restore `original-app` as `app` together with the matching `launch` and `config` directories, including the install record. Keep the current data directory. Reconcile any subsequent settings and credential changes. Restoring older data would lose later memory writes.
