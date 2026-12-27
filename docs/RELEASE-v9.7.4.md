# LFO v9.7.4 release candidate

Runtime contract v9.7.4. The candidate is pinned to source a2539c9cf468992ba28361bc245216031c8c722c. Publication date and distribution identity are recorded separately at installation after approval.

## What changes

LFO can consult an independently operated KKM 0.1.0 service. Fresh installations work with retrieval off, a blank API origin and HOST_ONLY. Configure it under /config → Knowledge Retrieval. There is no discovery, startup probe or automatic service installation. [Setup guide](OFFLINE-KNOWLEDGE-SETUP.md)

- Test Connection enables the available Wikipedia, Kiwix native fulltext, Semantic, Calibre and Bibliotheca switches. Unavailable switches retain their saved values. A trusted legacy service without a branch list receives a fixed public probe on this manual action.
- HOST_ONLY requires loopback and enforceable host storage. An explicitly trusted legacy origin works under HOST_LAN_VPN after the operator verifies its deployment. A local API may use network storage. The existing G26 service needs no changes.
- LOCAL keeps inference local. Authorized queries can reach private network sources. FRONTIER and AUTO retain their existing outbound authorization and privacy behavior.
- Bounded retrieval preserves partial outcomes, title candidates, no_fulltext, source locators, revisions, metadata-only records and historical evidence. Phase reporting separates retrieval from independent verification.
- Startup, /version, /help and configuration use local build information. Publication time remains unknown when unavailable. Installation time never substitutes for publication time.

## Limits

An earlier 35B response treated a link to Wikidata as a source label. The updated KKM instruction distinguishes links, identifiers and publication claims. The focused rerun passed. Model attribution can still be wrong. Check the displayed evidence. A manual probe can time out on a busy server. Whole-host WAN isolation and the new Core GPU generative test remain unverified.

## Installation

Use the [versioned installation guide](INSTALL-v9.7.4.md). The CPU, GPU and UMA profiles share one runtime archive. Optional KKM is separate. The portable Windows source kit supplies native title and fulltext search. Existing full services retain their additional branches. Keep third-party binaries, corpus rights and service credentials separate.
