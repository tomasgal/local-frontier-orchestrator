# LFO v9.7.2

**Released on 13 December 2026.** [Technical integration](G11_M07.md) passed. [Development calibration](research/LFO_9.7.2_EPISTEMIC_MEDIATION.md) closed negative. Installed G2 retains competency admission and OBSERVE defaults. A is the default study architecture. B and C require explicit isolated DEV admission. The auxiliary default is qwen3.5:4b. No automatic fallback. Control Token Isolation defaults to ON for missing settings and rejects known markers. OFF retains legacy behavior. Native segment isolation remains unavailable.

The reference UMA model is Qwen3.5 35B Q8_0 at 16k. CPU/GPU retain deterministic G2 without NPU. The managed FLM SystemOne primary d3:nano and three ordered FLM secondary slots including nemotron3.5-bolt-dflash:e4b remain separate from the C reviewer. Inactive CPU/GPU bindings remain configurable where editable. UMA availability depends on actual runtime admission, identity and transport. Missing FLM leaves the optional semantic competency unevaluated. A catalog entry grants no authority.

## Original release migration procedure (historical side-by-side acceptance)

1. Record the source commit, profile, services, ports, ACLs and all paths in install-state.json. Quiesce writes with the operator. Make an access-restricted, consistent backup of the complete old installation, external project and transfer data, config, private credentials, SQLite including sidecars, SurrealDB and memory. Use a stopped database copy or supported consistent export. Preserve account-bound credentials locally. Hash the backup and rehearse restore into a disposable location. Never copy a running database directory or commit the backup.
2. Keep the old root intact. After authorization use the [bootstrap](BOOTSTRAP_V9.7.2.md) with a new root, matching profile, separate data and no concurrent writers. Verify service ownership. Stop if endpoints resolve to production data. Compare G2Hybrid.config.psd1 against the old bindings. Reconcile custom primary, model IDs, aliases, endpoints and timeouts explicitly before accepting a draft. The managed primary is outside user-settings.json. Unrecognized or duplicate slots must fail review.
3. From the candidate tree, set $backupConfig to the backed-up config directory, $target to the fresh install and $draft to a new private file. Run the following in Windows PowerShell 5.1.

~~~powershell
.\install\Prepare-LFO972Settings.ps1 -BackupConfig $backupConfig -TargetRoot $target -Draft $draft
~~~

The helper validates schema 1 and merges explicit values over fresh settings. It creates a draft without replacing either input. Missing CTI becomes ON. Compare all explicit keys, especially NONE, ordering, routes, model availability, privacy and logging. Keep generated install state, paths and managed bindings specific to the target. Without a settings file review defaults manually. Reject DEV keys. Only after review and authorization back up the target settings, install the draft as config/user-settings.json while idle and reopen Config Tool. Validate a cloned data set with the same database versions, counts, epochs, L0 receipts, source binding and optional L4 readback. Invalid compaction retains pending work. Publication and pending cleanup remain nontransactional. Inspect for duplicate notes after interruption.
4. On mismatch, unexpected external routing, storage or admission failure, halt candidate writes, preserve the failed copy privately and return to the original launcher and original data. If restoration is needed restore config, credentials and data together from the verified snapshot under the original identity. Recheck hashes, counts, LOCAL and readback. Reconcile later writes separately before any retry.

## Original Core acceptance procedure

Verify the supplied archive SHA-256 against a separate record. Extract to an empty private folder. Record candidate SHA, Windows and PS versions, available RAM, GPU/driver, Ollama version, installed model digest and profile. Run the offline command in the bootstrap guide. Require exit 0 and the final PASS line. Record failure details without credentials or transcripts. This is the portable source test.

After separate installation authorization, exercise a clean GPU installation and a disposable migration and rollback. Check launcher identity, Config Tool persistence, inactive NPU slots and A with explicit LOCAL, one synthetic ordinary turn, absence of B/C calls, actual device placement, CTI marker refusal and safe unavailable-model failure. Confirm no frontier transmission. Record any unavailable prerequisites as HOLD. No calibration or model ranking.

## Acceptance evidence, 13 December 2026

**Core offline PASS, operator report.** The operator confirmed SHA-256 220d24317cbd1cdfd3d93c65aca391ed19d06a4ebecbe7955371ede5394c99f3 for the c7a23cc Core package and reported that all offline checks passed. This covers the portable test on a second Windows host. It does not certify fresh GPU provisioning.

**Isolated UMA installation PASS.** On Windows PowerShell 5.1 the exact base installer blob 2e1f86db5132dc037b922ab4a885220edcce56e1 cloned c7a23ccff92c7fa3803145f2eca1a4a636d4fe8c from local Git into an empty root. A temporary loopback Ollama 0.40.22 used existing weights, separate manifests and disabled pruning. SQLite self-test, new SurrealDB 3.3.0 storage, schema, runtime authentication, launcher identity and existing-install preflight passed. Model creation, launch and the already accepted standalone L4 suite were skipped. The operator-facing wrapper's initial settings were staged locally. Remote wrapper download and a complete network install remain untested.

