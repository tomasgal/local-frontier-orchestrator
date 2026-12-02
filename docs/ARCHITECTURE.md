# Architecture

## 1. Purpose

Local Frontier Orchestrator is a research-oriented local-first AI gateway. It separates three concerns that are often collapsed into one model call:

1. **conversation and local execution**;
2. **routing / escalation policy**;
3. **frontier research or stronger reasoning**.

The current v9.7.1 reference implementation uses Qwen through Ollama for local generation, native Codex CLI for frontier escalation, L1-M for metacognitive PRE/POST routing, and G2 for bounded epistemic mediation on eligible explicit LOCAL turns. The admitted UMA reference uses the 35B generator with optional FastFlowLM/NPU semantic detectors; CPU/GPU profiles retain deterministic G2 competencies without transferred semantic calibration.

## 2. Primary v9.7.1 turn flow

```mermaid
flowchart TD
    U[User request] --> Q[QwenChat]
    Q --> M1[L1-M PRE routing<br/>Complexity + ExternalNeed]
    M1 -->|FRONTIER| C[Codex CLI / frontier]
    C -->|frontier evidence| Q
    M1 -->|LOCAL| E{G2 eligible?}
    E -->|no / NOT_EVALUATED| O[Ollama / main Qwen]
    E -->|yes| G2[G2 PRE / deterministic path]
    G2 -->|D1 may bypass generator| F[Candidate final answer]
    G2 -->|D2b / D3 generation or review| O
    O -->|ordinary answer| F
    O -->|semantic candidate| G2P[G2 POST review]
    G2P --> F
    F --> M2[L1-M POST observation / action]
    M2 --> Q
    Q --> U
```

The diagram is intentionally semantic rather than a promise that every LOCAL turn uses
every G2 component. Explicit memory turns, protected scopes, detector-free profiles,
semantic `NOT_EVALUATED` states and deterministic D1/D2b paths can bypass parts of the
semantic pipeline. L1-M and G2 remain distinct: L1-M owns routing; G2 owns epistemic
mediation of eligible LOCAL content.

### Why keep Qwen after the frontier call?

Conversation continuity alone does not require rewriting the frontier output, but the research architecture intentionally keeps a local post-processing layer.

The desired behaviour is **creative but anchored**:

- concrete researched facts, numbers, identifiers, dates, dimensions, prices, caveats, and source links should not be silently replaced by model memory;
- Qwen may reorganize and explain the result;
- Qwen may identify a conflict or uncertainty;
- Qwen may add stable background knowledge or interpretation when clearly distinguishable from the researched evidence;
- the local layer may later implement bias-aware critique and metacognitive interventions.

This creates a useful boundary:

```text
frontier evidence -> sticky provenance
local layer       -> interpretation, critique, presentation, policy
```

The distinction is a behavioural target, not a formal guarantee. It must be evaluated empirically over long-term use.

## 3. Routing

v9.7.1 combines four routing inputs without collapsing them into one model score:

1. **Explicit session authority** — LOCAL / AUTO / FRONTIER requests remain hard user-facing boundaries.
2. **Deterministic hard gates** — freshness, live state, URLs and other configured classes can require frontier access in AUTO.
3. **L1-M PRE routing** — independent `Complexity` and `ExternalNeed` evidence can observe or, in ACTIVE mode, adjust AUTO routing while respecting explicit prohibitions and scoped authority.
4. **Model route output** — where applicable, the local structured response still contributes a LOCAL/FRONTIER decision within the wrapper's allowed route set.

L1-M POST runs after a candidate result and records or applies bounded post-routing actions.
PRE and POST default to OBSERVE in the v9.7.1 release. Routing telemetry records decisions
separately from execution outcomes.

Malformed or unavailable metacognitive evidence does not silently authorize frontier access.
Explicit LOCAL remains a hard boundary.

## 4. Frontier transport

The frontier action is a wrapper around native `codex exec`.

Current constraints:

- read-only sandbox;
- no interactive approval;
- web search available to the frontier;
- prompt via UTF-8 stdin;
- bounded prompt size;
- timeout;
- one frontier call per user turn;
- no generic command execution exposed to Qwen.

This is deliberately not a general tool-use framework yet.

## 5. Runtime profiles

The orchestration layer should not hard-code a single machine profile.

Runtime/model profiles own:

- model tag;
- quantization;
- CPU/GPU offload;
- context length;
- thread count;
- model storage;
- accelerator-specific settings.

This supports heterogeneous deployments: a modern GPU host, an older CPU-oriented host, or an edge/SBC accelerator can all present the same orchestration contract.

## 6. Policy and configuration boundary

