# G23 v9.7.4 · MS1 DEV acceptance, 26 December 2026

M06 and UIx bring the local technical count to **7/9**. Parent
`4045fa62eae421b68392df0a9e4971d79fb91613` supplies M01–M05.
The same KKM 0.1.0 REST service and revision 3 catalogue served this run.
The runtime remains unreleased. The user must authorize any publication or deployment.

## M06 · Resource bounds

The host grants KKM_SEARCH 45 s and KKM_READ 15 s. G11 still caps other
registered operations at 5 s. The default, SEARCH_TEXT and KKM metadata
remain at 1.5 s. An earlier parent deadline wins. The bridge reserves up
to 750 ms for projection and cleanup and passes the remaining time to KKM.
The planner cannot change the timeout, grant, endpoint or interpreter.
The inherited limit is five candidate editions and at most eight projected
hits, each at most 1,024 UTF-16 units. Existing G11 selection and LFO
context admission still apply.

Trusted callers may attach a CancellationToken to the authorized turn.
Adaptive children inherit it. The bridge polls within 50 ms, terminates
only its own client and closes the socket. Cancellation does not stop KKM
or the model server. The host rejects late responses. A returned partial
keeps validated passages and omission codes. On timeout without results
the host reports TIMEOUT. Earlier admitted rounds remain partial if a
later round fails. The controlled 5.1 s callback returned KKM_NO_FULLTEXT.
A live cancellation requested at 150 ms completed in 243 ms in the final
run. The subsequent search returned K-backed evidence. Socket closure
does not measure the exact time at which every server worker becomes idle.

Branch, project, operation and exact-read grants are validated before
dispatch. ReadEditions is an independent host grant, separate from branch
search. The G11 read validator denies the compatibility UUID even when
included in that grant. G26 planning.searchable and neural_recommend
exclude the test edition before specialist retrieval. A live test-only
scope returned not_in_scope, zero requested editions and zero search
outcomes. Both recommend and neuralrecommend returned zero candidates.
This narrows the uncertainty recorded in M01–M05. No server ACL changed.

## MS1 measurements

Windows PowerShell 5.1.26100.10248, Python 3.12.10. One synthetic
thermodynamics query, five hits and five admitted records each time.
A new isolated bridge was launched per call. Latency spans G11 dispatch
through validated results, excluding the resource probes and planning.

| Run | ms | SMB read bytes | Host disk read bytes | KKM working set after, MiB | Private after, MiB |
|---|---:|---:|---:|---:|---:|
| First access | 2376.1 | 37814255 | 225280 | 802.9 | 2465.2 |
| Warm 1 | 498.4 | 0 | 24576 | 806.3 | 2468.6 |
| Warm 2 | 599.3 | 0 | 0 | 807.0 | 2469.5 |
| Warm 3 | 552.7 | 0 | 16384 | 807.4 | 2470.0 |
| Concurrent generation | 678.9 | 0 | 0 | 791.9 | 2470.2 |

Warm median 552.7 ms. The first call used a cold client and read the
share. KKM was already running. Neither OS nor NAS caches were flushed.
Before the first call, the listener and seven direct children totaled
740.3 MiB working set and 2284.9 MiB private bytes. The working set grew
62.6 MiB on first access and another 4.5 MiB over the warm calls.
These are boundary samples, not peaks. Shared pages may be counted twice.
The observed growth cannot establish permanent overhead or a leak. SMB
counts are share-wide Windows raw counter deltas. Disk counts are physical
host totals and may include other processes. Zero network reads can reflect
client caching. This small series cannot estimate p95 or broad recall.

The G11 selection occupied 4,838 characters. The existing estimator
counted 4,990 input bytes, 3,071 estimated tokens plus a 1,024-token
reserve, leaving 4,097 of an 8,192-token hint. A 1,024-token capacity was
rejected. This measures the serialized evidence fixture in isolation.
The runtime additionally budgets actual prompts, history and formatting.

The concurrency probe used local qwen3.5:4b with a synthetic prompt,
24 evaluated prompt tokens and 384 generated tokens. Model load took
11.801 s and decode took 7.538 s. Retrieval began after streamed output
started and ended before generation finished. The model was initially
unloaded and keep_alive was zero. No private prompts or answers were saved.
The measured overlap covers one generation, without an efficacy claim.

## UIx · What the turn display means

The status projection consumes memory selection counts, admitted KG
results, ordered adaptive rounds, bounded store identifiers, inference
telemetry, FRONTIER metadata and the existing L0 external evidence status.
It performs no lookup, routing, verification or memory operation.
Model text, citations and tool enablement cannot establish independent
verification. Stores describe attempts. KKM runs on loopback. K is a
LAN NAS, DS is reachable via LAN/VPN, and G17 is identified separately.
The network path within LAN/VPN is unknown. A live semantic call reported
K and DS with no_fulltext. Wikipedia reported K with a pending candidate.
Missing store evidence never implies a remote read.

FRONTIER and local synthesis remain distinct. The old no-lookup suffix
requires positive no-web evidence for DeepSeek and no project retrieval.
Observed, partial, unknown and failed web access cannot receive it.
The phase view is console-only. Raw L0 attribution and existing authorization,
privacy, G2, replay and memory policies stay in place. Ordered phase lists
support repeated operations without adding G24 orchestration.

## UIx · Offline identity

Get-LfoBuild resolves the bound local install record and actual Git source.
The banner, /version, /help and both configuration renderers share the
same identity. Services exposes managed read-only values. /version uses
the already captured backend version and performs no network request or
inference. Missing values display unknown. DEV retains its actual SHA,
worktree and unreleased status. Publication UTC is never inferred from
InstalledAt or a tag timestamp.

Set-LfoReleaseIdentity prepares the pending install record using the exact
source, release tag, runtime contract, publication timestamp and optional
distribution SHA. M08 must call this helper with authenticated release
metadata before atomic state replacement and restore the matching state
on rollback. Historical pinned installers are unchanged. Fresh install,
upgrade and rollback here are serialized state fixtures. Real installation,
rollback and interactive cross-host display remain release acceptance work.

## Reproduction and next step

Run `powershell.exe -NoProfile -File tests/Test-G23M06UI.ps1 -Live`
from DEV. The live switch adds cancellation and recovery. The optional
measurement script `tests/Measure-LfoKkm.ps1 -OutputPath <absolute-json-path>`
requires the mapped share, KKM, Windows performance counters and an
available local model. It declines to use an already loaded benchmark model.
The transfer package contains sanitized metrics and the implementation diff.

**NEXT M07** tests Core and MS1 offline and service outage behavior,
source availability and exact locators, language and multi-archive cases,
scope/NEG/polarity and targeted provider and G2 compatibility. Carry
forward the accepted evidence. M08 owns release packaging and rollback.