**Real migration and offline rollback PASS.** The installed v9.7.1 contract was at 258d79cc7662fbcd897438986a30132d9bfe4245. A restricted snapshot covered active application, launcher, configuration, protected credentials and data. Backup and independent restore matched all 923 files before opening the copies. All 14 explicit settings survived. The target retained the UMA device and acquired CTI ON. Managed G2 bindings matched. Each version read its settings using its own registry. On both copies, the memory trees matched, both SQLite integrity checks passed, and separate loopback databases authenticated with the restored account-bound credential and returned equal observation counts. Schema versions matched. The old launcher matched the restored source. The original files remained unchanged. This tested return to the restored source and storage without switching production, running a chat turn or relocating credentials across accounts. External transfer directories, model weights and separately installed binaries require their own recovery plan.

## Publication gates

The two complete case studies remain outside the software distribution. Their outstanding rights affect only later publication of the editions. Include the [register](../case-studies/RIGHTS.md) and explanatory README only.

1. Reconcile against public main 2a78a299b6d631658ae97b7998b46ef1ad6a2569. Its research contract matches blob f74e1ede03e31a3ec5347078d94f3c648fa93ede and the candidate includes its three index updates. Recheck for drift before publication.
2. Keep DEV history private. Historical public commits contain account paths, contact details and author metadata. Use the reviewed standalone tree with neutral commit metadata for a history-free distribution. Preserve public authorship credits. Publishing a descendant of existing main retains its ancestry. Choose the destination explicitly and never rewrite existing refs or tags.
3. After authorization verify exact source, destination, profile pins and installer blob. Bind the release to the approved immutable commit. Prepare a separately pinned wrapper and verify its download and installer hash against the approved destination. Record SHA-256 for distributable artifacts. Keep prior versions available for rollback.
4. Only with explicit publication authorization create the immutable v9.7.2 tag and release. Production rollout requires separate approval. No efficacy claim, calibration restart or bundled private data.


## Distribution identity

Accepted runtime commit: 384a356a3cfb5f5f2342bb90840269037c4d96fe

Installer Git blob: 2e1f86db5132dc037b922ab4a885220edcce56e1

The v9.7.2 release tag identifies the distribution commit containing the pinned wrapper and final documentation. The accepted runtime is its direct parent. Production rollout remains separate from publication.


## Post-release maintenance checkpoint — 13 December 2026

The original tag is immutable. Runtime commit `384a356a3cfb5f5f2342bb90840269037c4d96fe`; distribution commit `8914ebe64e8ee92ed7e82653c0ca3b1778d81c96`. M08 technical acceptance closed; original release publication was confirmed at 2026-12-13T11:48:49Z. No change to calibration or efficacy conclusions.

Subsequent operator-reported deployment: in-place upgrades from v9.6.3 (GPU) and v9.7.1 (UMA), base installer L4 36-check acceptance and interactive startup on both hosts. A maintenance candidate also started on both hosts after promotion. Live `/restart` was subsequently confirmed by the operator. Historical-memory readback and the complete fresh/upgrade matrix for the final repinned wrapper are not separately established.

Maintenance changes: local Ollama discovery/startup; synchronous installer invocation; cold snapshot, migration and rollback for supported in-place upgrades; per-user command registration; Windows PowerShell module-path normalization; model-neutral LFO console branding; local `/restart` command, which requests child exit 75, completes owned-resource cleanup and reloads saved settings without clearing persistent memory. Explicit launch overrides remain in effect. Model choices are saved with F2 and apply on restart. The internal runtime contract remains v9.7.2.

[Maintenance candidate](https://github.com/tomasgal/local-frontier-orchestrator/commit/91eb4ef87888bcd76c7b1a5769c8917fbf30b9a8), runtime `0c949c6194c959da4ebaa3531e6f72d6e5ac3f9b`. The maintenance candidate was integrated and published as [immutable v9.7.2.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.2.1) at 2026-12-13T13:00:30Z. Distribution commit `79893a245870e2084d84409be86b15874cdd87b7`. The original v9.7.2 is unchanged. See [maintenance bootstrap and updater notes](BOOTSTRAP_V9.7.2.md#maintenance-candidate).

The release API confirms `immutable: true`, `draft: false` and five assets. Uploaded assets were downloaded and hash-compared before publication. See [SHA256SUMS.txt](https://github.com/tomasgal/local-frontier-orchestrator/releases/download/v9.7.2.1/SHA256SUMS.txt). G11 remains closed; no new efficacy claim.
