# LFO v9.7.4.4 release candidate

Runtime contract **v9.7.4**. The operator accepted M09 including the CLI and M10 on MS1. [Engineering evidence](research/G23-M09-M10.md) records incomplete recall, language artifacts and the limits of the measurements. Core deployment and hardware-specific performance remain unverified.

## Changes since v9.7.4.3

- L1 tracks the current task and explicit decisions. L2 validates semantic deltas against current user evidence and retains selected typed facts in SQLite. An answer alone does not confirm a write.
- L3 reuses scoped associations and software definitions in the existing SurrealDB graph. L4 retains research admission. The self-manifest describes design. Check /version and runtime status for the actual build, model and available components.
- /clear resets the working conversation and executive state. Previously stored knowledge remains eligible for scoped retrieval. Raw logs may remain. Keep logs, credentials and snapshots private.
- EFCM manages context across layers. ARL and G2/CES have separate controls. In /config under Generation, TurnBudgetSec defaults to 90 seconds when absent. Recovery shares the remaining time. Complex turns retain 180 seconds. Thinking and Research keep their own budgets.
- Compatible resident models can be reused. The CLI adds a status panel, a shared wait indicator, history navigation and /cl, /re and /ex aliases.
- Runtime packaging lists dependencies explicitly. Research corpora, experimental runners and developer-only launchers remain outside the ZIP.

## FRONTIER and KKM isolation

This candidate supersedes the earlier unpublished v9.7.4.4 package. A failed operation or short deadline no longer disables unrelated retrieval for the session. A one-turn FRONTIER decision preserves session routing. An unavailable endpoint still disables further automatic dispatch. The same-session regression used local Kiwix, recorded-style plans and simulated language model responses including the external provider. It checked admission and continuity, not search quality or external service availability.

## Distribution record

- Runtime source `60f0361f608bf9359bb74024f0a3510bdb2bf801`. Build with `python -I -B tools/Build-Lfo974.py 60f0361f608bf9359bb74024f0a3510bdb2bf801 LFO-9.7.4.4.zip` from that source.
- ZIP SHA-256 `e3a8f6be7814b2989d39f0e7153212c4d9734b66f9d991b13bb9cef294a1748a`.
- Installer SHA-256 `161eb07c3b5961d87acbf464f4a5d0559a4a3ae9ea8dc50b065decd3ff207bf3`.
- Self-manifest SHA-256 `8d5d2b54c6a1dd9c4b811d88a9e3f479d4dfa2b1f0b15e25ba7557503a782e8f`.
- Resolve the distribution commit from the immutable v9.7.4.4 tag. It must directly follow the runtime source. Publication time remains unknown until GitHub publishes the release.

Earlier candidate checks and focused replacement verification used Windows PowerShell 5.1. Isolated Windows PowerShell 5.1 acceptance used the verified v9.7.4.3 archive with synthetic installation state. CPU and GPU upgrades preserved the config, private file fixtures, model marker and data including SQLite. UMA used simulated version and model inventory. Verified an automatic rollback, a 90-second default, a 111-second override and 47 recording checks. A separate local SurrealDB 3.3.0 exercise covered the prior schema, read-only admission, repeated import, simulated publication and checksum rejection. No fresh online provision, hardware smoke, Core test or live chat was performed in this phase.

## Installation after publication

Use 64-bit Windows PowerShell 5.1. Close LFO sessions. Follow the [existing prerequisites](RELEASE-v9.7.4.3.md#pinned-installation), including local UMA weights. Upgrade a standard v9.7.4.3 installation with its existing profile. Install v9.7.4.3 first for older supported paths. Keep the same Windows account. Back up the installation and ensure sufficient space for a cold snapshot.

Download Install-LFO9744.ps1, LFO-9.7.4.4.zip and SHA256SUMS from the same [immutable release](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.4.4). Verify the installer against the independently pinned hash in the distribution commit. The installer verifies the archive. Run the following in the download directory only after publication. Use the actual GitHub publication timestamp and the full commit resolved from the approved release tag.

~~~powershell
$ErrorActionPreference = 'Stop'
$release = Invoke-RestMethod 'https://api.github.com/repos/tomasgal/local-frontier-orchestrator/releases/tags/v9.7.4.4'
if ($release.tag_name -cne 'v9.7.4.4' -or $release.draft -or $release.prerelease -or !$release.immutable -or !$release.published_at) { throw 'Immutable publication required' }
$distribution = Read-Host 'Verified release tag commit (40 lowercase hex characters)'
if ($distribution -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid distribution commit' }
$pin = '161eb07c3b5961d87acbf464f4a5d0559a4a3ae9ea8dc50b065decd3ff207bf3'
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
