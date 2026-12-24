# LFO v9.7.3.1 - bootstrap maintenance

This maintenance release fixes SurrealDB executable discovery in multi-account Windows environments. The chat runtime contract remains `v9.7.3`; there are no changes to inference, experimental profiles, memory schema, credentials or epistemic behavior.

- Prefer the persisted installation binary, then an explicitly supplied executable, the managed binary and normal command discovery. Never adopt a binary just because another account has a running process.
- Missing, inaccessible, incompatible or failed version probes are rejected as candidates; compatible discovery or pinned provisioning continues. No ACL changes or privilege elevation are required.
- The versioned wrapper admits the original v9.7.3 runtime for in-place maintenance, preserves the existing profile and backup/rollback contract, and returns without reinstalling when its exact maintenance source is already installed.
- The previously released v9.7.3 tag is unchanged. The installer-only repair has already been exercised on existing production installations; historical-memory readback confirmed preserved L0 and L2, L2 retrieval, and the available L4 observations. L3 was not verified. These results do not establish fresh-host acceptance or general epistemic efficacy.

## Pinned installation

Source commit: `6a3f4f941bbff285bacc503718119a452f45937c`. Base installer Git blob: `3be94c01c1da22c055b180ce9f71804fc60bacdd`. Wrapper SHA-256: `840971C11722C53F00DC21E65B2ED95FDAB712D70D07A4937A08AE27FC67F94C`.

Close all LFO sessions, retain a backup and use the existing installed profile (`GPU`, `CPU` or `UMA`). Use Windows PowerShell 5.1. UMA requires the existing compatible Ollama model store. For an already functioning v9.7.3 installation upgraded with the local installer repair, no additional production upgrade is necessary solely to obtain this discovery fix.

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO9731.ps1'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/v9.7.3.1/install/Install-LFO9731.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ine '840971C11722C53F00DC21E65B2ED95FDAB712D70D07A4937A08AE27FC67F94C'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

Substitute `CPU` or `UMA` for `GPU` as appropriate. `-SkipLaunch` prepares the installation without starting chat. `-LaunchExisting` selects a matching prepared installation. The existing installation data bindings are preserved by the same rollback-capable wrapper.

## Acceptance scope

Targeted Windows PowerShell 5.1 regression of the real discovery block (synthetic access denial, path precedence, invalid version and exit, fallback), CPU/GPU preflight, pin rejection, and mocked migration/rollback including a synthetic DPAPI canary are publication gates. The published tag retains the original research and runtime files. No new model evaluations are performed.


## Publication checkpoint

Published 2026-12-16T00:53:23Z as an immutable release (draft=false). Distribution commit `e8aa39ef9bfd96ab1bb958d05c01f051a54ba419`; installer source `6a3f4f941bbff285bacc503718119a452f45937c`. The final wrapper passed targeted Windows PowerShell 5.1 discovery regression, CPU/GPU preflight and synthetic migration/rollback. The equivalent local repair had already been exercised on existing production installations. No separate fresh installation of the final maintenance wrapper is claimed. The immutable tags and their contents remain unchanged.
