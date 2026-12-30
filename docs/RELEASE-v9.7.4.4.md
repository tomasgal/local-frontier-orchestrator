# LFO v9.7.4.4 release candidate

Runtime contract **v9.7.4**. The operator accepted M09 including the CLI and M10 on MS1. [Engineering evidence](research/G23-M09-M10.md) records incomplete recall, language artifacts and the limits of the measurements. Core deployment and hardware-specific performance remain unverified.

## Changes since v9.7.4.3

- L1 tracks the current task and explicit decisions. L2 validates semantic deltas against current user evidence and retains selected typed facts in SQLite. An answer alone does not confirm a write.
- L3 reuses scoped associations and software definitions in the existing SurrealDB graph. L4 retains research admission. The self-manifest describes design. Check /version and runtime status for the actual build, model and available components.
- /clear resets the working conversation and executive state. Previously stored knowledge remains eligible for scoped retrieval. Raw logs may remain. Keep logs, credentials and snapshots private.
- EFCM manages context across layers. ARL and G2/CES have separate controls. In /config under Generation, TurnBudgetSec defaults to 90 seconds when absent. Recovery shares the remaining time. Complex turns retain 180 seconds. Thinking and Research keep their own budgets.
- Compatible resident models can be reused. The CLI adds a status panel, a shared wait indicator, history navigation and /cl, /re and /ex aliases.
- Runtime packaging lists dependencies explicitly. Research corpora, experimental runners and developer-only launchers remain outside the ZIP.

## Distribution record

- Runtime source `2838e0bd888628c3807961774531f053ec74b329`. Build with `python -I -B tools/Build-Lfo974.py 2838e0bd888628c3807961774531f053ec74b329 LFO-9.7.4.4.zip` from that source.
- ZIP SHA-256 `ac09e29eecba2da8f4f567180007b471c32e98145570be74b976250a86e68a84`.
- Installer SHA-256 `d3dd14f702e85d59e57cb7e1bf83d5174484cbccbdab105308ab5344915f7de2`.
- Self-manifest SHA-256 `4a2d95540aab6b5e376ad362c8f95da8b8a9bded965fe5bc3dd8604f3b247f1d`.
- Resolve the distribution commit from the immutable v9.7.4.4 tag. It must directly follow the runtime source. Publication time remains unknown until GitHub publishes the release.

Isolated Windows PowerShell 5.1 acceptance used the verified v9.7.4.3 archive with synthetic installation state. CPU and GPU upgrades preserved the config, private file fixtures, model marker and data including SQLite. UMA used simulated version and model inventory. Verified an automatic rollback, a 90-second default, a 111-second override and 47 recording checks. A separate local SurrealDB 3.3.0 exercise covered the prior schema, read-only admission, repeated import, simulated publication and checksum rejection. No fresh online provision, hardware smoke, Core test or live chat was performed in this phase.

## Installation after publication

Use 64-bit Windows PowerShell 5.1. Close LFO sessions. Follow the [existing prerequisites](RELEASE-v9.7.4.3.md#pinned-installation), including local UMA weights. Upgrade a standard v9.7.4.3 installation with its existing profile. Install v9.7.4.3 first for older supported paths. Keep the same Windows account. Back up the installation and ensure sufficient space for a cold snapshot.

Download Install-LFO9744.ps1, LFO-9.7.4.4.zip and SHA256SUMS from the same [immutable release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.4.4). Verify the installer against the independently pinned hash in the distribution commit. The installer verifies the archive. Run the following in the download directory only after publication. Use the actual GitHub publication timestamp and the full commit resolved from the approved release tag.

~~~powershell
$ErrorActionPreference = 'Stop'
$release = Invoke-RestMethod 'https://api.github.com/repos/tomasgal/local-frontier-orchestrator/releases/tags/v9.7.4.4'
if ($release.tag_name -cne 'v9.7.4.4' -or $release.draft -or $release.prerelease -or !$release.immutable -or !$release.published_at) { throw 'Immutable publication required' }
$distribution = Read-Host 'Verified release tag commit (40 lowercase hex characters)'
if ($distribution -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid distribution commit' }
$pin = 'd3dd14f702e85d59e57cb7e1bf83d5174484cbccbdab105308ab5344915f7de2'
if ((Get-FileHash .\Install-LFO9744.ps1 -Algorithm SHA256).Hash -ine $pin) { throw 'Installer mismatch' }
$published = ([datetimeoffset]$release.published_at).UtcDateTime.ToString('o')
$exe = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
$install = @('-NoProfile','-ExecutionPolicy','Bypass','-File', (Resolve-Path .\Install-LFO9744.ps1).Path, '-PublishedUtc', $published, '-DistributionCommit', $distribution)
~~~

Choose exactly one profile.

~~~powershell
# UMA
& $exe @install -Profile UMA
if ($LASTEXITCODE) { throw 'Bootstrap failed' }
# GPU
& $exe @install -Profile GPU
if ($LASTEXITCODE) { throw 'Bootstrap failed' }
# CPU
& $exe @install -Profile CPU
if ($LASTEXITCODE) { throw 'Bootstrap failed' }
~~~

Verify /version, device, model, memory and routing before resuming work. Existing user settings and data stay in place. Retired controls are ignored. Optional graph access requires configured SurrealDB and L3 permissions. First writable graph startup adds missing tables without replacing existing records. A read-only installation needs prior provisioning for the current self-manifest.

## Rollback to v9.7.4.3

Record the private cold snapshot path printed during upgrade. If the upgrade fails before the state update, the wrapper attempts automatic restoration. For manual recovery close LFO, stop only its bound database and retain a separate copy of the current installation. Move app, config and launch aside. Copy original-app from the same snapshot back as app and restore its matching config and launch directories. Preserve current data, model files and runtime binaries. Reconcile any subsequent credential changes before startup. Do not overwrite newer memory with the snapshot. Confirm /version, the original profile and database bindings. The older build does not expose new graph features.
