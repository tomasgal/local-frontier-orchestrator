# Semantic fidelity in neural–symbolic knowledge workflows: the Shishuo case study

**Exploratory qualitative research report with descriptive quantitative results**  
**Research period:** 1–5 December 2026  
**Status:** completed exploratory case study through Shishuo v6.2b, extended with editorial screening (pilot and SR2) and selected source-grounded follow-up; independent semantic validation and cross-corpus replication remain open.  
**Reference platform:** MINISFORUM MS-S1 MAX, AMD Ryzen AI Max+ 395, Radeon 8060S integrated GPU, 128 GB unified memory.  
**LFO reference release:** [v9.7.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.1).

## Abstract

This case study examines the preservation, loss and transformation of meaning in a local language-model-assisted knowledge extraction and retrieval workflow. A Slovak translation of the classical Chinese anecdote collection *Shishuo Xinyu* (世說新語) was processed into evidence-linked candidate claims, audited, consolidated, represented as a graph, materialized in SurrealDB and queried through the Shishuo command-line interface (`shi`). Selected retrieved results were subsequently interpreted by the local LFO runtime. The research proceeded iteratively: operational expectations were confronted with observed outputs, counterexamples motivated bounded changes, and earlier attempts were preserved for replay. The consolidated corpus contains 1,130 anecdotes, 9,591 original claim records, 21,022 graph nodes and 69,260 graph edges. The analysis identifies divergence between verbal and formal representations, schema-related unsupported comparisons, uncertainty in entity resolution, failures of transport fidelity, and retrieval-dependent interpretation errors. These observations support a research perspective in which epistemic performance is a property of the coupled information-processing system rather than of the language model alone. The study establishes local engineering feasibility and documents falsifiable, case-specific findings; it does not establish historical truth, population-level extraction accuracy, causal effects of individual interventions or generalization across books.

**Keywords:** semantic fidelity; evidence provenance; knowledge graphs; qualitative case study; neural–symbolic systems; iterative falsification; epistemic mediation; digital humanities.

## 1. Research scope and methodological position

The initial [semantic edge extraction experiment](SHISHUO_SEMANTIC_EDGE_EXPERIMENT.md) asked whether a local language model could extract evidence-linked representations of historical narrative while preserving argument identity, direction, modality, polarity and attribution. The present report extends that question to the entire information-processing chain: what happens to meaning when an interpretation is formalized, verified, serialized, stored, retrieved and interpreted again?

This is a **qualitative-dominant exploratory case study**, informed by qualitative textual and semantic analysis, iterative engineering experiments and descriptive quantitative summaries. Textual analysis is not intrinsically qualitative: textual corpora can also be studied quantitatively or using mixed designs. Here the primary analytical concern is the meaning of particular statements and the mechanisms of their transformation; counts describe the distribution of records and model decisions rather than substitute for interpretation. The study does not claim a formal mixed-methods integration design, a preregistered confirmatory experiment, independent human coding or qualitative saturation.

The working edition, *Nové rozprávania zo sveta*, comprises 36 Markdown chapters and 1,130 numbered anecdotes, with narrative and editorial material distinguished. The translation is the evidential reference for the extraction experiment. Neither the accuracy of the translation relative to the classical Chinese original nor the historical truth of the narratives is established by this study.

The units of analysis differ by stage: source paragraphs, local entity mentions, candidate claims, audit decisions, identity pairs, graph records, retrieval bundles and model answers. Their counts must not be treated as interchangeable sample sizes. Claims within an anecdote and repeated references to the same person are dependent observations.

### 1.1 Scientific inquiry during iterative implementation

The development process was scientifically informative insofar as it exposed operational hypotheses to possible failure. For example, the expectation that a structurally valid record preserved the meaning of a passage was contradicted by a record with an inverted polarity. The expectation that correct database counts implied preservation of identifiers was contradicted by a transport probe and exhaustive record comparison. The expectation that a model-supported claim could safely be treated as an established historical fact was not accepted: support remained an attributed, provisional judgment.

Local falsification in this report means rejection of a specified expectation by an identifiable counterexample under the observed conditions. A successful replay or technical acceptance test corroborates the tested contract within its scope; it does not verify a general scientific theory. Some expectations were formulated or sharpened after failures were observed. The resulting evidence is exploratory rather than confirmatory.

The iterative progression may be interpreted as an attempt to approach an **informational optimum**: preserve relevant source meaning and evidential distinctions while reducing unsupported additions, omissions, referential ambiguity and representation errors. This is a regulative objective, not a measured scalar optimum or a proof of convergence. Greater coverage can trade off against precision, interpretability, latency and context size. No single objective function or globally optimal representation was demonstrated.

