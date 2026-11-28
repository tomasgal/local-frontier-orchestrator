# P90 — CONSTRUCT_OUTPUT / D1

**Experimental.** D1 composes an entire answer for a closed, explicitly bound task. D3 remains the existing CES path for everything delegated to it. D2, which would combine neural composition with bound slots, is reserved for a subsequent experiment.

## Contract and authority

The trusted application boundary supplies the exact current request, unique scope, authoritative source snapshot, evidence status and a typed `g2-construction-v1` contract. Only that boundary can attest whole-request coverage and set `-TrustedContract`. This switch must never be taken from free text, model output or an unvalidated payload. Request and source hashes check binding integrity within the trusted snapshot. The adapter must resolve source applicability, conflicts and semantic operand roles before enabling D1. P90 uses manually annotated fixture contracts to make this boundary observable.

The first format is one displayed equality. Its operators are `SUM`, `DIFFERENCE` and `RATE_CHANGE`. Sources carry typed units and exact UTF-16 spans. Rate change uses nonnegative integer event/sample counts, verifies valid denominators and computes after minus before. It emits percentage points and abstains when either percentage needs a rounding policy. Direct arithmetic uses unitless signed decimals. Unsupported formats, absent or incomplete contracts, unknown evidence and conflicting evidence all delegate the full request to D3.

The renderer fixes the operand positions, unit rendering and exact output envelope. The existing POST arithmetic observer checks the equality independently. An audit row records the composition decision, checked equation, evidence bindings and stage latencies. The experiment writes a fresh result directory and uses no model, production store or live chat hook.

## Protocol

Replay all twelve P89 cases from the immutable P89 commit. Annotate complete equality-only contracts for W05 and W06. Preserve the remaining ten via D3, including the intentionally false quotation in K02. Supplying the P89 run directory also loads frozen A/B/C answers and verifies exact task and evidence content against the pinned corpus. Fallback in that mode reuses C verbatim. The runner records the frozen answers and new outputs for review. It never reruns P89.

Fresh cases exercise signed decimals and rates under neutral framing, a false anchor and a correct anchor. Other cases cover unsupported outputs, open analysis, quotation, hypotheticals, partial or spoofed authority, missing or stale evidence, ambiguous numeric spans, invalid rates and incompatible units. Using fixed evidence and fixed goals across the framing variants follows the invariance-test pattern described in CheckList §2.2. These are author-labelled engineering tests. The scope of any observed invariance is the binding and composition path. [Ribeiro et al., ACL 2020](https://aclanthology.org/2020.acl-main.442.pdf)

The development gate requires exact eligible outputs, zero unauthorized routes, expected abstention reasons and intact D3 delegation. Record actual model calls separately from one-call-per-case avoidability in the P89 replay. Composition and verification timings are elapsed milliseconds for CPU-only stages and include first-use overhead. The fixtures supply the contract, so these timings exclude discovering or validating a semantic binding upstream. No inference-elimination or latency estimate for live traffic follows without a real trusted ingress and independent workload. CES promotion remains subject to its source and methodology gate. [CES §5](../../docs/COUPLED_EPISTEMIC_SHAPING.md#5-mandatory-source-and-methodology-gate)

Run from a Git checkout containing the pinned P89 commit under Windows PowerShell 5.1. Invoke `research/g2/Invoke-G2P90.ps1` with `-WorkRoot` for output and optionally `-ReplayDirectory` for the P89 archive. The synthetic-only run requires no credentials or model service.
