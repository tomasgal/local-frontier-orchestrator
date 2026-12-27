# LFO v9.7.4.1 RC1 · G23 R09

MS1 DEV, 27 December 2026. Core GPU remains a manual acceptance gate. No production deployment, publication, release tag or remote push.

## Release notes

The runtime contract stays v9.7.4. The candidate adds article-based evidence, adaptive knowledge planning, per-round CLI feedback and the Stage B shared delegation budgets. Standard interactive turns have 60 seconds and complex or Thinking turns have 180 seconds including synthesis. Route selection, FRONTIER limits, outbound consent, memory and G2 policy are unchanged.

Entering enabled Knowledge Retrieval with a configured endpoint now runs the same five-second capability check as F8. Repainting does not probe. Disabled startup remains independent of KKM. Legacy G26 requires explicit endpoint trust under HOST_LAN_VPN. HOST_ONLY continues to require verifiable locality. The probe can send the fixed public Aristotle availability query to a trusted legacy service.

For direct facts or a Wikipedia-first request, an unsuccessful first lookup can be followed by an authorized branch. A Wikipedia-only request stays restricted. Overlap alone no longer stops an iteration that admitted new records. A repeated plan, no new evidence, coverage, a deadline or the existing safety limits can still end the search.

The Kiwix index supplies candidates. The adaptive client reads up to two candidate locators using the existing revision-bound retrieve operation. It verifies the locator, byte range and digest and selects original HTML paragraphs or quotations. One or two passages enter context. A second must add missing terms. Ranking permits partial term overlap. A title, empty result or table alone cannot supply article evidence. Semantic records without a snippet or with only a duplicated title are skipped. Explicit Calibre lookups retain metadata-only semantics.

## Reproducible candidate

- Source commit `ca97fc0a9e438369d3201ab96ad2210c763dfde5`
- Archive SHA-256 `fc6e56d35724c3f014970dc7fb03017e258f527f5d937f618b0d4b77e63acd04`
- Build twice into different empty output files with `python -B tools/Build-Lfo974.py ca97fc0a9e438369d3201ab96ad2210c763dfde5 LFO-9.7.4.1.zip`. Both archives matched. The builder reads committed blobs. Installation and test wrappers pin this build separately.
- The previous published installer is unchanged. The new wrapper accepts the pinned v9.7.4 source for migration. It leaves the existing PSD1 intact because the runtime contract did not change. The new base installer uses syntax-aware binding for fresh installs. Earlier versions need the established v9.7.4 migration first.
- Candidate checks use disposable DEV roots. Keep live LFO, credentials, memory, catalog and KKM services outside these tests. No external KKM runtime, model, ZIM or Kiwix binary is bundled.

## MS1 acceptance

All four runs used the same unmodified extracted archive, independent synthetic settings and memory, a warm 35B UMA model and the real G26 endpoint. The question asked for Concorde's maximum speed without naming a source. Each run reported one plan, one logical retrieval, local generation, web none, partial coverage and a Wikipedia Specifications passage supporting 2,179 km/h. Counts below cover generation only. The runtime timer excludes process startup.

| Thinking | Streaming | Seconds | Input | Output | Outcome |
|---|---|---:|---:|---:|---|
| Off | Off | 9.15 | 1961 | 66 | PASS |
| Off | On | 6.86 | 1961 | 66 | PASS |
| On | Off | 11.71 | 1959 | 262 | PASS |
| On | On | 10.41 | 1959 | 225 | PASS |

Times above use the generation summary. End-of-delivery can be later, for example 10.94 seconds for the last streaming turn.

A separate real 35B development turn before the final legacy-alias fix requested Wikipedia first for Django-Haystack and Kiwix as fallback. Wikipedia admitted zero records. Kiwix read a lead paragraph from the indexed article at paragraph 11, offset 0. The model identified Xapian and quoted the passage. The host retained PARTIAL. The repeated third plan caused no further read. Elapsed time was 16.07 seconds. The broader absence claim in the synthesis is unsupported.

A controlled planner replay with real G26 reads tested Bratislava. The first and fallback system instructions measured 1,357 and 314 characters. These are different phases, not a measured token saving. The final selection retained only the German lead and excluded a tourist-card paragraph. Automatic section entry under explicit legacy trust returned five available branches in 3.410 seconds with one probe despite a redraw.

The legacy service indexed Zdiar but rejected confirmation with invalid_request. LFO discards the unconfirmed locator and permits a new authorized plan. Other failure codes retain their original handling. An instrumented 35B DEV turn admitted just the Kiwix lead at Ždiar#p1:0 and answered from it in 12.67 seconds. Ollama reported 300 and 190 input tokens for the two planning calls and 1,977 for synthesis. The 110-token difference describes this case only.

The scoped single-ZIM test, unauthorized branch rejection, title-only rejection, exact confirmation, overlapping evidence continuation, explicit source restriction, configuration, adaptive retrieval, FRONTIER and Stage A/B regressions passed during development. CPU, GPU and UMA wrapper preflights passed. A changed archive failed closed. A disposable clone of the earlier UMA v9.7.4 install preserved all eight configuration and data file hashes excluding the expected state update. Injecting invalid settings after staging exercised the wrapper rollback path. All 187 app, launcher, configuration and synthetic data files matched afterward. No live database restoration or fresh end-to-end provisioning of this RC was performed.

In the unmodified final archive the same unaccented question took 8.67 seconds and returned Prešov Region, Eastern Slovakia from the Kiwix lead. With the native spelling the 6.82-second Wikipedia turn cited Ždiar#p21:0 and returned Poprad district and Prešov region. Both turns kept PARTIAL and reported no web access.

## G19 follow-up

Evaluate semantic relevance and entailment separately from transport success. Six earlier Semantic passages did not establish the proposed connection between collective memory and religious rituals. Test multilingual excerpts, homonyms, unsupported precision, entity and place-name drift, and catalog vs full-text coverage. A failed Wikipedia lookup does not prove that an article does not exist. The 35B synthesis made that inference in the Xapian case despite the runtime limitation notice. The lexical measurement notice cannot validate conversions or attribution. The historical working-gloss qualifiers remain material. No G19 scientific validation is claimed.