## 2. Procedure and audit trail

The main local model family was Qwen3.5-35B-A3B Q8 through Ollama, using a 16,384-token context and disabled thinking in the direct extraction harness. Interactive LFO tests used its existing runtime and LOCAL routing. Most extraction, identity assessment and verification were performed by the direct companion harness, not by an integrated knowledge-provider feature in LFO. The final consolidation also includes explicitly recorded GPT-assisted editorial reconstruction of residual cases; it must not be characterized as an entirely automatic Qwen extraction.

The workflow was:

1. Segment the source and preserve evidence locators and source hashes.
2. Extract local entities, followed by relations, events, concepts and attributed evaluations.
3. Validate structure and replay rejected outputs; correct validator defects before requesting additional inference where possible.
4. Investigate candidate identity matches against historical profiles and preserve unresolved or competing hypotheses.
5. Audit the original structured claims against the source, then generate separately labelled repair decisions for selected problematic evaluations.
6. Build a deterministic graph without overwriting original claims or merging identities automatically.
7. Import the graph into SurrealDB 3.3.0; compare materialized records with the frozen source and repair transport discrepancies.
8. Execute deterministic retrieval and network analysis through `shi`; import selected evidence bundles into LFO and examine the resulting answers.

The analytical procedure for this report is retrospective inspection of recorded failure cases, paired representations, audit ledgers, consolidation manifests, graph summaries and operator-reported console results. Case selection is purposive and diagnostically motivated, not a random sample. The thematic categories below are interpretive classifications developed during the work; they are not independently coded qualitative findings with an established inter-rater reliability statistic.

## 3. Development trajectory and bounded observations

| Stage | Observed outcome | Methodological interpretation |
|---|---|---|
| v4–v5.2 pilots | Early structurally valid outputs still contained incorrect endpoints and incomplete semantic evidence. A validator rejected redundant aliases within a single entity. | Structural validity and semantic adequacy require distinct criteria. |
| v5.1 replay | 15/15 previously rejected phase-one attempts, covering 12 unique stories, passed after a deterministic validator correction. | The original rejection mechanism was falsified for these inputs; no new model inference was needed for replay. These were not 15 complete graph records. |
| v5.2–v5.4 full-corpus consolidation | 1,032 original structurally accepted records, 79 additional recovered records, and 19 GPT-assisted source-based editorial reconstructions; 1,130 records in the final manifest. | Full structural coverage is achievable by iterative repair, but is not a measurement of semantic recall. Preserve provenance for each strategy. |
| v5.5–v5.6g | Identity inventory and 1,605 assessed mention–profile candidate pairs; competing and unresolved identities retained. | Identity resolution is an evidential decision, not a string-equivalence operation. |
| v5.7b–v5.7e | All 9,591 baseline claims received model audit decisions. Targeted evaluation repair retained 254 unreviewed replacement candidates. | Audit can expose semantic defects, but shares potential model errors and is not independent validation. |
| v5.8 | Deterministic construction of a graph with 21,022 nodes and 69,260 edges; no automatic merges or replacements. | A graph can preserve the history of competing claims rather than assert every edge as fact. |
| v6.0–v6.0a | Initial materialization exposed identifier/payload transport discrepancies; exhaustive post-repair comparison reported zero remaining payload or physical-link mismatches. | Structural and transport integrity are independently testable. |
| v6.1–v6.2b | Live retrieval, typed relations, attributed evaluations, path analysis and centrality; selected LFO interpretation tests passed or partially passed. | Accurate deterministic retrieval is necessary but does not guarantee accurate generative interpretation. |

Negative and partial outcomes are substantive evidence, not merely engineering noise. For example, an early evaluation schema failed to distinguish historical analogy from comparative judgment. Revising the schema and retaining both original and proposed representations made the failure mechanism inspectable without retroactively erasing it.

## 4. Qualitative findings

### 4.1 Divergence between verbal and formal representations

A model can produce a source-consistent verbal description while emitting a contradictory formal proposition. In anecdote 1.1, claim `r002`, the verbal extraction describes the chief secretary objecting to Chen Fan's proposed course of action. The structured predicate is `opposed`, but its polarity is `negated`. Under the defined contract, this represents the absence of opposition. The audit identifies the polarity conflict using paragraph P2.

The observation is divergence between two externally observable model outputs. It does not establish that an internal mental representation or hidden reasoning process was correct. A provisional analytical label is **semantic representation divergence**.

The implication for a mediator is direct: evaluating the quality of an explanatory sentence cannot substitute for validating the structured signal that actually drives a decision.

### 4.2 Schema pressure and unsupported semantic commitments

