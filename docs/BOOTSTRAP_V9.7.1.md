# Windows v9.7.1 bootstrap profiles

[Install-LFO971.ps1](../install/Install-LFO971.ps1) is maintained on main and pins the immutable release commit `bdd7504301ae3d1067d04183329558198c4bd3d2` and installer Git blob `f58db018d3f666d7e7744a36e9a8b10e91a19dfa`. The historical v9.7.0 wrapper is unchanged.

| Profile | Generator | G2 competencies |
|---|---|---|
| UMA | Qwen3.5 35B-A3B Q8, 16k | Deterministic, eligible hybrid; reference semantic detection when admitted and available |
| CPU | Qwen3.5 4B Q4, 5120 | Deterministic; semantic NOT_EVALUATED |
| GPU | Qwen3.5 4B Q4, 8192 | Deterministic; semantic NOT_EVALUATED |

Fresh installation requires an empty install root. UMA requires running compatible native Ollama on loopback 11434 and the existing 35B base model; the wrapper does not download UMA weights or FLM. Reference semantic detection requires the accepted model/context and FLM/NPU bindings. CPU/GPU provision aliases sharing base weights. Default G2 mode is OBSERVE; L1-M PRE/POST OBSERVE, baseline context, compression disabled.

Download and review the wrapper from main, then run one profile:
~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO971.ps1 -Profile UMA
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO971.ps1 -Profile CPU
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO971.ps1 -Profile GPU
~~~

Options: -PreflightOnly, -SkipLaunch, -InstallRoot, -ImportDirectory, -ExportDirectory.

## Existing matching v9.7.1 installation

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO971.ps1 -Profile UMA -LaunchExisting
~~~

Use the installed profile. The wrapper verifies state identity, launcher consistency and tracked checkout identity when Git metadata is present, then delegates to the existing LFO launcher in the foreground at High priority. No provisioning, settings overwrite, model pull, or database migration occurs in this mode. The launcher owns its normal on-demand service lifecycle. -PreflightOnly or -SkipLaunch checks without starting. This mode does not upgrade older installations.

## Acceptance

Verify startup, actual device placement, ordinary LOCAL chat, typed D1 in INTERVENE, and authenticated L4 readback. Optional NPU reference testing is separate. Cross-profile runtime validation on one host is not a clean-host installation test. The new wrapper itself requires Windows acceptance; do not infer fresh-install success from source review.
