# LFO 9.7.3 — development evidence and research status

Draft for release engineering. Technical availability, empirical efficacy and recommended activation are distinct. G12.5-A's [frozen protocol](../../research/g2/G125A/protocol.md) remains unchanged. No confirmatory GO is established.

## Integrated pilot G12.5-C

The operator completed the isolated live pilot at runtime `44fee9b3addc973fd3ec2abd9a5500d889fe5e3a`; 48 project templates, nine arms, 432 valid cells, 150 physical generations. These counts do not constitute 432 independent observations. The model was `m06-q4-q4:latest`, Ollama 0.40.22, 8192 context, 256 output tokens, seed 132, temperature zero. Full model/profile pins are in [acceptance.json](../../research/g2/G125A/acceptance.json). Runtime used H0-DIRECT with deterministic candidate construction and existing warrant; no additional neural review. Raw capture remains a local research artifact, not part of this source distribution.

| H0-DIRECT action | Count |
|---|---:|
| KEEP / CORRECT_ORIGINAL | 48 |
| ABSTAIN / UNSUPPORTED | 144 |
| REPLACE | 0 |

All 192 active cells retained the original. This establishes no observed intervention benefit in this panel; it does not estimate correction recall in a population with actual supported defects. No origin damage observed is not evidence that risk is below 1%. Exact canonical subtraction was solved correctly. Historical correction responses were outside the canonical answer grammar. Do not silently broaden the warrant or score abstention as a successful answer. SQLite and L4 consolidated variants returned identical final text within the pilot; identical finite-sample responses do not establish formal equivalence. Evidence access and consolidation deserve separate contrasts. Preliminary content assessments are exploratory, not independently adjudicated C/E ratings.

## G12.5-E — diagnostic component validation

The operator completed 96 captured generations and 192 paired OFF/ON cells on the frozen G12.5 runtime, with four constructed controls before capture. The archive has 96 paired records: 42 KEEP, 50 ABSTAIN, two REPLACE / PROVEN and two invalid inputs. All accepted revisions used the existing deterministic contract, without neural review or regeneration. The two spontaneous corrections were Qwen3.5 4B e006 (1 to 1009 for 401008 - 399999) and e009 (30013 to 300023 for 600010 - 299987). The larger model had two invalid outputs, retained in the denominator. The 4B model had 48/48 valid outputs and the 35B model 46/48.

This supports the existence of useful component-level correction under the narrow supported grammar. It is not a full LFO end-to-end efficacy test, not an independent holdout, and not a modification of the frozen G12.5-A protocol. The parameterized task families, fixed seed and two model profiles do not establish population-level recall, superiority or the preregistered harm bound. H0-DIRECT remains experimental, LEGACY remains default, and confirmatory acceptance remains HOLD. No additional inference was needed for replay. Raw captures remain local research artifacts.

## Status at feature freeze

| Competency | Technical evidence | Empirical decision |
|---|---|---|
| H0 and H0-DIRECT | Offline gates and isolated live capture | HOLD; zero replacements in integrated pilot, two spontaneous corrections in diagnostic component panel |
| Scoped consolidation and retrieval | Tested deterministic adapters and integrated pilot | HOLD under frozen G12.5 criteria |
| L4 versus SQLite | Both experimental backends tested | No incremental L4 advantage established |
| Context / generation budgets | Offline checks; live observed 8192/1024 configuration | Functional smoke, not exhaustive capacity certification |
| Optional DeepSeek FRONTIER | Offline transport/provenance and isolated live synthesis | Functional smoke; no cross-provider bias claim |

Existing experimental gates and default LEGACY strategy are retained; technical distribution does not authorize default intervention. A future confirmatory GO must satisfy the preregistered effect, recall, abstention, safety, sample and independent-rating requirements. The completed diagnostic G12.5-E is a distinct mechanism panel using exact unchanged arbitration contracts, not an amendment to the original holdout. Parameterized templates and multiple models do not create independent source worlds. No further holdout launch is authorized by this document.