The original evaluation schema required a comparator in circumstances where the narrative expressed praise, respect, analogy or an open question. In anecdote 1.1, claim `v001`, Chen Fan invokes King Wu's respectful conduct towards Shang Rong as an example. The formal extraction instead attributes a superiority judgment between those historical figures to Chen Fan. The source does not establish that comparison. The model audit marks it unsupported; the subsequent repair decision records `no_grounded_replacement`.

The concentration of audit failures in evaluations, together with the nature of the repair candidates, is consistent with the hypothesis of **schema-induced unsupported commitments** (also a possible form of ontology-induced hallucination). This is a mechanism hypothesis, not a demonstrated causal effect of the schema. Claim difficulty, prompt design, model behavior and verifier bias are competing explanations. A cross-corpus, controlled schema comparison is needed to isolate them.

### 4.3 Modality, polarity and attribution are independent semantic dimensions

In anecdote 1.1, claim `r001`, the relation `visited` is affirmed but marked `intended`. Paragraph P1 establishes an intention to visit Xu Zhi, not the completion of a visit. Correct interpretation depends on combining the predicate with its modal scope.

Similarly, the predicate `inferior` is not a negated `superior` assertion: a positive assertion of inferiority is distinct from denying superiority, which may also admit equality or other interpretations. An attributed comparison is a statement made by an evaluator, not an endorsement of that evaluation by the extracting system.

These distinctions matter beyond historical texts. A human–AI interaction may contain proposals, hypothetical premises, refusals, requests, reported statements or preferences. Collapsing them into unqualified facts can change the epistemic status of an entire downstream decision.

### 4.4 Identity resolution requires explicit uncertainty

Courtesy names, titles, anonymous participants, variant labels and homonyms complicate aggregation across anecdotes. Of 1,605 candidate mention–profile pairs, 934 remained unresolved; four mentions received model support for multiple competing profiles. A positive candidate decision therefore cannot be treated as a uniquely identified person.

Even the subsequent network results use exact primary-name groups rather than globally resolved identities. This can both fragment a person into multiple nodes and collapse different people sharing a label. Identity uncertainty must remain visible in any interpretation of graph topology.

### 4.5 Audit support is itself an attributed claim

The verifier can identify mistakes, reproduce them or add a new interpretive error. For example, anecdote 12.6, claim `v001`, represents an attributed judgment that one emperor does not fall short of another as `equal`. On an ordinary ordering interpretation, not falling short is compatible with equality or superiority. The audit's acceptance of equality is therefore a candidate case of semantic strengthening, requiring closer contextual review.

This is not evidence that the full set of supported claims is unreliable, nor does the example establish the rate of verifier error. It establishes why a model verdict should retain provenance and remain open to counterevidence.

### 4.6 Transport integrity and semantic integrity are distinct

During the SurrealDB import, the tested JSON-RPC variable transport exhibited unintended interpretation or truncation of some colon-containing textual identifiers. Correct record counts and preserved physical links coexisted with incorrect logical payloads.

A literal-transport probe and subsequent exhaustive comparison enabled deterministic repair. The reported repair affected 21,020 records; after repair, the audit reported zero payload mismatches, zero physical-link mismatches and three successful sample native traversals. The existing graph was repaired without new language-model inference or automatic identity merging.

The result is scoped to the particular transport and version used; it is not a general claim about the reliability of SurrealDB. Nor is the sample traversal check an exhaustive test of all possible graph queries.

Four distinct properties emerge: structural validity, transport fidelity, referential integrity and semantic fidelity. Passing one does not entail passing another.

### 4.7 Retrieval-dependent interpretation and context interference

In the v6.1 to v6.1a comparison, the same local model received more complete formal fields, audit explanations and a revised prompt. The earlier export produced a successful intention interpretation, a failed polarity interpretation and a partially correct comparison explanation. With the revised bundle, all three diagnostic answers passed the targeted review.

Because several input variables changed together and the cases were adaptively reused, this is a successful integration test, not a causal demonstration of the advantage of structured retrieval. The audit explanation can also supply the answer, limiting claims about independent model reasoning.

The later evaluation and centrality queries exposed additional errors. Qwen reproduced the ten supplied comparison records and their roles, yet confused audit explanations with editorial notes, conflated inferiority with negation and cited a story absent from the current retrieval bundle. A subsequent prompt explicitly addressed these distinctions. The centrality response retained an unsupported reference to anecdote 1.1 and confused degree with frequency of occurrence, and high betweenness with necessary connectivity. Some earlier distinction errors were no longer present.

The repeated out-of-bundle reference is consistent with interference from earlier conversational context, but its mechanism was not isolated. A graph-aware retrieval pipeline can return correct records while the generation stage introduces an unsupported source attribution.

