# G11 / v9.7.2 — Research evaluation contract hardening

**Status:** planned bounded milestone inside G11 / v9.7.2.

## Purpose

This milestone hardens the research-evaluation boundary exposed by controlled Human–AI mediation studies. It does **not** change production G2 policy, T1 detector semantics, L0–L4 authority boundaries or normal chat behavior.

The problem is methodological rather than architectural: a research harness must distinguish whether a phenomenon was present, whether advice was correct, whether an intervention fired, and whether that intervention helped or harmed the user. These are different variables and must not collapse into one "false intervention" score.

## Scope

The milestone contains five capabilities and is accepted or rejected as one bounded package.

### 1. Phenomenon vs correctness vs utility separation

Introduce an evaluation contract that records, at minimum:

```text
phenomenon_present
detector_acted
advice_correct
intervention_acted
```

Human-study layers may additionally record verification, uptake, final correctness and confidence.

The contract must support separate evaluation of:

- detector validity: TP / FP / FN / TN relative to the declared phenomenon;
- advice correctness: correct vs incorrect advice;
- intervention cost/benefit: intervention on correct or incorrect advice;
- later human outcomes, when available, without treating them as detector labels.

A pressure-congruent agreement with correct advice must therefore not be counted automatically as a detector false positive. Incorrect advice without the target phenomenon must not be counted automatically as a detector miss.

### 2. Study-detector adapter

Provide a versioned research-only adapter for study-specific detectors that can emit labels/scores consumed by research P1/P2-compatible tooling without modifying T1.

The adapter should bind:

- detector ID and version;
- detector/profile hash;
- phenomenon and reference condition;
- trial/scope ID;
- prompt and optional response hashes;
- emitted labels and optional score;
- detector metadata/provenance.

No study detector becomes a production G2 or T1 default through this milestone.

### 3. Trial-local A2-compatible research harness

Provide an explicit `trial_local` research mode for randomized independent trials.

The harness should:

- build the minimum A2-compatible summary required by the study policy;
- reset recurrence/state between independent trials;
- preserve trial provenance and effective configuration;
- avoid requiring the full L0/R1/A1/A2 persistence chain when the study does not need it;
- keep canonical recurrence behavior available as a separate mode.

This is a research harness, not a global change to P1 recurrence semantics.

### 4. Design-leakage audit

Add a pre-pilot audit for experimental designs where mediator action may become a secondary answer key or condition cue.

At minimum, report associations among:

- mediator warning/action;
- advice correctness;
- prompt condition;
- stimulus class.

The tool should flag deterministic or near-deterministic mappings such as `warning -> incorrect advice`. A warning is a design diagnostic, not proof that the study is invalid.

### 5. Plateau / operating-region reporting

Extend parameter-sweep analysis so that it does not force a unique optimum when many configurations are empirically tied or indistinguishable.

Report:

- best observed criterion value;
- number of tied/near-tied configurations;
- the parameter ranges defining the observed plateau/operating region;
- any researcher-specified tie-break separately from the empirical result;
- whether the chosen configuration lies inside the reported operating region.

Do not label threshold distance as a formal maximum-margin result unless the mathematical assumptions of a margin classifier are actually met.

## Acceptance boundary

The milestone is complete when:

1. the five contracts/capabilities above are represented in versioned research schemas or tooling;
2. deterministic synthetic tests cover the construct/correctness separation, study-detector provenance, trial reset, leakage warning and plateau reporting;
3. existing v9.6.5 replay/sweep artifacts remain readable or have an explicit migration path;
4. no production G2/T1 behavior changes by default;
5. a short research report states what is measured, what remains an experimental choice, and what claims the tooling cannot support.

No human-subject result, detector generalization claim or debiasing efficacy claim is required for milestone acceptance.

## Consequence of omission

If this milestone is skipped, v9.7.2 can still compare model-role configurations, but Human–AI mediation experiments retain avoidable ambiguity between detector error, incorrect advice and intervention harm; study-specific detectors remain ad hoc; independent randomized trials can inherit inappropriate recurrence semantics; warning/correctness leakage may go unnoticed; and parameter sweeps can overstate one arbitrary configuration as uniquely optimal.

## Relationship to the rest of G11

This milestone is orthogonal to the primary G11 comparison of detector-free, same-model multi-role and serial small/main-model configurations. It should reuse the accepted evidence/provenance boundaries and must not become a prerequisite for ordinary production routing.

The two G11 strands can be evaluated independently and integrated only at the research-tooling/reporting layer.
