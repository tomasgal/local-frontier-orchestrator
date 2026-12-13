# Windows bootstrap for the 9.7.2 candidate

Use Windows PowerShell 5.1. The [candidate wrapper](../install/Install-LFO972.ps1) requires a separately verified full source commit. The installer Git blob is pinned to 2e1f86db5132dc037b922ab4a885220edcce56e1. CPU and GPU provision aliases for the same Qwen3.5 4B Q4 weights. UMA expects a running loopback Ollama with the Qwen3.5 35B Q8 base and verifies the 16k reference alias. No required FLM or NPU. Older immutable wrappers still select their historical versions.

## Offline candidate test

From a verified, unpacked candidate root run

~~~powershell
powershell.exe -NoProfile -File .\tests\Test-Lfo972Candidate.ps1
~~~

This exercises synthetic settings, installed admission, model boundaries, installer guards and CPU/GPU preflight. Preflight does not verify remote availability or provision models. The wrapper downloads the installer at the supplied commit only during provisioning. A private local commit is unavailable there. Do not invoke the generic installer against main to simulate a candidate.

## Only after approval and remote availability

Verify the wrapper checksum and immutable commit against the published acceptance record. Assign that exact SHA to $approved and an empty, isolated local directory to $target. Choose one profile. Review dependencies, free space, loopback ports and model availability before provisioning.

~~~powershell
.\install\Install-LFO972.ps1 -SourceCommit $approved -Profile GPU -InstallRoot $target -PreflightOnly
.\install\Install-LFO972.ps1 -SourceCommit $approved -Profile GPU -InstallRoot $target -SkipLaunch
.\install\Install-LFO972.ps1 -SourceCommit $approved -Profile GPU -InstallRoot $target -LaunchExisting -PreflightOnly
~~~

Use matching CPU or UMA arguments throughout for those profiles. Fresh install may fetch dependencies and run database acceptance. Existing mode checks source and launcher identity without upgrading. Never point a fresh installation at the stable root. See [migration and rollback](RELEASE-v9.7.2.md).
