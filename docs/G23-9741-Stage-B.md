# G23 v9.7.4.1 Stage B · MS1 DEV

Stage B covers R06–R08. Evidence was collected during development on Windows PowerShell 5.1 with the warm MS1 35B model, isolated turn data and the unchanged G26 0.1.0 service. Selected cases were repeated after planner changes. Elapsed times include competing test turns and exclude application startup. They are observations, not latency guarantees.

## R06 · Retrieval

The existing adaptive loop chooses between encyclopedia passages and enabled search branches. It binds the operation to its argument schema, validates the selected branch and uses the same scoped adapter for every iteration. Explicit source names can narrow the vocabulary. Short public location and specification requests prefer Wikipedia when available. Greetings, simple arithmetic and exact single-word replies can skip optional planning outside projects.

The host reuses the health response subset only within one adaptive turn on an exactly trusted legacy endpoint under HOST_LAN_VPN. Subsequent requests stay revision-bound. Scope-aware services are checked again before sending terms. No boot probe, new permissions, automatic service changes or outbound route changes.

The original 16 Slovak and English turns were replayed with exact string comparisons, including duplicates. Only public question text was passed to isolated LOCAL runs. The following observations cover multiple iterations of the DEV implementation.

| Original case | Observed result |
|---|---|
| 0 Salisbury | Wikipedia infobox explicitly names Salisbury, England. Slovak synthesis sometimes generalized the city to a region. |
| 1 Xapian | Two Kiwix snippets. Relevance varied. |
| 2 Collective memory and rituals | Six Semantic snippets across five searches. Stopped on no progress. The requested connection remained unsupported. |
| 3 Dennett | Two Calibre searches, zero records. Synthesis withheld. This does not establish absence from other libraries. |
| 4 Metalogicon | Three Bibliotheca records after reformulation. Historical working status retained in evidence. |
| 5–7 General Concorde and Bratislava | Partial passages. Duplicate plans or diminishing returns stopped retrieval. |
| 8–9 Concorde speed | Both returned 2,179 km/h. |
| 10–11 Bratislava | Kiwix returned location without precise coordinates. The compact article request retrieved Wikipedia passages. |
| 12 Ždiar | Initial missed lookup produced an incorrect district. After correction a single article lookup supported Poprad district and Prešov region. |
| 13 Short aircraft specification | The first title included a qualifier. Retrying the simpler title preserved the information need and returned 2,179 km/h. |
| 14–15 Ferrari, with and without punctuation | Both said the model matters. One still volunteered 340 km/h without support in its records. |

Prompt guidance alone failed to prevent the unsupported Ferrari example. The final delivery wrapper flags common measurements missing verbatim from admitted excerpts. Replaying the three recorded 35B outputs through that wrapper flagged the unsupported Ferrari values and left the other Ferrari answer and the sourced Concorde answer unflagged. This lexical notice can flag conversions or formatting changes and cannot detect an incorrect attribution of a number that occurs elsewhere. The model output is preserved. No general factual validator was added.

Positive controls returned an Aristotle title, author and numeric locator as metadata only, and the Bibliotheca editorial working gloss for ratio. Retrieval never certifies independent verification. Titles, partial coverage and missing full text remain distinct from full-text evidence.

## R07 · Interaction and shared budgets

Progress appears before dispatch and after each round, including source purpose, added records and partial status. The four Concorde matrix runs each used one planner inference, one logical retrieval, one health request and one synthesis. The legacy adapter still performs multiple HTTP operations. Each displayed PARTIAL before synthesis and returned the maximum speed. Token counts sum the model-reported input and output across both calls. The matrix preceded the final measurement wording and display change. A subsequent non-streaming control retained the same speed.

| Thinking | Streaming | Seconds | Input | Output |
|---|---|---:|---:|---:|
| Off | Off | 13.37 | 2220 | 124 |
| Off | On | 10.72 | 2220 | 140 |
| On | Off | 15.36 | 2218 | 437 |
| On | On | 15.15 | 2218 | 414 |

Interactive integrated turns use a monotonic 60 s allowance, or 180 s for Thinking, long prompts and complex intent. KKM and FRONTIER reserve one third for synthesis. Existing lower transport limits still apply. The limit covers inference and retrieval, with best-effort cancellation. It does not guarantee immediate backend termination or bound cleanup, cold startup and filesystem stalls. Frozen replay schedules stay separate. Earlier real timeout trials ended at 59.878 and 59.836 seconds with three and five records retained and unsuccessful synthesis. The final regression checks that retained evidence is labeled accordingly. A standalone one-word LOCAL control used one generation, zero planning calls and no KKM requests in 4.12 s.

A synthetic FRONTIER control reproduced the original discrepancy. The host task measured 198 characters before wrapping, Codex stdin measured 938 UTF-8 bytes and the provider reported 22,866 input tokens including 12,160 cached, plus 12 output tokens. The other 10,706 input tokens were not reported cached. The counters have different boundaries. The provider does not expose a breakdown sufficient to assign those tokens to individual internal components. One handoff took 7.16 s. Local synthesis added 1,516 input and 28 output tokens. Total elapsed time was 10.66 s. No KKM call occurred.

## R08 · Installation and status

The base installer binds PSD1 values by syntax offsets, preserving unrelated settings and the packaged L4 default. Tests cover compact and packaged layouts, literal dollar signs, apostrophes, Unicode, missing bindings and a root version edit beside an unrelated nested version. The pinned v9.7.4 bootstrap is unchanged. The next release wrapper must use the tested binding for migration during Stage C. The revised smoke parser passed against an isolated v9.7.4 RC UMA install with real Calibre retrieval and generation. No v9.7.4.1 package was installed.

Manual connection state distinguishes Untested from Unavailable. Both keep preferences and disable editing. A miss without evidence now reports a limited turn. A failed plan or synthesis cannot count as successful retrieval or verification.

Passed focused checks include Stage A/B, M06/UIx (33), G11 planning (40), structured plans, adaptive retrieval (36), knowledge operations, grounding, configuration, UMA bootstrap, offline FRONTIER, L0 stage sources, Python projection and trust invalidation, and the isolated single-ZIM portable integration. Counts apply to individual suites. No Core acceptance, release preparation, publication or deployment in this stage.
