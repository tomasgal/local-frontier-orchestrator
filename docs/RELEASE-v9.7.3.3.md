# LFO v9.7.3.3

Privacy Advisor is optional and OFF by default. The runtime contract remains v9.7.3. G23 retains v9.7.4. Startup and Services report build identity and warn about external context and readable local files. See [settings and optional CPU setup](https://github.com/tomasgal/local-frontier-orchestrator/blob/v9.7.3.3/docs/LFO_CONFIG_V97.md#privacy-advisor).

## What the measurements show

M06 tested 20 positive and eight control prompts in Slovak and English. Each active mode started a separate worker. First-call time includes startup with uncontrolled OS caches. Warm medians cover the other 27 calls. OFF measures bypass. Provider time is excluded.

| Mode | Fully covered / 20 | Partly covered | Fully exposed | Changed controls / 8 | First ms | Warm median ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| OFF | 0 | 0 | 20 | 0 | 30.09 | 0.22 |
| LOW | 16 | 2 | 2 | 0 | 224.75 | 1.18 |
| MEDIUM | 18 | 2 | 0 | 2 | 7098.98 | 19.47 |
| HIGH | 18 | 2 | 0 | 4 | 7958.74 | 20.07 |

A unique occupation survived both model modes. LOW exposed free-form names. HIGH also masked useful instructions. In a separate 48-row calibration, LOW, MEDIUM and HIGH left 29, 9 and 3 of 61 labeled literals intact. Literal counts miss fragments and indirect identification. These samples establish neither general accuracy nor anonymity. Local records may contain originals and Codex may access readable files independently of prompt masking. Use LOCAL for sensitive work.

## Pinned installation

Close sessions, keep an independent backup and review the wrapper. Run one Windows PowerShell 5.1 command matching the installed profile. UMA needs the compatible existing Ollama model store. For preparation only insert `-SkipLaunch` after the profile argument. No detector download occurs during bootstrap.

### CPU

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO9733.ps1'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/v9.7.3.3/install/Install-LFO9733.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ine '6D50911D168AC8B73E3A58E125F2ADF7D92AE6605D4013095B300F91308E42B7'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile CPU; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

### GPU

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO9733.ps1'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/v9.7.3.3/install/Install-LFO9733.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ine '6D50911D168AC8B73E3A58E125F2ADF7D92AE6605D4013095B300F91308E42B7'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

### UMA

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO9733.ps1'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/v9.7.3.3/install/Install-LFO9733.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ine '6D50911D168AC8B73E3A58E125F2ADF7D92AE6605D4013095B300F91308E42B7'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile UMA; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

Runtime source `3b511f4f85be5611191214716ca1a5ff18363d3d`. Base installer Git blob `1a4c9ccdad5419f80d17dd1126dc79c8c9460302`. Wrapper SHA-256 `6d50911d168ac8b73e3a58e125f2adf7d92ae6605d4013095b300f91308e42b7`. Standard managed v9.7.3 upgrades replace application and launcher code and refresh install metadata while preserving model bindings, credentials, settings, SQLite, SurrealDB and L0 through L4 data.

## Verification scope

Windows PowerShell 5.1 fixtures exercised CPU, GPU and UMA selection, fresh wrapper preparation with a simulated base installer, managed v9.7.3.2 upgrades with synthetic data and real Git checkouts, and launcher-driven OFF to HIGH to OFF restarts with a local Ollama stand-in. Physical device placement, production deployment and clean-host installation remain unverified.

## Rollback

The installer reports a cold snapshot under the current user's local Archive directory. Standard v9.7.3 upgrades replace application code and Ollama launcher files while retaining configuration and data bindings. A failure during mutation triggers automatic restoration. For manual rollback, close sessions, stop the installation's database and preserve a separate copy of the current installation. Restore the saved application, launch directory and matching install state together. Keep newer data and settings intact. Restore a full cold data snapshot only after accounting for subsequent writes. Verify the prior source and profile before restarting.
