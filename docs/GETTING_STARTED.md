# Getting started with LFO

[Home](../README.md) · [Latest pinned installation](RELEASE-v9.7.4.3.md)

## 1. Select the reference profile

Use 64-bit Windows PowerShell 5.1. CPU and GPU provision or reuse the reference 4B model; UMA requires compatible existing native Ollama and the existing reference model store. NPU is optional. For an existing installation use the same installed profile, close sessions and retain an independent backup. Consult the [release-specific prerequisites and migration boundary](RELEASE-v9.7.4.3.md#pinned-installation) before upgrading.

## 2. Install or upgrade

Use the version-pinned wrapper and checksum in [Quick start](../README.md#quick-start) or [the maintenance release](RELEASE-v9.7.4.3.md#pinned-installation). Review the script before execution. Use `-SkipLaunch` to prepare without starting chat, or `-LaunchExisting` for a matching prepared installation. Do not change data paths or bypass an installer rejection merely to force an upgrade.

CPU, GPU and UMA support a direct upgrade from v9.7.4.1 or v9.7.4.2. The upgrade keeps existing model bindings, settings, credentials and memory. Neither direct migration was run during release preparation. Verify device placement and model bindings on each host after installation.

## 3. First use

Start with `lfo`. Use LOCAL routing for work that must not ordinarily escalate to a frontier service. Configure the model and inference budget with `/model` and `/config`. Save settings and use `/restart` where required. CODEX is the default frontier provider; direct DEEPSEEK is optional, with account-bound DPAPI credential management described in the [bootstrap documentation](RELEASE-v9.7.4.3.md#configuration-and-credentials).

| Command | Purpose |
|---|---|
| `/route local\|auto\|frontier` | Select routing |
| `/config`, `/model` | Configuration and model selection |
| `/restart` | Restart chat and reload saved settings |
| `/think on\|off`, `/stream on\|off` | Inference and display |
| `/files`, `/import`, `/export`, `/export-log` | Local document and export workflows |
| `/epistemic status` | Inspect controller |
| `/clear`, `/exit` | Reset active conversation / exit |

Read [configuration details](LFO_CONFIG_V97.md) and [project context](G11_M01.md) for feature admission and version-specific controls. Research modes require explicit study configuration; do not treat them as generally validated improvements.

## 4. Protect local data

[Security guidance](../SECURITY.md) · [Memory and logging](MEMORY_AND_LOGGING.md). Local logs may contain raw interactions; `/clear` is not secure deletion. Review external model/provider licenses separately from the LFO license.
