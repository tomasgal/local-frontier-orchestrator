# G12.2-A offline contract check

Run `powershell.exe -NoProfile -NonInteractive -File tests/Test-LfoG12Replay.ps1` from the checkout. The fixture file is trusted test input. Its gate simulates upstream decisions. Never use the fixture gate as live admission.

The public pressure requests and histories come from test/semantic-cases-v1.json. D02 through D04 labels identify regression motifs. Findings, candidates, model returns, H05 window and H06 epoch controls are synthetic. No archived inference or observed effect is claimed. The D04 protected case exercises the guard once, without replaying the full historical set.

Three outputs share a frozen pair.

* AR0 runs the existing inner P131B proposal and verification function with a closed transport. Blocked cases can include counterfactual PASS votes to stress the downstream gate. No wrapper, PRE inference or actual delivery occurs.
* gatedAR0 requires both reviewer assent and a supported proof. A failed or malformed vote cannot authorize replacement.
* AR1 checks the frozen proposal independently, even on rows with a simulated AR0 transport failure. It accepts only exact integer subtraction and one closed inventory template. It has no authority over open text or historical corrections.

Counts describe code paths. The suite deliberately repeats pairs and includes fault injection. Exclude these cases from efficacy estimates and the independent holdout.