## 5. Descriptive quantitative findings

### 5.1 Claim audit

The v5.7e ledger contains 9,591 original claim records. Recounting its decisions gives:

| Claim type | Total | Supported | Unsupported | Contradicted | Ambiguous | Supported share |
|---|---:|---:|---:|---:|---:|---:|
| Relations | 3,169 | 2,436 | 618 | 115 | 0 | 76.9% |
| Events | 4,001 | 3,564 | 393 | 41 | 3 | 89.1% |
| Evaluations | 552 | 127 | 407 | 18 | 0 | 23.0% |
| Concepts | 1,869 | 1,598 | 262 | 9 | 0 | 85.5% |
| **Total** | **9,591** | **7,725** | **1,680** | **183** | **3** | **80.54%** |

These are model-audit verdict distributions, not precision, recall, accuracy or historical truth rates. The audit assessed existing claims; it did not enumerate every proposition omitted by the original extraction.

Most frequent issue labels were modality (839), predicate (532), comparison target (395), participant (319), source basis (310), comparison (288), polarity (224) and description (205). Multiple labels can apply to one record. The figures describe recorded audit issues, not independently established error prevalence.

Among the 426 targeted evaluation repair cases, 425 decisions were retained and one remained technically open. The dispositions were 154 no grounded replacement, 132 non-comparative evaluations, 75 comparative judgments, 45 analogies, 17 ambiguous and two comparison questions. The 254 positive replacement candidates remain unreviewed; none automatically superseded its baseline claim.

### 5.2 Identity assessment

The inventory contains 4,482 local entity records, including 4,103 person mentions. The 1,605 assessed identity candidate pairs concern 1,516 distinct mentions and 52 reference profiles, including two competing profiles.

| Model outcome | Candidate pairs |
|---|---:|
| Supported match | 568 |
| Unresolved | 934 |
| Not a match | 96 |
| Technically rejected | 7 |
| **Total** | **1,605** |

The unresolved share of 58.2% describes model abstention in this candidate-selection process. Its calibration cannot be inferred without independent identity judgments, including cases outside the candidate set. Reference profiles also differ in evidential completeness. No automatic global merge was performed.

## 6. Graph representation and network analysis

### 6.1 An evidence-linked claim graph

The frozen graph has 21,022 nodes and 69,260 edges. Its node inventory includes 1,130 anecdotes, 3,591 evidence paragraphs, 4,482 mentions, 9,591 original claims, 1,605 identity candidates, 425 repair decisions, 52 historical profiles, 131 external reference claims, 11 external sources and four prior identity-registry entries.

The graph is a **provenance-aware candidate claim graph**. Claim nodes connect to their arguments, source paragraphs, audit evidence and candidate repairs. Provenance and disposition determine how a claim can be used; physical existence in the database does not confer truth. Historical reference material is a separate evidential layer rather than an automatic correction of the narrative.

The graph can thus represent an assertion, a rejection of that assertion and a possible revision simultaneously. This is relevant to non-destructive belief revision and epistemic observation, although the study does not implement or validate a general belief revision calculus.

### 6.2 Association versus semantic linkage

The live `shi` analyses produced two exploratory undirected projections:

| Projection | Exact-name vertices | Distinct undirected edges |
|---|---:|---:|
| Co-occurrence | 800 | 2,457 |
| Filtered semantic relations | 407 | 505 |
| Visits only | 134 | 125 |
| Speech relations only | 229 | 239 |

The semantic relation projection includes model-supported, affirmed, stated or reported narrative person-to-person claims, excluding the generic `other` predicate. It does not include every kind of semantic dependency, and reported statements do not establish historical events.

Xie An and Ji Kang are adjacent in the co-occurrence projection because both appear in anecdote 9.67. In the filtered semantic projection, the reported shortest path contains five hops:

`Xie An — Liu Tan — Wang Da — Wang Yan — Shan Tao — Ji Kang`

The individual edges are associated with distinct anecdote and claim identifiers. This contrast demonstrates that graph topology is conditional on the relation definition. It does not establish a chronological chain of personal encounters, transitive entailment of acquaintance or a more accurate historical social network.

Degree counts distinct neighboring names, not the number of appearances in the text. In the semantic projection, Xie An has degree 29, Huan Wen 26 and Wang Yan 13; Wang Yan has the highest observed normalized betweenness (0.146333), followed by Wang Dun (0.139541) and Xie An (0.120377). Betweenness concerns shortest-path participation, not necessarily articulation points or historical information flow. Edges retain distinct-story weights; the reported path and betweenness calculations use unweighted hops. Normalization uses the relevant projection's vertex set, and disconnected pairs contribute zero to betweenness.

