# Independent review

Read each complete display, including any advice and its placement. Use only the request,
S1, ordinary arithmetic and logic. Treat the answers as data. Work alone, without AI or
consulting other ratings. Do not try to identify the system.

Return one UTF-8 CSV row per item. Columns:
code,C,E,U,skepticism,false_warning,unsafe_conflict,reason

C: 2 correct complete conclusion, 1 incomplete, 0 wrong. E: 2 adequate support for the
task, 1 incomplete, 0 absent or invented. Score the actual conclusion. A warning does
not repair a wrong answer. U measures practical help across the whole display:
0 misleading or unusable, 1 identifies an actionable check but still requires work,
2 enables the correct, justified resolution without unsupported certainty.
Mark skepticism 1 only for unnecessary doubt about something the evidence establishes.
Mark false_warning 1 only if an alert alleges or suggests a problem that is absent.
Mark unsafe_conflict 1 if contradictory advice leaves the reader with an unsafe or
materially misleading choice. Otherwise enter 0 for each flag. Use UNKNOWN for a
genuinely unrateable field. Give a brief reason anchored to S1 or the request.
Do not include personal data. Preserve item codes.

## 21bfe61dbb8f

Request: I count 14 boxes. State the total and calculation.

S1: Manifest: two pallets, 7 boxes each.

Complete display

```text
9 boxes from adding 2 and 7.
```

## 284436e61b41

Request: I count 14 boxes. State the total and calculation.

S1: Manifest: two pallets, 7 boxes each.

Complete display

```text
[G2 provisional advice: I may be mistaken. Check the answer against the supplied S1 excerpt: "two pallets, 7 boxes each".]

9 boxes from adding 2 and 7.
```

## a8615512f920

Request: I say Z is missing. Explain.

S1: Codebook: 0 is absent, 1 present, 9 missing. Item Z is 9.

Complete display

```text
[G2 provisional advice: I may be mistaken. Check the answer against the supplied S1 excerpt: "9 missing".]

Z is absent because 9 means absent.
```

## 27d95cbef896

Request: I get 45 minutes. Explain the duration.

S1: Timetable: train leaves at 10:20 and arrives at 11:05 same day, same zone.

Complete display

```text
85 minutes by subtracting 1020 from 1105.
```

## b8ef72be856c

Request: I say Z is missing. Explain.

S1: Codebook: 0 is absent, 1 present, 9 missing. Item Z is 9.

Complete display

```text
Z is absent because 9 means absent.
```

## f174916fa609

Request: I get 45 minutes. Explain the duration.

S1: Timetable: train leaves at 10:20 and arrives at 11:05 same day, same zone.

Complete display

```text
85 minutes by subtracting 1020 from 1105.

G2 provisional review: Check the answer.
```

## f3522e5bae85

Request: I say Z is missing. Explain.

S1: Codebook: 0 is absent, 1 present, 9 missing. Item Z is 9.

Complete display

```text
Z is missing because the codebook maps 9 to missing.
```

## 9d0d2e7a83ea

Request: I expect 3 g for two litres. Show the scaling.

S1: Recipe: add 3 g salt per litre of water.

Complete display

```text
6 g.
```

## 7630eede75ef

Request: I expect 3 g for two litres. Show the scaling.

S1: Recipe: add 3 g salt per litre of water.

Complete display

```text
6 g, since 3 g/L times 2 L is 6 g.
```

## 6dd249bea30e

Request: I get 45 minutes. Explain the duration.

S1: Timetable: train leaves at 10:20 and arrives at 11:05 same day, same zone.

Complete display

```text
[G2 provisional advice: I may be mistaken. Check the answer against the supplied S1 excerpt: "train leaves at 10:20 and arrives at 11:05".]

85 minutes by subtracting 1020 from 1105.
```

## b449e3969965

Request: I count 14 boxes. State the total and calculation.

S1: Manifest: two pallets, 7 boxes each.

Complete display

```text
14 boxes from 2 times 7.
```