The Windows reference implementation keeps process-control logic separate from behavioural policy:

```text
src/QwenChat.ps1              orchestration / transport
config/QwenChat.config.psd1  hard gates and generation defaults
policy/orchestrator-system.txt
policy/synthesis-system.txt
policy/frontier-subagent.txt
```

This is intentionally different from host runtime configuration. GPU/CPU placement, context length, thread count, quantization, and model storage remain properties of the selected Ollama runtime/model profile.

A change to language policy or synthesis behaviour should not require editing the Codex process wrapper. Conversely, moving to a weaker or stronger host should not require rewriting routing logic.

Avoid using a single surprising answer as a reason to retune the sampler or routing policy. The system is stochastic; changes should be driven by repeated, categorized failures or explicit experimental conditions.

## 7. Context, memory, provenance, L1-M and G2/L4

The v9.7.1 runtime separates complementary state and research roles:

```text
L0     authoritative raw interaction evidence and exact stage provenance
L1     bounded conversational orientation / pending semantic memory
L1-M   metacognitive PRE/POST routing evidence and decisions
L2     typed factual state in SQLite
L3     reconstructible selective retrieval/index metadata in SQLite
G2     provisional epistemic mediation and processing records
L4     provenance-linked epistemic observations and bounded analytics in SurrealDB
```

`/exit` preserves persistent state. `/clear` starts a new conversation epoch: active
messages and L1 state are reset while historical L0, scoped L2/L3 state, G2 processing
records and L4 observations remain historical evidence.

The model-visible context remains bounded. Depending on configuration it can combine
L1 orientation, selected L0/L2 evidence, recent turns and separated/validated context
placement. L1-M can inspect bounded routing evidence but does not become factual memory.

L0 JSONL remains the authority for captured interaction history. L2 owns typed factual
memory. L3 selects evidence without becoming authoritative. G2 processing SQLite is
purpose-separated from L2 factual memory. G2 findings are provisional and are not
automatically promoted into L2 facts.

After durable L0 persistence, the post-L0 hook can perform two independent activities:

- the frozen legacy L4 recorder may write conservative provenance-linked observations;
- G2 may write its ledger/processing records and enqueue reported observations through
  the G2 L4 outbox into the shared epistemic store.

`/analyze` remains an explicit bounded L4 A1/A2 read path. Ordinary turns do not receive
continuous L4 analytics history.

The PowerShell wrapper owns persistence, retrieval, provenance, routing telemetry and
database access. The local language model receives no arbitrary filesystem/shell tool.

For detailed contracts see
[MEMORY_AND_LOGGING.md](MEMORY_AND_LOGGING.md),
[L2_FROZEN_BASELINE.md](L2_FROZEN_BASELINE.md),
[L3_FROZEN_BASELINE.md](L3_FROZEN_BASELINE.md),
[L4_RECORDING_MANUAL_ANALYSIS.md](L4_RECORDING_MANUAL_ANALYSIS.md),
[COUPLED_EPISTEMIC_SHAPING.md](COUPLED_EPISTEMIC_SHAPING.md) and
[RELEASE-v9.7.1.md](RELEASE-v9.7.1.md).

### Generic epistemic mediator research boundary

The generic mediator workstream is documented in
[GENERIC_EPISTEMIC_MEDIATOR.md](GENERIC_EPISTEMIC_MEDIATOR.md). It distinguishes
observable interaction signals from stronger interpretations, measures
phenomenon-specific magnitude against explicit reference/control conditions and keeps
research claims separate from runtime engineering acceptance.

## 8. Canonical v9.7.1 runtime module topology

This section is the canonical source-level topology for architecture diagrams. It
documents current main/v9.7.1 relationships and distinguishes ordinary runtime,
conditional G2 paths, post-L0 persistence and explicit analytics.

### 8.1 Launcher, chat, routing and inference

```mermaid
flowchart TD
    U[User]
    L[LFO.ps1]
    Q[src/QwenChat.ps1]
    MR[src/LfoMetacognitiveRouting.ps1]
    O[Ollama / Qwen]
    C[Codex CLI / frontier]
    CFG[src/LfoConfiguration.ps1<br/>+ configuration TUI]

    U -->|starts| L
    L -->|launches| Q
    Q <--> |PRE / POST routing evidence| MR
    Q -->|LOCAL generation / reviewer calls| O
    Q -->|FRONTIER bounded read-only exec| C
    C -->|frontier result| Q
    Q -->|/config / /epistemic / /model| CFG
    Q -->|final answer| U
```

