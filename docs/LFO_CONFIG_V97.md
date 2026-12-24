# LFO Configuration Manager

Compatible with LFO v9.7.0 and later. The heading and Services section show the installed runtime. The Epistemic section shows installed G2 capability. CPU and GPU profiles provide admitted deterministic checks and typed D1 arithmetic. D2B and the semantic detector require the corresponding UMA reference capabilities. Use `/epistemic status` in chat for current admission.

Standalone entrypoint: lfo-config.ps1 / lfo-config.cmd in the installed launch directory. LFO.ps1 -Configure delegates to it before services start. In chat /config, /cfg, /e or /model opens the same UI; original /epistemic, /think, /route and /stream switches remain. /e E1 3 or /e 200200 are short session-only sensitivity controls.

Two panels, cursor keys, Tab, Enter, F1 help, F2 persist, F5 named profiles, F9 static validation, F10 return (apply live settings in chat), Esc discard unsaved edits. F2 already saved values are not undone by Esc. Nerd Font pictograms are rendered by the user's terminal font; -Ascii or LFO_CONFIG_ASCII=1 removes pictograms. Narrow or unsupported consoles use a line fallback. No model or service is started by standalone configuration. Model aliases and service/credential bindings are read-only until provision/adapter management is implemented. No arbitrary executable config.

Persistent overrides are in install-root/config/user-settings.json; profiles in config/profiles. They are separate from bootstrap-generated PSD1 and install-state.json. Explicit launcher device/priority and explicit research profile take precedence; unattended batch runs do not consume user overrides. Session commands change current state only. Saving from the chat explicitly persists the staged configuration. Numeric/boolean existing runtime parameters are exposed from the installed config, validated statically, and require restart. Sensitive credentials, frozen contracts and structured regex rules remain managed. This is not a full hardware or model compatibility validator.

Acceptance still requires a real Windows/SSH terminal run and verification that the chosen Nerd Font displays glyphs. Do not equate PowerShell parser/unit tests with visual acceptance. Model listing/selection/pull, service relocation and provider adapters are extension points, not delivered here.

Terminal rendering: UTF-8 output is set while the full-screen UI is open and restored on exit. The viewport follows the console's reported width and height without a fixed 132x40 cap; idle resizing is supported when KeyAvailable works, otherwise redraw occurs on the next key. F4 toggles Nerd Font / ASCII symbols in the running UI. A Nerd Font must be selected on the SSH client, not the server. Windows PowerShell 5.1 data files containing Slovak text use UTF-8 BOM, including the generated installed PSD1. Visual validation on the actual SSH client remains required.

Contextual footer: meaning, type-aware action and application effect are separate rows; F1 opens a paginated help screen showing the full explanation, current and default values. Help strings live in config/ConfigurationHelp.json, keyed by parameter ID, with typed fallback for new entries. Line fallback supports h<number>. The UI preserves its existing English terminology. Help does not change configuration semantics.

Epistemic axes show their ID and canonical name together (for example, E1 - Integrity) in the parameter list and contextual help. The label is derived from EpistemicRegistry.psd1; persistent keys and CLI syntax remain unchanged.

## Privacy Advisor

Global `Privacy.Mode` defaults to OFF. OFF overrides every category, leaves delegated content unchanged and requires no Python installation, detector initialization or download. AUTO and FRONTIER can send context to external providers. Use LOCAL for secrets, identifying narratives and work that depends on exact hidden values.

For any active level on CPU, GPU or UMA, close chat and run this optional step once per Windows account from a verified v9.7.3.3 installation. Adjust the root for a custom installation. Supply x64 Python 3.12 with py.exe, venv and pip. Keep that Python installation available.

```powershell
$root = Join-Path $env:LOCALAPPDATA 'LFO'
$state = Get-Content (Join-Path $root 'config/install-state.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($state.SourceCommit -cne '3b511f4f85be5611191214716ca1a5ff18363d3d') { throw 'Check the installed release' }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $state.AppRoot 'install/Install-Privacy.ps1')
if ($LASTEXITCODE) { throw 'Privacy setup failed' }
```

Setup downloads hash-locked Windows wheels from PyPI and PyTorch and verifies five files from [the Apache-2.0 model revision](https://huggingface.co/bardsai/eu-pii-anonimization-multilang-v3/tree/091984b5fbce4c161abc4776ed0f4e3206e1b374). LFO distributes the pins in `install/privacy-win312.lock` and `src/privacy-model.json`. The external decoder and weights are fetched directly. Model inference runs offline on CPU. Keep the directory at `%LOCALAPPDATA%\LFO-Privacy\9733`. To reinstall, close LFO and move that directory aside first.

In `/config` choose Privacy Advisor. LOW uses rules. MEDIUM adds the existing quantized ONNX detector and boundary repairs. HIGH expands patterns and labels. Authentication, identifiers, contact, financial, names, location, sensitive and indirect categories each take INHERIT or an explicit level including OFF. Categories overlap. F1 shows help, F10 applies in chat, F2 persists settings and Esc discards unsaved edits.

Protection covers the authorized delegated prompt, including any selected history and memory. Known aliases can be restored locally in the final answer except masked credentials. Edits can prevent restoration. A missing runtime, detector error, oversized input or 30-second worker timeout can block dispatch. Try LOCAL. Local logs and memory may retain originals. Codex read-only access still permits reading accessible files. The advisor cannot enforce filesystem confidentiality or anonymity.
