# G23 v9.7.4.1 remediation · Stage A · MS1 DEV

Local acceptance record, 27 December 2026. Base distribution 2d1a59a59b81d1fd3c7c2445053d7365503dde1c. Runtime identity remains v9.7.4 pending release preparation. No live service or installation change.

| Gate | Implementation and evidence | Result |
| --- | --- | --- |
| R01 | Optional POST /v0/evidence and legacy exact search, confirmation and read. Real one-ZIM Mars transport parity and live G26 reads. | PASS |
| R02 | Extractive section fragments. Planner and synthesis receive compact text and locators. The host retains hashes, edition, representation, origin, catalog revision, link targets and coordinates. | PASS |
| R03 | Single local plan chooses NONE, article evidence or another enabled branch. Explicit FRONTIER retained one remote invocation, no KKM dispatch. | PASS |
| R04 | Entity and missing facts are separate validated arguments. Natural questions below had no explicit source instructions. | PASS |
| R05 | Section reading, internal link selection, bounded reformulation, repeated-plan suppression, partial retention and early stop. | PASS with coverage limitations |

## Contract

The portable service advertises evidence=kkm.evidence/1 in health. Its v0.1.0 envelope accepts q (exact entity), need (information need), language, limit and the existing scoped edition filters. It returns fragments with section, paragraph, normalized-text offset, links, original extracted wording, locator and provenance. The bridge defaults to eng unless the host binds a different language. One shared parser is included by the portable builder. No extra inference process, package installation, cache service or model is required.

The old title operation remains callable for compatibility. Adaptive Wikipedia plans use KKM_EVIDENCE exclusively. Each G26 round below issued four POSTs, in order, over the existing explicitly trusted HOST_LAN_VPN binding. No request fetched a canonical web URL.

1. /v0/health checked service, revision and authority.
2. /v0/knowledge used q from the table, sources=[wikipedia], language=eng, interpretation.mode=raw, max_editions=5 and limit=8 for candidate discovery.
3. /v0/wikilookup used action=accept with the returned lookup identifier and exact canonical article. Ambiguous or mismatched identities cannot authorize a read.
4. /v0/retrieve used the confirmed locator, scope.edition_ids bound to that edition, form=raw and max_bytes=1048576. The bridge checked the returned locator and raw hash. All twenty HTTP operations returned complete envelopes at revision 3. Nested search coverage was incomplete, so each turn correctly retained PARTIAL. A coverage limitation does not require repeating an answered query.

Independent comparisons can pair two titles with ;; within the same branch, deadline and passage limit. Dependent reads remain ordered. The host retains the complete selection for synthesis. Later planner rounds use the stable instructions and question prefix, prior plans, previous outcome, recent passage text and internal links. Links are untrusted title hints, never arbitrary fetch targets. The need-match signal is a lexical stopping heuristic. It cannot verify factual correctness. Timeouts, unproductive plans, duplicate results, admission limits and two successive misses bound further work.

The interactive budget is 600 seconds across planning, retrieval, remote handoff and generation. Retrieval reserves 60 seconds for synthesis. Provider ceilings still apply, including 45 seconds per evidence operation and the existing FRONTIER call limit. The limit is cooperative for process startup, synchronous host work and cleanup. Ten KKM rounds are the maximum. No backend KV-cache changes. No change to G2 arbitration or privacy policy.

## Live observations

Isolated Windows PowerShell 5.1 sessions used the MS1 35B UMA model, 16384 context, Thinking and Streaming off, separate disposable data, and all five switches enabled for evidence cases. The DEV harness supplied natural questions at the CLI input boundary and observed API arguments, phases and delivered answers. No model or retrieval response was stubbed. Times are individual warm observations, including turn handling but excluding application startup. Tokens are backend input/output counts, including structured output. Each plan had a 512-token ceiling. Local answer allocation was 4096. No evidence drops.