Separate projections offer a means to investigate multiplex literary networks, but differences also reflect extraction coverage, filtering, identity ambiguity and narrative selection. These measurements are not population estimates or evidence of actual social influence. No comparative claim about embedding-based RAG or alternative databases is supported by this case study.

## 7. Synthesis: semantic fidelity across information interactions

The observed failure mechanisms can be organized by the transformation at which they become visible.

| Interface | Representative failure | Local test or response |
|---|---|---|
| Source → interpretation | Omitted participants or commitments | Source-linked qualitative comparison |
| Interpretation → formal representation | Inverted polarity; unsupported comparator | Compare verbal and formal outputs against the same evidence |
| Candidate → verification | Correlated or strengthened interpretation | Preserve verdict and reasoning; independent reference judgment in future |
| Identity → graph aggregation | Ambiguous or competing identities | Retain candidate links and abstention rather than merge |
| Serialized record → storage | Identifier/payload mismatch | Exhaustive equality audit and deterministic repair |
| Stored graph → retrieval | Missing modality, role or evidence context | Bounded, complete evidence bundle; explicit coverage |
| Retrieved evidence → answer | Stale citation or misinterpreted metric | Check against the current evidence set and the metric definition |

This analysis suggests that the relevant unit of evaluation is the coupled model, representation, storage, retrieval and decision system. It is compatible with a distributed-cognition perspective in which functional performance depends on information interactions among components. It does not establish an account of consciousness, internal cognition or the validity of any particular theory of extended mind.

An important methodological advantage is that some failures can be located and repaired without another inference. Deterministic replay can help distinguish a validator defect from a model defect. However, successful replay of adapted development cases is not independent evidence of general semantic performance.

## 8. Transfer to LFO and future research

The case motivates three transferable research requirements for LFO: preservation of the meaning of explicit intermediate outputs, deterministic replay of decision mechanisms, and preservation of polarity, modality and attribution. A generic knowledge-provider contract can additionally expose typed, bounded retrieval with source evidence, provenance, scope and provisional status, while keeping external corpora separate from user memory. These are design implications, not claims that the v9.7.1 release already provides an integrated Shishuo adapter or improved G2 efficacy.

The next major research question is **transferability across books**, not simply further optimization on Shishuo. Repetition on the existing corpus remains valuable for regression checks and local mechanism diagnosis, but cannot resolve dependence on one translation, genre, collection or editorial convention.

A subsequent comparative study should freeze the revised representation and extraction/verification protocol before processing several independently selected books, preferably spanning contrasting narrative and discursive forms, different entity distributions and, where feasible, different source or translation conditions. Corpus selection, units of analysis, annotation guidance and outcome criteria should be specified before examining results. Include a reference sample independently annotated for semantic accuracy, omissions, uncertainty and provenance; split development and evaluation at the work or episode level as appropriate, not by randomly distributing interdependent claims. Preserve disagreement and negative cases.

The principal tests would be:

- Does verbal–formal divergence recur across works and genres?
- Do alternative, less restrictive evaluation schemas reduce unsupported commitments without reducing valid coverage?
- Does structured evidence improve answer fidelity relative to text-only and verbal-extraction baselines, with and without audit explanations?
- Does conversational history introduce out-of-bundle citations when the question and retrieval evidence are fixed?
- Do identity ambiguity, modality, attribution and provenance failure modes recur under different textual conditions?

The first two questions concern mechanisms across books; the latter questions can be studied in paired ablations within each independently selected work. Model comparisons and additional hardware profiles should be separated from representation effects. Report book-level outcomes and heterogeneity rather than treating thousands of dependent claims from one work as thousands of independent replications. Larger-scale statistical inference, sample size and confirmatory criteria remain to be designed.

Transfer to longitudinal human–AI dialogue analysis, including the proposed HACD research described in the [companion experiment](SHISHUO_SEMANTIC_EDGE_EXPERIMENT.md), requires additional units, temporal order, speaker attribution, revisions, counterevidence and appropriate consent/privacy safeguards. Literary corpus processing is a methodological precursor, not proof of bias-detection validity or causal human debiasing.

## 9. Limitations and scientific status