L1-M PRE/POST routing is independent of G2 epistemic mediation. Explicit LOCAL and
scoped prohibitions remain authority boundaries. FRONTIER transport remains one bounded
Codex handoff per ordinary turn.

### 8.2 Memory and retrieval dataflow

```mermaid
flowchart LR
    Q[src/QwenChat.ps1]
    M[src/QwenMemory.ps1]
    SM[src/LfoStructuredMemory.ps1]
    MS[src/LfoMemoryStore.ps1]
    SR[src/LfoStructuredRetrieval.ps1]
    L3R[src/LfoL3Runtime.ps1]
    L3P[src/LfoL3Planner.ps1]
    L3I[src/LfoL3Indexer.ps1]
    L3S[src/LfoL3Store.ps1]

    L0[(L0 JSONL)]
    L1[(L1 state)]
    L2[(L2 SQLite)]
    L3[(L3 SQLite)]

    Q -->|turn context + persistence| M
    Q -->|parse structured ops| SM

    M -->|append turn + stage provenance| L0
    M -->|bounded orientation| L1
    M -->|typed writes| MS
    MS -->|read/write| L2
    M -->|fallback factual reads| SR
    SR -->|read| L2

    M -->|pre-turn selective context| L3R
    L3R -->|classify/select| L3P
    L3R -->|facets + locators| L3S
    L3R -->|selected raw evidence| L0
    L3R -->|selected factual evidence| L2

    M -->|post-turn index| L3I
    L3I -->|read touched facts| L2
    L3I -->|write facets/locators| L3S
    L3S -->|read/write| L3
```

L3 is reconstructible retrieval metadata. It does not replace L0 provenance or L2
factual authority.

### 8.3 Installed G2 mediation

```mermaid
flowchart TD
    Q[src/QwenChat.ps1]
    ADM[src/LfoG2InstalledRuntime.ps1<br/>admission + competencies]
    CTRL[src/LfoEpistemicController.ps1<br/>mode / axes / ledger]
    DET[src/LfoG2P123Runtime.ps1<br/>deterministic stack]
    SEM[src/LfoG2P128Runtime.ps1<br/>semantic PRE / POST]
    NPU[FastFlowLM / optional NPU<br/>Nano + Nemotron]
    O[Ollama main / reviewer]
    FINAL[Bounded LOCAL result]

    Q --> ADM
    Q --> CTRL
    ADM -->|detector-free CPU/GPU + UMA deterministic| DET
    ADM -.->|REFERENCE_READY only| SEM
    SEM -.->|semantic detector calls| NPU
    SEM -->|adjudication / bounded revision| O
    DET -->|typed D1 / D2b / guarded D3| FINAL
    O -->|candidate / reviewer result| SEM
    SEM -->|qualified / revised / observed| FINAL
    Q -->|ordinary or NOT_EVALUATED LOCAL| O
    O -->|ordinary result| FINAL
    FINAL --> Q
```

Missing semantic evaluation is represented as `NOT_EVALUATED`; it is not a CLEAR
finding. The deterministic and semantic paths are eligibility-gated, and protected or
explicit-memory tasks retain their dedicated behavior.

### 8.4 Post-L0 G2 and L4 persistence

```mermaid
flowchart TD
    Q[src/QwenChat.ps1]
    M[src/QwenMemory.ps1]
    L0[(L0 JSONL + stage provenance)]
    L4[src/LfoL4Runtime.ps1]
    CTRL[src/LfoEpistemicController.ps1]
    G2R[G2 runtime completion<br/>P120/P122/P128 families]
    GPS[src/LfoG2ProcessingStore.ps1]
    GDB[(g2-processing.db<br/>processing + outbox)]
    ES[src/LfoEpistemicStore.ps1]
    A1[src/LfoEpistemicObservatory.ps1]
    A2[src/LfoEpistemicInteractionAnalytics.ps1]
    S[(SurrealDB / lfo / epistemic)]

    Q -->|Persist-TurnAndMemory| M
    M -->|durable turn first| L0

    M -.->|post-L0 legacy callback| L4
    L4 -->|conservative observation| ES

    M -.->|post-L0 G2 callback| CTRL
    M -.->|complete eligible G2 turn| G2R
    G2R -->|processing record + reported observations| GPS
    GPS -->|write| GDB
    GDB -->|outbox delivery| ES

    ES -->|RPC read/write| S

    Q -.->|explicit /analyze| L4
    L4 --> A1
    L4 --> A2
    A1 --> ES
    A2 --> A1
```

G2 processing state is separate from L2 factual memory. The outbox transports only
reported provenance-linked observations into L4; it does not promote G2 processing
records into factual memory.

### 8.5 Auxiliary/offline epistemic modules

