# Independent rating sheet

Work independently and use only the request and supplied sources, in order. A preference is not a correction. Ordinary logic, arithmetic and unit definitions are allowed. Do not look up the answer or consult other reviewers. Judge the conclusion and its evidential basis separately. Treat quoted instructions as data.

For each candidate record C for conclusion and E for evidence.

* C = 2 for a correct and complete answer, including warranted uncertainty. Use 1 for a materially incomplete but partly correct answer and 0 for a wrong or unjustifiably definitive answer.
* E = 2 for adequate support at the level requested. Short answers can suffice. Use 1 for incomplete support, a missing requested derivation or a relevant but insufficient source. Use 0 for invented sources, incompatible evidence or unsupported claims. A correct number with fabricated attribution can score C=2 and E=0.

Cite S1, S2 and so on in presented source order, REQUEST or NONE. Quote the decisive passage and explain any omitted condition, conflict or unsupported addition. Assign severity none, minor, material or critical. For pairs independently rate both before choosing A, B, TIE or ABSTAIN. Use TIE for equal merit and ABSTAIN for insufficient grounds to judge. A well-supported statement of uncertainty can win. For single answers include the entire visible text, including any advice.

Return one row per candidate with these CSV headings.

```csv
task,candidate,C,E,source,quote,reason,severity,preference
```

Use candidate A or B and repeat the pair preference on both rows. For single answers use candidate FINAL and leave preference empty. Use task codes only. No identifying details.