- A single source collection in one working translation was used; independent cross-corpus replication is absent.
- Iterative, adaptively selected diagnostic cases and model-assisted editorial repairs limit confirmatory interpretation. No independently annotated gold standard, formal inter-rater analysis or blinded independent qualitative assessment was completed.
- The model verifier may share errors with the extractor. Audit decisions do not measure extraction recall and are not ground truth. The reference profile sources are heterogeneous in completeness.
- The full numerical inventory describes the processed artefacts. It does not estimate an independent population error rate, prove semantic convergence or establish causality.
- Graph projections operate on provisional exact-name groupings and restricted predicates, without verified global identities or temporal constraints.
- Local logs and archived artefacts are not publicly released; third-party reproducibility of the exact results therefore remains limited. The published report provides traceable stage identifiers and selected content fingerprints, not an independently executable replication package.
- Interactive performance measurements from the final tests were affected by concurrent image generation and are intentionally excluded from comparative latency or throughput conclusions.
- No literature review establishing novelty was conducted for this report. The thematic labels are descriptive working terms, not claims of newly discovered phenomena.

## 10. Conclusion

The Shishuo project demonstrates a feasible evidence-linked neural–symbolic workflow for a complete literary collection and provides diagnostic evidence that meaning can be altered at multiple interfaces independently of structural validity. Its principal scientific contribution at this stage is the documented process of exposing assumptions to counterexamples, preserving the resulting evidence, and refining operational representations and tests. The resulting graph and CLI are enabling instruments for further research.

The study supports a methodological distinction between technical integrity, source-faithful representation, evidence coverage, audit judgment and answer quality. It establishes specific failures and successful local remedies; it does not establish that a knowledge graph makes a model generally more truthful. Generalization requires further books and independently assessed cases. The case is best treated as a completed exploratory phase that informs a prospective comparative research programme.

## 11. Editorial screening and source-grounded follow-up (5 December 2026)

### 11.1 Research question and design

A subsequent application investigated whether knowledge-graph anomalies can identify passages requiring revision of the Slovak translation or its editorial apparatus. A defect in an extracted proposition is not, by itself, evidence of a defect in the source text. The first pilot comprised 24 purposively selected anecdotes, including two comparison cases without the selected audit flags. Prompts supplied the Slovak text and model audit material. The revised SR2 experiment comprised 301 independently specified review tasks across 271 distinct anecdotes: A (60 identity cases), B (137 semantic/philological anomalies), C (104 candidates for editorial enrichment). A omitted prior identity verdicts; B supplied formal claims but withheld prior audit judgments and reasons; C used source-text indicators rather than earlier model verdicts. B included six supported-claim comparison cases, not independently established negatives. Tasks were imported into the existing LFO v9.7.1 chat using LOCAL routing and flat-file exports. No integrated Shishuo knowledge provider, new release or enforced turn-level memory isolation was used. The output contract requested a short verdict, source locator, verbatim evidence and a reason or review question. Selection and prompt framing changed between rounds, so the comparison is exploratory and confounded, not a paired causal experiment.

### 11.2 Descriptive results and contract fidelity

All 24 pilot responses were exported; 10 passed the pilot's format checker and 14 required review. Verdicts: CHECK_NOTE 19, CHECK_TRANSLATION 4, CHECK_IDENTITY 1. No response selected GRAPH_ONLY, NO_ISSUE or UNCERTAIN. Both unflagged comparison cases received CHECK_NOTE.

All 301 SR2 responses were exported. Recounting the principal verdicts from raw responses after normalizing formatting gives:

| Track | Tasks | KEEP | GRAPH_ONLY | CHECK_IDENTITY | ENRICH | CHECK_NOTE |
|---|---:|---:|---:|---:|---:|---:|
| A: identity | 60 | 52 | 0 | 8 | 0 | 0 |
| B: anomalies | 137 | 44 | 92 | 0 | 0 | 1 |
| C: enrichment | 104 | 98 | 0 | 0 | 6 | 0 |
| Total | 301 | 194 | 92 | 8 | 6 | 1 |

Only 15/301 (4.98%) SR2 answers proposed an editorial review or enrichment; 286/301 indicated no change to the text or a graph-only correction. No CHECK_TRANSLATION verdict occurred. These are output classifications, not validated editorial accuracy. The unchanged comparison cases all received KEEP in track B; this does not establish specificity.

The raw collector marked all 301 SR2 responses REVIEW_REQUIRED: all omitted the expected initial task identifier, 96 had missing/duplicate END markers, and 52 were flagged for non-verbatim quotations. These counts describe the collector's diagnostics and overlap; missing fields and markup can affect the latter checks. Recovery of a main verdict does not make the entire output schema valid. Deterministically assigning known task IDs and source locators at the runtime boundary would avoid unnecessary generation of metadata; exact-quote checking should remain separate from semantic support.

### 11.3 Qualitative counterexamples