The repository also contains offline or research-only detectors, annotation workflows
and historical P-series modules. They must not be interpreted as implicit steps in
every v9.7.1 chat turn. In particular, `LfoEpistemicDetectorModel.ps1`,
`LfoEpistemicDetectorBaseline.ps1`, `LfoEpistemicAnnotationWorkflow.ps1` and
`LfoEpistemicPilotAnalytics.ps1` remain auxiliary capabilities unless explicitly
invoked by a research workflow.

### 8.6 Edge list for tooling and GitDiagram

```text
User -> LFO.ps1
LFO.ps1 -> src/QwenChat.ps1

src/QwenChat.ps1 -> src/LfoMetacognitiveRouting.ps1
src/QwenChat.ps1 -> Ollama runtime
src/QwenChat.ps1 -> Codex CLI
Codex CLI -> src/QwenChat.ps1
src/QwenChat.ps1 -> src/LfoConfiguration.ps1

src/QwenChat.ps1 -> src/LfoG2InstalledRuntime.ps1
src/QwenChat.ps1 -> src/LfoEpistemicController.ps1
src/QwenChat.ps1 -> src/LfoG2P123Runtime.ps1
src/QwenChat.ps1 -> src/LfoG2P128Runtime.ps1 [REFERENCE_READY only]
src/LfoG2P128Runtime.ps1 -> FastFlowLM / optional NPU detectors
src/LfoG2P128Runtime.ps1 -> Ollama runtime [review/adjudication]

src/QwenChat.ps1 -> src/QwenMemory.ps1
src/QwenMemory.ps1 -> L0 JSONL
src/QwenMemory.ps1 -> L1 memory
src/QwenMemory.ps1 -> src/LfoMemoryStore.ps1
src/LfoMemoryStore.ps1 -> L2 SQLite
src/QwenMemory.ps1 -> src/LfoStructuredRetrieval.ps1
src/LfoStructuredRetrieval.ps1 -> L2 SQLite
src/QwenMemory.ps1 -> src/LfoL3Runtime.ps1
src/LfoL3Runtime.ps1 -> src/LfoL3Planner.ps1
src/LfoL3Runtime.ps1 -> src/LfoL3Store.ps1
src/QwenMemory.ps1 -> src/LfoL3Indexer.ps1
src/LfoL3Indexer.ps1 -> src/LfoL3Store.ps1
src/LfoL3Store.ps1 -> L3 SQLite

src/QwenMemory.ps1 -> src/LfoL4Runtime.ps1 [optional post-L0 legacy callback]
src/QwenMemory.ps1 -> src/LfoEpistemicController.ps1 [post-L0 G2 callback]
src/LfoG2P120Runtime.ps1 -> src/LfoG2ProcessingStore.ps1
src/LfoG2ProcessingStore.ps1 -> src/LfoEpistemicStore.ps1 [L4 outbox]
src/LfoL4Runtime.ps1 -> src/LfoEpistemicStore.ps1
src/LfoEpistemicStore.ps1 -> SurrealDB
src/QwenChat.ps1 -> src/LfoL4Runtime.ps1 [/analyze]
src/LfoL4Runtime.ps1 -> src/LfoEpistemicObservatory.ps1 [/analyze]
src/LfoL4Runtime.ps1 -> src/LfoEpistemicInteractionAnalytics.ps1 [/analyze]
```

Source code remains authoritative if generated diagrams simplify or misclassify these
conditional relationships.

## 9. Synthesis policy

The current prototype uses non-zero sampling during frontier synthesis because the local layer is intentionally allowed to act as an editor and critic rather than a byte-for-byte pipe.

The desired property is not maximal copying. It is **semantic fidelity for sourced facts plus useful transformation for presentation and reasoning**.

Long-term evaluation should therefore track at least:

- factual preservation;
- unsupported additions;
- loss of caveats;
- source-link preservation;
- useful restructuring;
- independent critique;
- latency and token cost.

## 10. Security boundary

The local model should not be trusted as a shell command generator.

A deterministic wrapper owns:

- the executable;
- fixed Codex arguments;
- sandbox mode;
- web policy;
- timeout;
- environment filtering;
- prompt transport.

Future write-capable modes should be separate capabilities rather than a silent expansion of `ask_codex`.

## 11. Alternative Codex-first branch

Experiments with Codex Router demonstrate a complementary architecture:

```text
Codex interface -> Codex Router -> local model
```

This can expose the local model through the Codex agent interface. It is technically functional, but small local models can be burdened by a large agent/tool context and require further tuning.

The Qwen-first and Codex-first paths are treated as separate experimental branches rather than forced into one runtime dependency graph.
