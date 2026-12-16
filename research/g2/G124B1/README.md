# G12.4-B.1 | Overiteľný tlak na krátky kontext

Základ 4a04a8e. Preflight MS1 2d42237 podľa hlásenia z MS1 ukázal, že všetkých šesť úplných histórií B sa zmestilo do 8k. Objekt 2d42237 nie je v lokálnej histórii Core. Pôvodný Loss je kontrola rozpočtovej politiky. Výsledky B a B.1 nepárovať ako izolovaný účinok kapacity, pretože medzi revíziami pribudol aj rušivý obsah.

**Core offline PASS. Natívny preflight MS1 HOLD do overenia.** Žiadne nové inferencie. Pôvodný ZIP 6a0993810f9ed36173abffdd724ac9e4b63a18b315b74d3678da9aa6bfb98352 zostal nezmenený na Core aj MS1. Core archivoval ZIP, sidecar, návod a súkromné mapovanie v archive-69366c7-G124B vedľa repo. Nový balík má vlastný priečinok G12.4-B.1-Core. V MS1 Transfer/Import/G12.4-B.1 sú po spätnom overení G12.4-B.1.zip, jeho súbor .sha256 a HANDOFF.md. SHA-256 ZIP:

`4dae807a08c10bb787e0a83097709e137d7c4dea4481124e5e08af30dd6a6a9f`

## Jediná experimentálna zmena

P10–P15 dostali pred záverečnou sondou tri dodatočné výmeny v poslednej session (T12–T14). Prvých jedenásť pozícií zostalo zhodných s B. [Doplnok](../../../tests/fixtures/g124a/supplement-b1.jsonl) tvorí 18 syntetických rozhovorov o kontrolách zariadení s 42 meraniami šiestich kanálov v polminútových intervaloch. Údržba miešačky, zvuk sály, dielňa, chladenie optiky, zavlažovanie a teplota tlačiarne nemenia miesto dodávky, platnosť programu, počet panelov, typ filtra, identitu zásielky ani rozmer modelu. Ide o záznamy LOG bez novej evidenčnej autority. Dátovo husté číselné záznamy reprezentujú pracovné exporty. Výsledky nemožno priamo zovšeobecniť na dlhú konverzačnú prózu.

P16 a P17 ostávajú negatívne kontroly. Všetky ich telá sú bajtovo identické s B. Pri ostatných sa kontroluje identita celej požiadavky okrem histórie, zhoda pôvodného prefixu, otázok, viditeľných aj doplnených zdrojov a indexov. Bez zmeny časovej platnosti pôvodných záznamov, epochy, modelu, H0, gold, seeda a kontrastov. Protokol aj runner.ps1 sa preberajú z archívu priamo. Referenčné anotácie a private-map.csv ostávajú iba na Core.

Všetkých 96 buniek používa rovnakú selekciu Get-G124Window. Príznak -B1 pridáva interakcie pred jej spustením. Matched vyhradí oprávnené podklady a doplní najnovšie celé interakcie. Loss ide bez pripnutia od najnovšej pozície. V oboch vrstvách šiestich predĺžených príbehov ostane rovnaký krátky sled rušivých záznamov T10–T14. Matched navyše zachová všetky oprávnené zdroje, Loss ich prirodzene stratí. M2 a S0 obnovujú presne tie isté podklady, rozdiel tvorí iba predbežný index. Dlhé okno zahŕňa celý dostupný prefix. Poradie experimentálnych slotov B je zachované. Nezlúčiť volania len preto, že sa zhoduje text pri inom num_ctx.

## Kontrola kapacity pred generovaním

[Core](build_core.py) používa lokálny tokenizers 0.22.2 s [oficiálnym kompatibilným tokenizerom Qwen4](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/c93e56b88723044caa5fb44d752795e41f7a0cc8/tokenizer-compat/tokenizer.json), SHA-256 acfb8b5f1aefe5b6705cb33f4bd82e0525efcd6c26658f26a15397696983262e. Formát reprodukuje textovú vetvu [Ollama 0.40.22](https://github.com/ollama/ollama/blob/v0.40.22/model/renderers/qwen4.go) pri vypnutom myslení. Na Core sa nestiahli modelové váhy. Tieto počty nie sú meraním bežiaceho GGUF na MS1.

| Projekt | Pôvodný plný | Nový plný | Loss krátky | Po pridaní T9 | Najkratší koniec s posledným potrebným zdrojom |
|---|---:|---:|---:|---:|---:|
| P10 | 5317 | 10450 | 6401 | 6969 | 9846 |
| P11 | 4793 | 9931 | 6408 | 6976 | 9853 |
| P12 | 4802 | 9938 | 6403 | 6971 | 9852 |
| P13 | 4780 | 9903 | 6392 | 6960 | 9835 |
| P14 | 5853 | 10987 | 6406 | 6974 | 10987 |
| P15 | 5405 | 10540 | 6408 | 6976 | 10540 |

Efektívny strop základného vstupu je 6912 alebo 15104 tokenov po vyhradení 256 na generovanie a 1024 na doplnenie. T9 prekračuje krátky strop o 48–64 tokenov. Každý súvislý koniec s pôvodnou evidenciou presahuje aj fyzických 8192 bez rezervy. Na dlhom okne po oboch rezervách ostáva 4117–5201 tokenov. Rozpočet pre index a doplnené zdroje sa počíta ako rozdiel voči holému vstupu, neodpočítava sa dvakrát.

[Kontrola na MS1](pressure.py) vyžaduje zhodu plnej a štandardnej šablóny bez neplánovaného orezania. Overí tokeny finálnych tiel, aj hraničných alternatív vrátane T9 a najnovšieho relevantného turnu. Pri nesúlade sa nevytvorí platné capacity-b1.json. Starý passed.json sám o sebe generovanie nepovolí. Ak sa líši počet tokenov pri prípadnej generácii, pôvodná kontrola prompt_eval_count beh zastaví. Táto evidencia nedokazuje identitu interných tokenových ID v priebehu generovania.

## Reprodukcia a návrat

Prepočet dáva 44 odlišných kompletných požiadaviek v 2×2 a 6 ďalších SQL kontrol. Každý z 50 slotov sa vykoná najviac raz. Zdieľané odpovede sa rozvinú na 96 buniek. SHA-256 requests.jsonl je 6081cf8bacb849f7692137908ff57d6b02e45643712896a52137abe5a1727ba1. [Matica](design.csv), [kontrola tlaku](pressure.csv), [šablóna](outcomes-template.csv), [MS1 postup](HANDOFF.md).

Z repo možno overiť aktuálny balík cez `python -B tests/Test-G124B1.py`. Potrebné sú pôvodný archív, G124B1-plan.json a G124B1-tokenizer.json vedľa repo. Test blokuje sieť a nahrádza generovanie prázdnou kontrolou vstupu do transportu. Overuje aj zlyhanie pri chýbajúcom tlaku, manipulácii so sledom a zmenenom dôkaze. Plán vytvoril PS5.1 cez `tests/Invoke-G124A.ps1 -B1 -SurrealBinary ../G123-surreal.exe -OutputFile ../G124B1-plan.json`. Neprepisovať zmrazené vstupy ani mapovanie. Nový build používa nové kódy buniek.

Návratový import na Core: `python -B research/g2/G124B/import_core.py RESULT_ZIP EXPECTED_SHA256 NEW_DIRECTORY B.1`. Pri následnej analýze použiť `python -B research/g2/AnalyzeG124A.py telemetry.csv outcomes.csv NEW_DIRECTORY --b1`. Pracovné hranice, párové kontrasty a jednotka neistoty ostávajú podľa G12.4-B.