| Search entity and planner need | Admitted article coordinates | HTTP ms in order |
| --- | --- | --- |
| Bratislava · bordering countries and river flowing through the city | Lead p45 | 141 / 2313 / 187 / 141 |
| Ždiar · location description; first written mention date | History p22, Lead p21 | 140 / 735 / 203 / 172 |
| Concorde · reasons for retirement and date of final flight | Infobox p14, Retirement p96 | 156 / 1812 / 188 / 109 |
| John of Salisbury · biography and duties of a ruler | Lead p10, internal link to Policraticus | 203 / 984 / 297 / 156 |
| Policraticus · duties of a ruler | Lead p1, Monarchy p12 | 47 / 953 / 360 / 140 |

| Question | Plan or remote tokens | Local synthesis tokens | Prefill seconds by call | Turn seconds |
| --- | --- | --- | --- | --- |
| Which two countries border Bratislava, and what river flows through it? | 244/59 | 1994/50 | 0.3484, 0.8061 | 9.105 |
| Where is Ždiar and when was it first mentioned in written records? | 245/57 | 2028/298 | 0.3494, 0.9108 | 14.100 |
| Why was Concorde retired and when did it make its final flight? | 245/59 | 2035/125 | 0.3495, 0.8699 | 10.574 |
| Who was John of Salisbury, and what did he write about the duties of a ruler? | 248/57, 503/57 | 2301/197 | 0.3486, 0.5469, 1.1975 | 15.709 |
| FRONTIER · capital of Slovakia, one sentence | Codex 22866/12 | 1516/33 | unavailable, 1.5462 | 11.723 |

Answers in brief, with their limits:

- Bratislava borders Austria and Hungary. The Danube flows through it.
- Ždiar is in Poprad District, Prešov Region, northern Slovakia. The article gives 1409 and the earlier name Stragan. The model joined those details more tightly than the excerpt warrants.
- Concorde faced higher maintenance costs, reduced passenger numbers after the crash and weaker demand after September 11. Last commercial flight 24 October 2003. Final flight to Bristol Filton 26 November 2003.
- John was an English author, philosopher, diplomat and bishop of Chartres. The linked work describes reverence for God, love of subjects, self-discipline and instruction of ministers. The model's superlative about his most famous work was not established by these excerpts.
- FRONTIER returned Bratislava. Remote handoff took 8.1183 seconds, local synthesis 2.6055 seconds. Codex reports provider-wide usage. Web access remained unknown.

The ordinary LOCAL control requested a single word, Ready. With retrieval disabled, v9.7.4 and Stage A both used one model call, 1558 input tokens and zero KKM requests. Output was 26 and 30 tokens respectively, at 3.675 and 2.479 seconds. Enabled NONE added one 237/13 planner call but no retrieval, with unchanged 1558-token synthesis input and 3.759 seconds total. These samples do not establish throughput or a speedup.

## Regression scope

Test-G23StageA.ps1 checks the planner, deadline propagation, unchanged prefix, compact views, provenance, reformulation and duplicate suppression. Test-LfoKkm.py covers scope denial, confirmation mismatch, extraction and a parallel timeout with one retained result. Test-KkmPortable.py exercised a newly built isolated source kit and a single real ZIM. G11 planning (40), structured planning, adaptive retrieval (36), evidence envelope (19), context budget (41), offline FRONTIER (113), G23 M06/UIx (33), grounding, host, UMA and L0 stage-source tests passed. The old L0 test expected a top-level final while loop. It now locates the unique chat loop inside cleanup handling, as the L4 test already does.

Early exploratory runs exposed a title polluted with question terms, omitted infobox dates and a table-of-contents hit instead of the relevant Monarchy passage. Typed entity fields, infobox extraction and content ranking corrected these cases. No general scientific validation is claimed. Full sanitized observations are kept in the local DEV report Stage-A-results.json, outside Git. The report excludes transient lookup IDs, credentials, private paths and memory.

Design references: [RECOMP](https://arxiv.org/abs/2310.04408), [EXIT](https://arxiv.org/abs/2412.12559), [Adaptive-RAG](https://aclanthology.org/2024.naacl-long.389/), [RAGCache](https://arxiv.org/abs/2404.12457) and [LLMCompiler](https://arxiv.org/abs/2312.04511). These informed passage selection, adaptive depth, prefix stability and independent work scheduling. No research framework was added.

Stop at Stage A. R06–R08, Core 4B, release preparation and production acceptance remain pending.
