# Windows installation and rollback for v9.7.4

Use 64-bit Windows PowerShell 5.1. Take an independent cold backup and close LFO sessions. Keep available space for both an application snapshot and the data backup. Review the scripts before running them. Never use an installation root that contains unrelated data.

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