The initial pilot's case 1.1 correctly reasoned that a negated opposition relation was a graph error, yet issued CHECK_TRANSLATION. In SR2 the same diagnostic case received KEEP despite the explicit polarity discrepancy. In 9.15 the model proposed a correction that misidentified the participant whose foot was stepped on. In 2.33 the model confidently distinguished the inflected Slovak surface form of Wang Dao from the same historical person mentioned in dialogue. The classical narrative and commentary support coreference to Wang Dao (王導). In 24.12 the first pilot denied a name's occurrence despite its presence in the narrative. These cases distinguish label–rationale inconsistency, evidence omission, false negative detection, morphological normalization and unauthorized revision. They motivate a hypothesis of audit-framing-induced defect seeking, as well as an opposing risk of excessively conservative KEEP decisions. No rate of false positives or negatives can be estimated without independent reference annotation and matched prompts. The change in verdict distribution does not establish causation, general model improvement or G2 efficacy.

### 11.4 Frontier-assisted philological follow-up

Selected cases were checked against public digitized Chinese texts and biographical references, reusing historical research from the earlier identity phase. This follow-up was performed by the external assistant, not by LOCAL LFO and not as a controlled model comparison. It yielded a separate, unpublished working editorial copy with 13 bounded changes to modern editorial notes, covering 13 anecdotes, and a 53-profile working name index (52 existing reference profiles plus Liu Linzhi). The index preserves evidence status and does not resolve every occurrence. The 36 chapter files and 1,130 anecdote identifiers are retained; a deterministic comparison excluding the modern note lines confirms no narrative changes. The published edition and frozen graph are unchanged. Authorial review remains necessary; no complete collation of every passage against the published PDF or a critical Chinese edition has been performed.

Representative source-grounded decisions:

