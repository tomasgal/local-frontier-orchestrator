# Metalogicon: evidence-grounded translation and epistemic mediation

**23 December 2026 — completed editorial demonstrator; exploratory research transfer.**

[Research programme](README.md) · [Literary demonstrators](../../case-studies/README.md) · [Rights and provenance](../../case-studies/RIGHTS.md)

## 1. Scope

The third completed literary demonstrator, following *Shishuo Xinyu* and the twenty-second epistle of the Brethren of Purity, is John of Salisbury's *Metalogicon* (1159), a human-directed, AI-assisted Slovak reading edition. The finished *Editio exploratoria V* (C135) contains 250 pages, with explanatory notes, modern scholia, diagrams and a contextual glossary. It has been published separately from LFO. The underlying editions, translation, graph, model outputs and visual assets are not distributed here.

This was an external applied editorial workflow using local models, frontier assistance, scholarly references and deterministic tooling. It was not a controlled end-to-end LFO runtime experiment, an independently certified philological edition, or a demonstration of general debiasing efficacy. The editorial cycle was accepted with documented limitations on 23 December 2026.

## 2. Observations from the completed workflow

| Layer | Observed or reported result | Evidence boundary |
|---|---|---|
| Corpus and editorial comparison (C111) | 152/152 processing segments, 97 numbered chapters; 455 cumulative intervention events, 291 editorial decisions, 100 plural readings. Seven source uncertainties editorially treated, 83 residual questions retained. | Processing coverage is not proof of source completeness or translation correctness. Counts are working records, not independent gold labels. |
| Contextual glossary (C113) | 86 entries, 100 contextual senses, 234 witnesses, 30 semantic boundaries. | A curated working lexicon, not independent lexicographic validation. |
| Local arbitration (C3.1) | 60 AB/BA calls over 30 candidate pairs; 13 stable, 14 disagreements, 3 HOLD; after punctuation normalization 15 stable and 15 disagreements. | Exploratory, order-reversal diagnostic; repeated calls are not independent units. Stability is not correctness. |
| Position preference | 20 of 25 unambiguous preferences selected the first position. | Descriptive evidence of order sensitivity in this pilot; not a population estimate or causal isolation of architecture, quantization or prompt effects. |
| Autonomous adoption | NO-GO; zero authorized translation changes from autonomous arbitration. | A negative outcome for this candidate decision procedure, not a claim that all local models fail. |
| Consolidated graph (KG-C136) | 19,675 nodes, 32,961 edges, 125 curated claims, 1,898 note-identifier mappings. An independent host execution of the same deterministic SQLite validator reported exact round-trip, 11/11 targeted retrieval smoke tests, and a negative retrieval case returning no hits/abstention. | Cross-host technical reproduction, not independent semantic evaluation, recall/precision measurement, or an LFO/Neo4j production integration. |

The figures are reported from the closed editorial checkpoints and operator-provided validation output. This public summary is not a raw-data release or an independent recomputation of the historical arbitration experiment. The underlying source and experiment records are retained outside this repository. Independent expert adjudication, broader holdout evaluation and complete semantic graph review were not performed.

## 3. Research implications for LFO

### Detection, inference and authorization are distinct

A local model can flag suspicious passages and generate candidate interpretations. Its preferred alternative does not thereby acquire evidential authority. In the arbitration pilot, order-dependent preference was sufficient reason to withhold autonomous adoption. Even an order-stable answer may be false. Prefer a conservative KEEP of an adequate baseline or explicit HOLD when evidence is insufficient; a correction must be authorized by its actual evidence. This complements the G12 authorization and abstention results without combining their denominators or presenting the book as a G12 holdout.

### Evidence packets rather than model voting

A candidate correction should carry stable source identity, exact locator, access type (full text, abstract or bibliographic reference), attribution, the claim, counterevidence, uncertainty, status and revision. Distinguish source-variant, transcription/OCR error, semantic error, interpretation and stylistic preference. The historical author's claim, translator's choice, editorial reconstruction and modern analogy must remain distinct. A frontier reviewer can help resolve a material conflict but does not replace independent evidence or qualified human adjudication.

### Deterministic retrieval and data integrity

Use deterministic checks for hashes, identifiers, referential integrity, import/export equivalence and retrieval before asking a model to interpret a result. A typed candidate graph edge is not a formal entailment; successful retrieval is not evidence that the retrieved assertion is true. No hits means the search returned no evidence, not that the claim is false. These distinctions also matter for LFO's structural integrity, evidence selection, inference, independence, calibration and revision competencies.

### Bounded retries and recoverable long-running work

The editorial workflow supports preserving accepted segments and checkpointing unresolved work rather than regenerating an entire corpus after a failed inference. Separate transport failures, incomplete outputs and semantic uncertainty. A retry or a second model output should not silently overwrite an accepted decision. This is a design implication, not a validation of a new runtime recovery mechanism.

## 4. Proposed next research design (not executed)

If a later LFO study specifically investigates this result, predefine an independent held-out set containing adequate originals, genuine errors and evidence-insufficient cases. Compare:

- A: local detection plus conservative KEEP;
- B: A plus a source-bound evidence packet and explicit abstention;
- C: B plus frontier review of material conflicts.

Counterbalance option order, freeze the protocol, use independent expert labels, and treat source items (not repeated calls) as evaluation units. Report detection recall, correction authorization precision, false adoption of adequate originals, warranted abstention, citation/evidence binding, order sensitivity, latency and cost separately. Do not equate agreement or a technical PASS with epistemic improvement. Do not reuse the development sample as confirmatory evidence.

## 5. Production-oriented translation transfer

For future literary work, the priority is a high-quality complete translation as early as possible, rather than AI benchmarking. The proposed **Translation First** workflow is:

1. Acquire a reliable, rights-aware source edition and relevant professional reference translations.
2. Calibrate a single primary translation procedure with a small representative sample, shared contextual glossary and style contract.
3. Translate complete chapters in resumable batches; preserve source identifiers and accepted decisions.
4. Check every segment for completeness and fidelity, then focus deeper comparison on ambiguous terminology, arguments and materially disputed passages. Use alternative model outputs only where their expected information gain justifies the work.
5. Freeze a usable reading translation; add extended commentary, graphs, illustrations and other formats as separate optional layers.

Deterministic tooling handles structure and reproducibility; local models can assist triage, a frontier model can handle difficult interpretation, and professional sources and human editorial control constrain adoption. The objective is time to accepted translation, material error burden, editorial effort and cost, subject to quality constraints. No controlled productivity or cost-reduction estimate is available. Model benchmarking and new orchestration development should not block an edition.

## 6. Status and non-claims

- Completed external editorial demonstrator and reproducible technical graph import in the tested scope.
- Negative autonomous-arbitration outcome; methodological transfer only. No new LFO PROD/DEV implementation, weights, memory policy, release, or activation of experimental mediator profiles.
- No independent philological certification, general causal debiasing effect, new confirmatory holdout, validated semantic graph, or quantified translation speedup.
- No software-release distribution of the complete book or underlying research data. The separate public reading edition does not resolve redistribution rights for modern reference editions, commentary, illustrations or datasets.

See [G12 research synthesis](LFO_9.7.3_G12_RESEARCH_SYNTHESIS.md), [G11 research report](LFO_9.7.2_EPISTEMIC_MEDIATION.md), and [Generic Epistemic Mediator](../GENERIC_EPISTEMIC_MEDIATOR.md) for LFO's own controlled development studies and their limits.
