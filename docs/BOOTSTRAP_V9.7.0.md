# Windows v9.7.0 bootstrap profiles

Three supported packaging entry points through [Install-LFO970.ps1](../install/Install-LFO970.ps1): UMA, CPU, GPU. No CPU/GPU helper topology, no serial GPU switching. The wrapper installs the exact P133 runtime commit `2185d670c724494ee5e122515e52247fd7b81053`; the reference host reported P133_PRODUCTION_PASS. Clean-host installations remain untested. This is packaging, not a new semantic runtime.

| Profile | Generator | G2 installed semantic adapter | Dependencies |
|---|---|---|---|
| UMA | 35B-A3B Q8, 16k | Enabled, OBSERVE default; Nano + Nemotron via FLM | Native compatible Ollama, existing 35B weights, FastFlowLM and NPU models |
| CPU | Qwen3.5 4B Q4, 5k, CPU alias | Disabled; OFF default | No FLM, no auxiliary model |
| GPU | Qwen3.5 4B Q4, 8k, GPU alias | Disabled; OFF default | Compatible GPU/Ollama, no FLM or auxiliary model |

CPU and GPU use the existing installer, which creates two aliases sharing the same base weights; the selected device is persisted explicitly, and only its generator is used by default. This is not a hardware isolation or full GPU-offload guarantee: verify Ollama placement on the target machine. L0–L4 services and ordinary chat remain; the P120–P131B G2 semantic/typed adapters are not enabled for CPU/GPU. No transferred calibration or claim of equivalent epistemic mediation.

## Bootstrap

Download the wrapper from the exact published source commit (or final release tag once published). Run one of:
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO970.ps1 -Profile UMA
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO970.ps1 -Profile CPU
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-LFO970.ps1 -Profile GPU
```

Optional `-PreflightOnly`, `-SkipLaunch`, `-InstallRoot`, `-ImportDirectory`, `-ExportDirectory`. The wrapper refuses a nonempty installation root. Do not reinstall the already promoted P133 MS1 production installation. The existing base installer handles SQLite, pinned SurrealDB, configuration, launchers and dependency provisioning; CPU/GPU may download the common 4B model. UMA requires Ollama already running on loopback 11434, reference version 0.40.16, base model `qwen3.5:35b-a3b-q8_0` and FastFlowLM on PATH with `d3:nano` and `nemotron3.5-bolt-dflash:e4b` provisioned. No automatic UMA weights/FLM download. Existing matching UMA alias reused, missing alias created from existing weights; digest mismatch blocks active use. FLM executable check does not validate NPU models. Use `LFO_OLLAMA_MODELS` for the existing model store when needed.

Verify installed startup, actual generator placement, ordinary chat and memory, SQLite and authenticated L4 read/write. On UMA additionally verify the reference digest/context, actual PRE/POST and secondary NPU calls, modes and protected intent. A fresh-install wrapper passing static checks does not establish a successful clean-host install.