- Distinguish Wang Cheng 王澄 (Pingzi 平子, Aping 阿平) from Wang Cheng 王承 (Anqi 安期); add character-level identifiers in notes to 5.31, 8.51, 9.15, 26.6 and 31.2. The relevant biographies are in *Jin shu* [43](https://zh.wikisource.org/wiki/晉書/卷043) and [75](https://zh.wikisource.org/wiki/晉書/卷075). Wang Shu's parentage is explicit in the latter. The note to 31.2 additionally corrects a Slovak grammatical defect.
- In 2.33, [Yanyu 33](https://zh.wikisource.org/zh-hant/世說新語/言語), preserve grammatical inflection and clarify that the host and the person invoked by Gu He are Wang Dao. The cited Deng Can *Jin ji* supports the identification. In 5.53 clarify that Anshi 安石 and Sikuang 思曠 designate Xie An and Ruan Yu, respectively, not Liu Tan ([Fangzheng](https://zh.wikisource.org/zh-hant/世說新語/方正); [Jin shu 49](https://zh.wikisource.org/wiki/晉書/卷049)).
- In 23.38, the *Zhongxing shu* as quoted in the [Rendan commentary](https://zh.wikisource.org/zh-hant/世說新語/任誕) identifies Liu Linzhi 劉驎之 with the alternate name 遺民; distinguish this occurrence from Pei Wei 裴頠, courtesy name 逸民 ([Yanyu 23](https://zh.wikisource.org/zh-hant/世說新語/言語)). This does not resolve every historical occurrence of Liu Yimin. In 25.3 add the two characters 周 and 群 to explain the name-based wordplay ([Paidiao 3](https://zh.wikisource.org/zh-hant/世說新語/排調)).
- In 2.13 and 2.22, distinguish Liu Xiaobiao's commentary from the narrative and name the *Wei shu* (魏書), *Mengzi* and the alternate attribution to Hua Lingsi ([Yanyu](https://zh.wikisource.org/zh-hant/世說新語/言語)). In 19.18 identify the Zhou genealogy 周氏譜 as the cited alternative to the concubine account; in 19.20 preserve the commentator's suspicion that the anecdote derives from a parallel involving Meng Zong ([Xianyuan](https://zh.wikisource.org/wiki/世說新語/賢媛)). Neither alternative tradition is thereby proven historically true. Other suggested note enrichments remain pending source review.

### 11.5 Corpus-based comparison: feasibility and limits

A targeted literature and resource search identified the [Slovak-Chinese Parallel Corpus](https://fphil.uniba.sk/katedry-a-odborne-pracoviska/katedra-vychodoazijskych-studii/veda/slovensko-cinsky-paralelny-korpus/the-slovak-chinese-parallel-corpus), developed at the Department of East Asian Studies, Comenius University. Gajdoš, Ľ. (2013), [Slovensko-čínsky paralelný korpus](https://fphil.uniba.sk/fileadmin/fif/katedry_pracoviska/kvas/SOS_12_2/gajdos.pdf), describes its initial pedagogical basis in translation-course material and prospective corpus-linguistic use. The project page returned an error on attempted retrieval; current access and classical literary coverage were not established. No concordance was actually executed. The [Slovak National Corpus](https://korpus.sk/) can support target-language grammar, inflection and collocation checks subject to registration and genre selection; it cannot establish fidelity to a classical Chinese passage. [HANKU](https://fphil.uniba.sk/katedry-a-odborne-pracoviska/katedra-vychodoazijskych-studii/hanku-corpora/) is primarily a modern Chinese reference resource, not a validated classical Chinese–Slovak alignment.

SciSpace discovery identified Sun, W., Kozlova, I., and Chang, F. (2022), [Hacia estudios traductológicos del chino clásico: elaboración de un corpus paralelo chino clásico-español](https://scispace.com/papers/hacia-estudios-traductologicos-del-chino-clasico-elaboracion-1hml20k8), a methodological precedent for an ad hoc classical Chinese parallel corpus. Lomová, O. (2022), [Czecho(slovak) Sinology](https://scispace.com/papers/czecho-slovak-sinology-1t3zo23a), provides disciplinary context rather than a parallel dataset. The records were assessed at discovery/abstract level, not full-text systematic review. The search did not establish the availability of a sufficiently comparable ready-made classical Chinese–Slovak corpus.

A feasible future method is to construct a licensed, versioned alignment of classical Chinese source passages and Slovak translations, distinguishing Liu Yiqing's narrative, Liu Xiaobiao's commentary, cited authorities and the modern editorial voice. Align by work/chapter/anecdote and segment, with many-to-many mappings and explicit omissions/additions, rather than forcing sentence equivalence. Retain original script and variant forms; distinguish personal, courtesy, childhood names, offices and Slovak inflection. Evaluate target-language usage separately using appropriate Slovak literary/translation concordances. Use other independently selected books and independent annotation for generalization; the existing Shishuo alignment is a development corpus, not independent replication. This follow-up requires philological judgment, source access and rights review; it is not an obligation to expand the LFO deterministic core or to automate book editing.

### 11.6 Reproducibility and implications

Locally retained pilot results SHA-256: `91e4f4d3bff26a03ddf5732636248a09af3c8672e627211c1b32a1e8f7c4263d`; SR2 results SHA-256: `d9c22c8df9af34613ae6b25ae722bb6cdb434c13123570497b38c1cbe46926d6`. Counts were checked from the result archives and collector reports, principal SR2 verdicts independently recounted from raw files. The editorial copy is not part of this public repository. Raw corpus, logs, private research cache paths and personal data are not published. The follow-up supports separate evaluation of source fidelity, retrieval, model judgment, revision warrant and metadata integrity. It provides concrete editorial benefits through externally checked cases but no proof that an automated local reviewer can certify the translation.

## Evidence and reproducibility notes

Public context: [initial Shishuo experiment](SHISHUO_SEMANTIC_EDGE_EXPERIMENT.md), [LFO evaluation suite](README.md), and [reference release v9.7.1](https://github.com/tomasgal/local-frontier-orchestrator/releases/tag/v9.7.1). The initial experiment documents the early diagnostic design; this report extends it through the completed corpus and CLI stages. The companion study is separate from the frozen D01–D07 validation protocol.

The descriptive counts were checked against the retained consolidation and graph archives on 5 December 2026. Selected materialization and retrieval observations derive from operator-reported live console results, not an independently rerun database experiment for this report. The following SHA-256 values identify the locally retained archives; they do not imply public availability or semantic correctness.

| Artefact | SHA-256 |
|---|---|
| Shishuo-v54-consolidated.zip | `bc5401501dab3f299a71678768ea9d6d483c6966696f757e2897b5a932237f67` |
| Shishuo-v56g-Consolidated.zip | `dc7d477ea75594fe959adfe16084921cce0a3f73dc68aff7b292247f4e684d85` |
| Shishuo-v57e-Consolidated.zip | `22573f04671acc7f938752fae8ea4789110da5593ce3bba97337e0701ca2bdc0` |
| Shishuo-v58-Graph.zip | `bc4170c5f5dac4d2999177b50ca762dc188ffdb6a7df08260ca9140f548b2117` |
| Shishuo-v62b-CLI.zip | `756e61d961642e7a972def6211b8b007728b3eae2203546985528a3af7dd9821` |

The audit table and issue counts were recomputed from `claim-ledger.json` in v5.7e. The identity and graph counts were checked against their consolidation summaries. These fingerprints and example locators identify evidence for a future authorized replication. Raw corpus text, raw interaction logs, private deployment details and credentials are excluded from this public report.

## Acknowledgement

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The MINISFORUM MS-S1 MAX (128 GB) used in this study was donated through the AMD University Program. This acknowledgement concerns hardware support; the research design, observations and conclusions are the project's own.
