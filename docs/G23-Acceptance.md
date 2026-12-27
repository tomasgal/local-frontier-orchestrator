# G23 acceptance matrix · MS1 DEV · 2026-12-26

**8/9 accepted.** The operator reported independent Core acceptance for 0f001bc00ba333942c7895b90b8041818fc939a5. Release and deployment approval remain pending.

The [portable UIx extension](G23-UIx-Portable.md) supersedes fixed-endpoint assumptions in the earlier reports. Historical live results retain their original scope.

| Milestone | Decision | Evidence and limits |
|---|---|---|
| UIx extension | PASS locally | Reproducible kit, one-ZIM offline install, three listeners, fresh and upgraded settings, five branch selections, pre-query scope checks. Optional backends tested with fixtures. |
| M01 | PASS carried forward | Revision 3, 440 editions, 677 bindings, 302 registered ZIMs. Unknown freshness remains explicit. |
| M02 | PASS carried forward | Explicit G11 opt-in and read-only KKM. Additional pre-dispatch and server scope checks passed. |
| M03 | PASS carried forward | Five real branches, filters, Unicode, genuine no-match and partial outcomes. Semantic recall remains limited. |
| M04 | PASS carried forward | Exact replay, OCR uncertainty, historical GFS, image without transcript, metadata-only and candidate boundaries. |
| M05 | PASS carried forward | JSON stdin/stdout, bounded REST and distinct exit codes. |
| M06 | PASS bounded | 45/15 s KKM deadlines, parent cap, >5 s partial, live cancellation and recovery. Cold-client first access, warm samples, SMB, disk, RAM, estimated token budgets and concurrent real Ollama measured. No OS cold reset. |
| UIx | PASS bounded | Turn and phase states, web notice regression, local/remote attempts and offline identity. Synthetic release lifecycle and authorized web fixtures. No live external call. |
| M07 | PASS | [MS1 and independent Core](G23-M07.md). Five branches, dynamic switches, scoped LAN, bridge WAN denial and cleanup. Whole-host isolation and Core generative synthesis remain unverified. |
| M08 | RELEASE READY, acceptance pending | [Candidate evidence](G23-M08.md). Approval, immutable publication, deployment and final smoke remain open. |

## Consolidated checks

| Test | Result |
|---|---|
| Test-G23M06UI.ps1 -Live | 35 checks passed |
| Test-LfoKnowledgeOperations.ps1 | 23 checks passed |
| Test-LfoAdaptiveRetrieval.ps1 | 36 checks passed |
| Test-LfoContextBudget.ps1 | 41 checks passed |
| Test-LfoConfiguration.ps1 | Registry, persistence fixture, viewport, help and menu passed |
| Test-LfoFrontierDeepSeek.ps1 | 113 offline checks passed |
| Measure-LfoKkm.ps1 | Five successful G11 samples, streamed generation overlap confirmed |
| KKM test-only scope probe | Search excluded before dispatch, both recommenders empty |
| Store provenance probe | Wikipedia K candidate and semantic K + DS partial confirmed |

The two technical reports detail scope, environment and caveats.
No frozen experiments or broad G26 regressions were rerun.
