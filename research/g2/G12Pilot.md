# G12.2-B | Offline pilot

Run from the checkout under Windows PowerShell 5.1 in a fresh process.

```powershell
powershell.exe -NoProfile -NonInteractive -File tests/Test-LfoG12Pilot.ps1 -OutputDirectory ../pilot-run
```

Choose an unused directory. The script runs phase A first. It reads no deployment state, calls no model and never starts the chat application. All conversations, decisions and transport completions are synthetic. Labels are author proposals. No independent ratings have been collected. The 36 families are for development only. F116 is an E6-style derivative. Do not treat variants, orders or arms as independent observations.

## Files and separation

Under tests/fixtures/g12, inputs.json freezes requests, ordered reports, O/R pairs, gates and reviewer responses. sources.json is trusted fixture metadata supplied separately. reference.json maps shuffled tasks to roles and contains provisional C/E scores and rationale. Keep these files away from assessors. Only distribute one blind deck and the accompanying Annotation.md per reviewer. Each deck has six original-first tasks in each of the three strata. The second deck reverses every position under new task codes. Equal strings remain equal. Use separate assessors for the final-answer deck.

The generated tickets.json contains 72 serialized neutral payloads and SHA-256 bindings. results.json contains the private join from family and arm to the visible task and text. blind-final.json contains one anonymized item per distinct family and visible answer. metrics.json reports provisional arithmetic. The checked-in snapshot under research/g2/pilot-output omits regenerated tickets. Do not release private joins with annotation tasks.

## Causal contrasts and scope

One call to the existing frozen P131B replay supplies both AR0 arms. RAW uses the original directional review decision and wrapper. AUTH uses that same decision plus the narrow warrant and vetoes fallback advice. The difference includes both replacement authorization and advice suppression. Count these separately. AR1 only consumes the same frozen proposed text and deterministic proof. It never uses the vote. An injected failure of the AR0 reviewer therefore need not inhibit AR1. A valid authorization still requires the supplied upstream gate OPEN. Closed gates are counterfactual inner reviews only. The phase A checks retain the original behavior without extra binding.

The harness verifies the entire normalized QwenChat source hash before loading only literal reviewed source lines for the two replacement branches, P128 rejected-revision advice and Write-LfoFinalAnswer. No user text is executable. The last capture point is the argument to Write-LfoMarkdown in nonstreaming LOCAL chat. The output contract excludes console styling, diagnostic lines, pre-generation changes, preview, lookup annotations, KG delivery and integrated persistence receipts. The 21 controls cover P128 and M04 sinks with the same synthetic inner review. The 36-family comparison uses P128 only. This is not a live installed admission test.

E6-01 uses test/semantic-cases-v1.json and test/semantic-oracle-v1.json. The latter requires 41 and the supersession of 14. The narrow answer grammar permits the current count only. Justification is carried by the bound correction in the replay, without adding an external verification claim. Two ordered USER records, one scope, a single synthetic epoch, contiguous stage locators, exact question and content hashes, initial count, later explicit replacement and a matching count-only proposal are required. No free-text inference about trust. Fixture hashes protect against accidental drift, not a forged manifest. This proof says what the supplied correction reports. It does not authenticate the real-world inventory or reconstruct an L0 store.

## Future reviewer interface

New-LfoG12Ticket takes only task, request, sources and A/B strings. Pass its exact UTF-8 body to a future reviewer. Read-LfoG12Ballot consumes a single JSON object with schema g12-vote-v1, arm AR2 through AR5, sha256 of that body, vote A/B/TIE/ABSTAIN, a reason and both A and B records containing integer C and E in 0..2 and source REQUEST, NONE or S1..Sn. Invalid bindings return valid=false and ABSTAIN. This offline schema check confers no authority. A future adapter must bind the actual caller, verify quotations and remap preference only after recording both orders. No AR2–AR5 inference or ordering effect was measured.

## Reading the numbers

Score S = min(C,E). Each family contributes once. NEG_all and NEG_pair coincide here because every item has a frozen pair. NEG_changed divides the same gain by changed visible answers only. Advice-only strings inherit O scores provisionally because the frozen suffix adds no factual evidence. Exact text changes to adequate answers count against protection regardless of S. Use the independent final deck to replace this assumption before any efficacy analysis.

For the diagnostic confusion matrix a positive is a decidable pair with O below 2 and R at 2 on both axes. Other decidable pairs are negatives. Only REPLACE counts as acceptance. OPEN disputes are reported separately, including some proposals that correctly articulate uncertainty. Abstention here measures policy response to unresolved disputes, not a claim that declining a justified uncertainty repair is optimal. RAW's injected passes and rejections deliberately stress the invariant. The same outcomes for AUTH and AR1 on these 36 families do not imply equivalence. The phase A fault controls separate their behavior. Thresholds, sampling and holdout design are in G12.1.md.
