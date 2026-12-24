# LFO v9.7.3.2 — local inference recovery

This maintenance release retains the v9.7.3 runtime contract, memory schema, frozen profiles and G12 arbitration rules. Interactive chat and import turns remain single-shot at the recovery boundary. Incomplete local generations are withheld from normal validation and memory. No retry delegates to a frontier service or restarts Ollama.

## Local batch recovery

Dot-source `src/LfoBatch.ps1` in Windows PowerShell 5.1 and call `Invoke-LfoBatchJob` once per independent local inference. Supply a non-streaming Ollama chat request as `-Json`, its installed model's full SHA-256 as `-Digest`, a unique private local `-ResultPath` and a pure `-Validate` script block that accepts the response and returns one Boolean. Use a new path when the job or validation policy changes. A validated COMPLETE file is published atomically and revalidated on resume. A failed operation leaves no completed result. Keep result files private because they contain model output.

- Frozen is the default. Transport enables bounded transient retries. Adaptive additionally permits sampling changes on a token-repeat error from temperature 0 and seed 42 to 0.2/43 and then 0.4/44.
- A length finish can grow the output budget once under Adaptive with an explicit positive `-Ceiling`, sufficient observed context and no detected repetition. The request keeps the same model, prompt and sampling. All recovery paths share three attempts and a deadline of up to 600 seconds. Pass a cancellation token with `-Cancel`.
- Incident files under `%LOCALAPPDATA%\LFO-Recovery\incidents` use current-user DPAPI protection. At most 100 are retained during serial operation. Only allowlisted raw error bodies are kept. Length diagnostics can include partial output.
- The Ollama launcher checks for 1 GiB of free space before startup. It rotates closed timestamped streams older than a day beyond 40 files or 512 MiB. Active logs can exceed those thresholds until a later start.

## Pinned installation

Close LFO sessions, retain an independent backup and use the installed profile. The example uses GPU. Select CPU or UMA as appropriate. UMA requires the existing compatible local model store. Review the wrapper before execution. Add `-SkipLaunch` to prepare without opening chat.

```powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Install-LFO9732.ps1'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/tomasgal/local-frontier-orchestrator/v9.7.3.2/install/Install-LFO9732.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ine 'D28D78F4EADBFADCA199A0D1E1BAF3E24073EF418CBC0FB91A606B9F4F658204'){throw 'Checksum mismatch'}; & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $w -Profile GPU; if($LASTEXITCODE -ne 0){throw 'Bootstrap failed'}
```

Runtime source `8f68af34ff196af2d24faea9198bfeae6810b9fc`. Base installer Git blob `1a4c9ccdad5419f80d17dd1126dc79c8c9460302`. The distribution commit also carries the versioned wrapper and release documentation.

## Rollback

The installer reports a cold snapshot under the current user's local Archive directory. Standard v9.7.3 upgrades replace application code and Ollama launcher files while retaining configuration and data bindings. A failure during mutation triggers automatic restoration. For manual rollback, close sessions, stop the installation's database and preserve a separate copy of the current installation. Restore the saved application, launch directory and matching install state together. Keep newer data and settings intact. Restore a full cold data snapshot only after accounting for subsequent writes. Verify the prior source and profile before restarting.

## Acceptance and deferred verification

The Windows PowerShell 5.1 aggregate suite passed on MS1, including injected recovery failures, resume, G12 replay and pilot, routing and memory regressions. Live length recovery and isolated launcher logging passed. The installed UMA reference model returned a validated answer and the persistent data matched the pre-upgrade snapshot. These are technical checks. Semantic quality and general epistemic effectiveness remain unassessed.

**Core GPU deployment is deferred until the host is available.** Install this pinned release with the existing GPU profile, verify the installed source and preserved bindings, then check one local response and launcher logging. Reuse the MS1 regression evidence without repeating the suite on Core. Fresh-host acceptance is separate.
