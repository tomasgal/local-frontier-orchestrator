# Windows installation and rollback for v9.7.4

Use 64-bit Windows PowerShell 5.1. Take an independent cold backup and close LFO sessions. Keep available space for both an application snapshot and the data backup. Review the scripts before running them. Never use an installation root that contains unrelated data.

## Migration sequence

Start at the installed release and keep its device profile. Each step validates the previous runtime, source and data bindings. Use the wrapper for the destination release.

| From | To | Wrapper |
| --- | --- | --- |
| v9.7.2 | v9.7.3.2 | Install-LFO9732.ps1 |
| v9.7.3.2 | v9.7.3.3 | Install-LFO9733.ps1 |
| v9.7.3.3 | v9.7.4 | Install-LFO974.ps1 |
| v9.7.4 | v9.7.4.1 | Install-LFO9741.ps1 |
| v9.7.4.1 or v9.7.4.2 | v9.7.4.3 | Install-LFO9743.ps1 |

For CPU, GPU and UMA, use the [v9.7.4.3 bootstrap](RELEASE-v9.7.4.3.md#pinned-installation) directly from either pinned source. Keep the installed profile. The upgrade reuses model bindings, settings, memory and credential files. The verified historical sequence ends at v9.7.4.1. Neither direct migration was exercised for this release. The commands below target v9.7.4 only.

Check the installed source and profile after each successful step. Maintenance releases can share a RuntimeVersion. The v9.7.4 migration accepts either quotation style for the top-level PSD1 literal.

Open the native shell from PowerShell before starting the wrapper.

~~~powershell
if (![Environment]::Is64BitOperatingSystem) { throw '64-bit Windows required' }
$dir=if ([Environment]::Is64BitProcess) { 'System32' } else { 'Sysnative' }
& "$env:SystemRoot\$dir\WindowsPowerShell\v1.0\powershell.exe" -NoProfile
~~~

The development wrappers use native System32 Robocopy and stop only SurrealDB bound to this installation's observations.db. Close clients before migration. Stop on any ownership or shutdown error. The v9.7.4 and v9.7.4.1 development wrappers and the v9.7.4.2 installer move the original application once into original-app on the same volume. Use original-app as the app directory for rollback. Keep the matching configuration and launchers together. Leave existing archives, unique files and user data intact.

The commands and hashes below identify the published immutable assets. Those downloads do not include changes made later to development wrappers or tests. Keep each wrapper with its corresponding verified distribution.

## Files and approval

Keep Deploy-LFO974.ps1, Install-LFO974.ps1, LFO-9.7.4.zip and Test-LFO974.ps1 together. Run the commands below from their directory. Verify SHA256SUMS against an independently trusted copy before execution. The wrapper SHA-256 is 829da8e092b19089f0093e4cda873aa32942c66582936c19ef21963ed3aa73bf. The wrapper pins both the runtime commit and the archive digest. It extracts the base installer from that verified ZIP. No branch fetch or unpinned installer is needed.

After explicit release and deployment approval, Deploy-LFO974.ps1 checks the [GitHub release record](https://docs.github.com/en/rest/releases/releases) and distribution parent. It requires the immutable v9.7.4 release, the exact wrapper and ZIP asset digests and the pinned runtime source as first parent. It records the actual publication timestamp and distribution commit. Its lookup requires network access. Runtime identity and ordinary offline use require no release API. Before publication use only an isolated candidate root. Do not invent publication fields.

## Prerequisites

The bootstrap retains the existing Windows SQLite self-test, Codex CLI detection, Ollama model handling and SurrealDB 3.3.0 setup. Fresh hosts can require network downloads and provider authentication. CPU and discrete GPU use the existing 4B model profiles. UMA requires a compatible local Ollama installation, existing 35B base model and accepted alias or the ability to create it. The bootstrap does not install KKM or a corpus. For optional retrieval provide a trusted python.exe on PATH. See [offline knowledge](OFFLINE-KNOWLEDGE-SETUP.md).

For an upgrade the wrapper expects the standard v9.7.3.3 source and data bindings, a matching profile and an unmodified application checkout. Other installations need separate migration review. The previous application and cold snapshot are retained in the reported rollback directory. The new app is the verified runtime archive without repository history. The runtime version declaration in the installed PSD1 changes. The user settings, existing model bindings, credentials and data remain in place.

## One-line deployment commands after approval

Choose exactly one matching the installed profile. Deployment leaves the chat closed.

~~~powershell
powershell.exe -NoProfile -File .\Deploy-LFO974.ps1 -Profile CPU
powershell.exe -NoProfile -File .\Deploy-LFO974.ps1 -Profile GPU
powershell.exe -NoProfile -File .\Deploy-LFO974.ps1 -Profile UMA
~~~

For isolated preflight supply an unused non-production directory such as a new folder below a development root.

~~~powershell
powershell.exe -NoProfile -File .\Install-LFO974.ps1 -Profile CPU -InstallRoot (Join-Path $env:TEMP 'LFO-candidate-check') -PreflightOnly
~~~

## Smoke tests

Start the local Ollama service for the selected profile first. The smoke uses the installed app and model with disposable settings and memory. It disables L4 and installed interventions only in its temporary test state. The inference endpoint must be loopback. Omitting the endpoint exercises standalone operation. A supplied legacy endpoint is explicit authorization for the entire verified deployment under HOST_LAN_VPN. Verify that authorization before use.

~~~powershell
powershell.exe -NoProfile -File .\Test-LFO974.ps1 -Profile CPU
powershell.exe -NoProfile -File .\Test-LFO974.ps1 -Profile UMA -TrustedLegacyEndpoint http://127.0.0.1:8097
powershell.exe -NoProfile -File .\Test-LFO974.ps1 -Profile GPU -TrustedLegacyEndpoint (Read-Host 'Trusted LAN KKM API origin including port')
~~~

The GPU test checks positive Ollama VRAM allocation, real planning, retrieval through the LAN endpoint and generated Calibre attribution against the returned metadata. It fails on missing evidence or a mismatched title, author or locator. A successful smoke does not validate all answers or prove every layer ran on the GPU. Use the normal launcher separately to verify the installed session, /version, /config, /restart and existing memory as part of final acceptance.

## Rollback

A failure during the application swap before the install record commits triggers automatic restoration of the previous app, launchers and configuration. User data is not replaced. A later launch failure leaves the prepared installation in place. Stop and inspect the backup before proceeding.

For an operator rollback after a committed upgrade, close all sessions and stop only the database bound to this installation. Preserve a new cold copy of current configuration, launchers, app and data. Check the older snapshot's install-state source, root, profile and credential bindings. Move current app, launch and config aside within the same volume, then restore those three directories from the same verified snapshot. Keep the current data directory. Reconcile changed settings and credentials before opening it. Never overwrite later memory writes with the earlier cold data copy. Confirm the previous source, device, memory path and database binding before resuming. For a failed fresh install, retain the diagnostic tree and use a new empty isolated root for another trial.
