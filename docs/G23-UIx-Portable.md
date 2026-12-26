# G23 UIx extension, 2026-12-26

DEV-G23 parent 0f910a81. Local acceptance remains 7/9. This extension supersedes earlier assumptions about a fixed endpoint, revision and project-only activation. Earlier G26 and M01 through M06 measurements describe their original environments.

## Implementation and evidence

LFO uses the existing G11 provider with an ephemeral per-turn binding. The persisted master, endpoint, scope and branch flags are independent of routing. An explicit project's grants still constrain selection. Service startup, configuration and source discovery belong to KKM. Manual Test Connection uses the bounded health operation. Retrieval checks scope and capabilities before sending the query and pins the returned revision.

The standalone Windows host reuses G26 native title, fulltext, exact-read and extraction routines with a scoped archive opener. Reference input SHA-256 values for adapters.py and the M01 retrieval baseline are respectively 42DB890FF133176FF280DD82C44384C8FAD18425ACACD3073400390EC9DC27C5 and 1EF033171008B074E451D3FD6E47E183F770FD8A5F275A748F641BB33F6E48CD.

| Focused check | Observed result |
|---|---|
| Two builds, CPython 3.12.10 x64 | Identical ZIP SHA-256 5075d5a8759664ef627bde36a1f21ed46767a9a9cea685642019ef55b81f4215 |
| Fresh extraction and offline venv | Hash-locked libzim 4.1.0, one English astronomy Wikipedia ZIM in a user directory containing spaces. No optional backend required. |
| Independent API, Web and external kiwix-serve | HTTP 200 on each isolated loopback port. Test listeners stopped. |
| Test-KkmPortable.py with Test-KkmSettings.ps1 | Mars returned two Wikipedia candidates (partial) and two native hits (OK). Exact read contained Mars and an entry digest. Non-project context used a deterministic planner. |
| Scope and compatibility | Real mapped drive denied by default. Private IPv4 listener on same host allowed only with LAN scope. Simulated network store denied before archive open, allowed with grant. Changed and unknown locality failed closed. Incompatible server saw health only. Missing eligibility stopped query dispatch. |
| Fresh and upgraded settings | Master off, endpoint blank, HOST_ONLY, independent saved scope and AUTO, master-off manual probe, unavailable endpoint and attempted branch override checked. |
| Optional branches | Each absent backend produced partial with zero hits. Scoped fixtures exercised Semantic, Calibre metadata and Bibliotheca graph attribution. |
| Existing checks | Test-LfoConfiguration.ps1, Test-LfoKnowledgeStartup.ps1, Test-LfoKkm.py offline and 113 offline Test-LfoFrontierDeepSeek.ps1 checks passed. |

To repeat, build and extract per [KKM installation](KKM-INSTALL.md). From the repository run the extracted environment's python.exe with -I -B tests/Test-KkmPortable.py followed by the extracted folder and a folder containing just the astronomy ZIM. Append a local private interface IPv4 and authorized mapped folder for the network checks. The test starts its own temporary servers.

## Limits and NEXT

The legacy unscoped 0.1.0 instance cannot establish locality and is rejected. It was left unchanged. Only the two native branches ship in this kit. Full optional services need the [scope-aware contract](KKM-EXTENSIONS.md). The server must be trusted and access restricted. Same-machine private interface testing does not establish cross-host or VPN interoperability. No inference benchmark was repeated. The archived metrics belong to M06. M07 remains pending, including cross-host acceptance against the intended service. No deployment, publication or push.
