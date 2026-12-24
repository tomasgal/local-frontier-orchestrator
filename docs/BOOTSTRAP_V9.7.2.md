# Windows bootstrap for v9.7.2

Use Windows PowerShell 5.1. The original [immutable release wrapper](https://github.com/tomasgal/local-frontier-orchestrator/blob/v9.7.2/install/Install-LFO972.ps1) pins runtime commit 384a356a3cfb5f5f2342bb90840269037c4d96fe. The installer Git blob is pinned to 2e1f86db5132dc037b922ab4a885220edcce56e1. CPU and GPU provision aliases for the same Qwen3.5 4B Q4 weights. UMA expects a running loopback Ollama with the Qwen3.5 35B Q8 base and verifies the 16k reference alias. No required FLM or NPU. Older immutable wrappers still select their historical versions.

## Offline candidate test

From a verified, unpacked candidate root run

~~~powershell
powershell.exe -NoProfile -File .\tests\Test-Lfo972Candidate.ps1
~~~

This exercises synthetic settings, installed admission, model boundaries, installer guards and CPU/GPU preflight. Preflight does not verify remote availability or provision models. The wrapper downloads the installer at the supplied commit only during provisioning. The wrapper rejects a different source commit. Do not invoke the generic installer against main to simulate a candidate.

## Only after approval and remote availability

Verify the wrapper checksum and immutable commit against the published acceptance record. Assign an empty, isolated local directory to $target. Choose one profile. Review dependencies, free space, loopback ports and model availability before provisioning.

~~~powershell
.\install\Install-LFO972.ps1 -Profile GPU -InstallRoot $target -PreflightOnly
.\install\Install-LFO972.ps1 -Profile GPU -InstallRoot $target -SkipLaunch
.\install\Install-LFO972.ps1 -Profile GPU -InstallRoot $target -LaunchExisting -PreflightOnly
~~~

Use matching CPU or UMA arguments throughout for those profiles. Fresh install may fetch dependencies and run database acceptance. Existing mode checks source and launcher identity without upgrading. Never point a fresh installation at the stable root. See [migration and rollback](RELEASE-v9.7.2.md).


## Maintenance candidate

The original immutable v9.7.2 wrapper is a clean-install wrapper and does not upgrade a nonempty root. It also requires a running Ollama for UMA. Post-release maintenance addresses these restrictions and the Windows PowerShell process/module-path issues. These changes are published in [immutable v9.7.2.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2.1). This section describes the maintenance release; the earlier sections document the original v9.7.2 distribution.

- Use a single stable production installation root, by default `%LOCALAPPDATA%\LFO`. Keep development separate. Close all chat sessions before upgrading.
- The maintenance wrapper detects compatible existing Ollama installations locally, reuses local models and uses the existing production memory/database directories for supported upgrades. It snapshots config/data and supports rollback. Unsupported legacy layouts or settings stop rather than being silently overwritten.
- CPU/GPU and UMA remain distinct provisioning profiles. UMA requires a compatible installed Ollama and reference model store; discovery does not download the large UMA base model.
- The small maintenance updater is for already-installed v9.7.2, not for older versions. It verifies source identity, runs staged offline regressions and updates application code and launcher metadata without copying the databases. Keep the existing rollback backup.
- Both GPU and UMA maintenance startups were operator-confirmed. Live `/restart` was subsequently operator-confirmed. Historical-memory readback and the full final-wrapper upgrade matrix remain separately unverified.

Pinned distribution candidate: `91eb4ef87888bcd76c7b1a5769c8917fbf30b9a8`. Review the [wrapper](https://github.com/tomasgal/local-frontier-orchestrator/blob/91eb4ef87888bcd76c7b1a5769c8917fbf30b9a8/install/Install-LFO972.ps1) (Git blob `122f5ecb3edab5c109a7fb01e8da3e16b1abf360`) or [maintenance updater](https://github.com/tomasgal/local-frontier-orchestrator/blob/91eb4ef87888bcd76c7b1a5769c8917fbf30b9a8/install/Update-LFO972Patch.ps1) (Git blob `5578d1825b9b2bc5b698e2fe0cd416c8e2a43512`). The exact scripts are now included in the immutable v9.7.2.1 release at distribution commit `79893a245870e2084d84409be86b15874cdd87b7`. The original v9.7.2 assets remain unchanged.

### Published maintenance updater

For an already installed v9.7.2, exit chat first and use the pinned release asset. No full bootstrap is required.

~~~powershell
$ErrorActionPreference='Stop'; $w=Join-Path $env:TEMP 'Update-LFO972Patch.ps1'; Invoke-WebRequest -UseBasicParsing 'https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.2.1/Update-LFO972Patch.ps1' -OutFile $w; if((Get-FileHash $w -Algorithm SHA256).Hash -ne 'bfa49ce4ef2ed10ee95e402c90bd6c2043f2c9cccbbade628a02ccd27761aa15'){throw 'Checksum mismatch'}; powershell.exe -NoProfile -ExecutionPolicy Bypass -File $w; if($LASTEXITCODE -ne 0){throw 'Update failed'}
~~~

For supported older installations use the [profile-specific maintenance bootstrap](../README.md#v9721---quick-install-or-upgrade-windows-powershell-51). Reopen the terminal if needed to refresh user PATH. The updater does not modify user data. See the [release SHA256SUMS](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.2.1/SHA256SUMS.txt).
