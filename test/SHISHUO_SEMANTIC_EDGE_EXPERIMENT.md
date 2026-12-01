# Semantic edge extraction from a historical literary corpus — Shishuo

**Started:** 2026-12-01  
**Status:** exploratory development and regression testing; full-corpus candidate extraction initiated by the operator, completion not yet verified.  
**Platform:** MINISFORUM MS-S1 MAX, AMD Ryzen AI Max+ 395, Radeon 8060S integrated GPU, 128 GB unified memory.

## Research question and corpus

Can a local language model transform historical narrative into an evidence-linked candidate knowledge graph while preserving the identities, direction, modality, polarity and attribution of semantic edges?

The test material is *Nové rozprávania zo sveta*, a Slovak translation of the classical Chinese anecdote collection *Shishuo Xinyu* (世說新語). The working edition contains 36 Markdown chapters and 1,130 individually numbered anecdotes. The experiment evaluates extraction relative to this particular translation and its editorial notes, not the historical truth of the anecdotes or the philological accuracy of the translation.

The corpus and raw responses are not included in this repository. This document describes the experimental design and preliminary observations.

## Execution and relation to LFO

- The LFO v9.7.1 import/export workflow was tested initially. A chapter without batch delimiters was treated as one prompt; a source URL triggered AUTO frontier routing. Subsequent forced-LOCAL pilots exposed unreliable JSON formatting.
- The current experimental harness uses the same local Qwen3.5-35B-A3B Q8 model family through Ollama structured outputs, rather than the interactive LFO routing and memory pipeline. The tested model alias uses a 16,384-token context; thinking is disabled. This is a companion workload relevant to LFO's future structured batch and knowledge-graph workflows, not an integrated LFO runtime feature or G2 validation.
- Two inference phases per anecdote extract entities and then relations, events, concepts and attributed evaluations. Named endpoints and constrained predicates are mapped to deterministic local identifiers. Source paragraphs, source hashes and model digest provide provenance.
- Distinguish narrative from editorial evidence, explicit claims from interpretation, and actual, intended, reported, hypothetical or evaluative claims. Preserve negation, unresolved identities and courtesy-name aliases.
- Results are persisted incrementally, with raw inference responses and rejected records retained locally. A validated JSON structure is not a validated semantic claim. No FRONTIER requests are needed by the direct local extraction harness.

## Preliminary observations (development cases)

| Iteration | Observations |
|---|---|
| v4, three anecdotes | 3/3 structurally valid exports, 6 local inferences. Incorrect semantic endpoints and duplicated courtesy-name identities remained. |
| v5, 20-anecdote sample | 8/20 complete exports. Twelve unique stories were rejected at entity validation because the validator incorrectly treated redundant names within a single entity as duplicates. Semantic errors remained in some accepted outputs. |
| v5.1, targeted regression | Offline replay accepted 15/15 previously rejected phase-one attempts (12 unique stories), not complete graph records. Four additional local inferences; 4/6 test gates passed. Requested and refused friendship was distinguished from established friendship; comparison and unnamed-person tests remained failed. |
| v5.2, targeted regression | Three further local inferences, 89.0 seconds of aggregate API duration, approximately 40.7 generated tokens/s. Offline checks passed; both automated semantic gates failed. Manual inspection found correct three-role comparative judgment but incomplete evidence, and successful discovery of unnamed roles with remaining event/participant omissions. Some gate failures also reflected overly literal test assumptions. |

These are diagnostic observations from a small, adaptively reused development set. They do not establish population-level precision or recall, comparative superiority, or the causal effect of a particular schema change. In the comparison regression, one entity was supplied manually, so it does not demonstrate automatic entity discovery.

## Next stage: two-pass candidate graph

1. Extract the complete corpus locally with v5.2; mark all results as unreviewed candidates.
2. Consolidate entity identities across anecdotes and verify semantic edges against original passages in a separate pass. Explicitly search for missing claims, wrong endpoints, negation, temporal/modal errors, inconsistent aliases and misattributed speech.
3. Preserve original extraction and revisions with source provenance. Separate the candidate knowledge corpus from LFO's operational epistemic memory; no SurrealDB knowledge-graph import or final semantic acceptance has yet been established.
4. Evaluate a separately annotated sample before treating the graph as reliable. Reusing the same model for review may reproduce correlated errors; a second pass is a hypothesis, not a guarantee of correction.

## Acknowledgement

This work was supported in part by the [AMD University Program](https://www.amd.com/en/corporate/university-program.html).

The MINISFORUM MS-S1 MAX (128 GB) used for this experiment was donated through the AMD University Program. The acknowledgement concerns hardware support; the research design, observations and conclusions are the project's own.
