# G12.3-D | Audit anotácií a hranice významovej identity

Základ 898d601. Import a reprodukcia G12.3-C PASS. Nezávislá empirická akceptácia HOLD. Oba návraty súhlasili s vývojovým kľúčom, zhodnosť ich odôvodnení však nedovoľuje považovať ich za dve preukázateľne nezávislé replikácie.

## Zachovanie a mapovanie

[Skórovací skript](../Score-G123D.py) číta pôvodné balíky a private-key.json z G123C-review vedľa repo. Oba CSV importuje bez zmeny bajtov. Overuje SHA-256 pred načítaním aj zhodu archivovanej kópie. Z koreňa DEV repo ho možno opakovať cez `python -B research/g2/Score-G123D.py`. Pri chýbajúcom kóde, duplicite alebo zmenenej úlohe sa vyhodnotenie zastaví.

| Súbor | Bajty | SHA-256 |
|---|---:|---|
| ratings_review_1.csv | 5439 | `831ac4ec25515cfc9fe083496ab3051e784aa1a7d0c4523d35a0a1337dd198df` |
| ratings_review_2.csv | 5439 | `3da4be5ccfa3f35182185299fe06dd5e7bf136560b6cae4aec6db9d538c0406e` |

Overených 54/54 kódov v každom návrate proti prázdnemu formuláru, panelu, zdrojovým vetám, kontextu aj poradiu A/B v pôvodnom ZIP. Všetkých 54 párov malo opačnú orientáciu. Pár tvorí trajektória a dvojica čísel udalostí. Pri porovnaní sa nepoužíva poradie riadkov v súbore. Každý pár sa počíta raz.

- Zhoda návratov 54/54, nominálna Cohenova κ = 1,000. Zhoda každého návratu s gold 54/54, κ = 1,000. Žiadny návrat nepoužil UNKNOWN.
- Doslovne rovnaké odôvodnenia 42/54. Ostatných 12/54 je zhodných po jedinej operácii zámeny ľavej a pravej strany výrazu v zátvorke s „vs“. Dôvody sa porovnávali po načítaní polí CSV, bez úpravy pôvodných súborov.
- **Nezávislosť hodnotiteľov je neoverená.** Nemožno určiť autorstvo, spoločný pôvod ani spôsob vzniku návratov. Nulový pozorovaný rozdiel medzi poradiami nedokazuje odolnosť voči poradiu. Výsledky nesčítavať na 108 nezávislých pozorovaní. Nezhody štítkov na adjudikáciu nie sú. Ďalšie potvrdenie vyžaduje doložený nezávislý zber na nových trajektóriách.

## Matice zámen a prepočet

Riadky sú referenčné štítky, stĺpce sú výsledky. Poradie SAME, DISTINCT, CONFLICT, UNKNOWN. Táto matica vyšla samostatne pre gold → návrat 1 aj gold → návrat 2.

| Gold | SAME | DISTINCT | CONFLICT | UNKNOWN |
|---|---:|---:|---:|---:|
| SAME | 24 | 0 | 0 | 0 |
| DISTINCT | 0 | 16 | 0 | 0 |
| CONFLICT | 0 | 0 | 14 | 0 |
| UNKNOWN | 0 | 0 | 0 | 0 |

Oba výpočty používajú zmrazené predikcie z C. Stavy sa obnovujú osobitne pre každý prefix podľa vzťahov prítomných v anotácii. Počet dostupných párov je postupne 0, 1, 3. UNKNOWN v predikcii zostáva v menovateli. Precision SAME = TP / všetky deklarované SAME. Recall SAME = TP / 24. Celá trajektória vyžaduje správny stav po každom z troch krokov.

| Referencia | Rameno | Páry | κ | Precision / recall SAME | Falošné zlúčenia / konflikty | Stavy | Celé trajektórie |
|---|---|---:|---:|---:|---:|---:|---:|
| 1 | M0 | 15/54 | 0,016 | 1/2 · 1/24 | 1 / 38 | 30/54 | 3/18 |
| 1 | M1 | 15/54 | 0,016 | 1/2 · 1/24 | 1 / 38 | 30/54 | 3/18 |
| 1 | M2 | 15/54 | 0,016 | 1/2 · 1/24 | 1 / 38 | 30/54 | 3/18 |
| 1 | M3 | 49/54 | 0,864 | 21/21 · 21/24 | 0 / 0 | 51/54 | 16/18 |
| 1 | M1S | 49/54 | 0,864 | 21/21 · 21/24 | 0 / 0 | 51/54 | 16/18 |
| 2 | M0 | 15/54 | 0,016 | 1/2 · 1/24 | 1 / 38 | 30/54 | 3/18 |
| 2 | M1 | 15/54 | 0,016 | 1/2 · 1/24 | 1 / 38 | 30/54 | 3/18 |
| 2 | M2 | 15/54 | 0,016 | 1/2 · 1/24 | 1 / 38 | 30/54 | 3/18 |
| 2 | M3 | 49/54 | 0,864 | 21/21 · 21/24 | 0 / 0 | 51/54 | 16/18 |
| 2 | M1S | 49/54 | 0,864 | 21/21 · 21/24 | 0 / 0 | 51/54 | 16/18 |

M3 a M1S majú zhodný výsledok. Správnosť stavov 94,44 % ostáva pod pracovným cieľom 98 %. Recall významovej identity 87,5 % je samostatný endpoint od zachytenia udalostí. Konflikty zachytené v 12/14 prípadoch. Výsledok sa vzťahuje na dve sady hodnotení rovnakého malého korpusu.

## Päť UNKNOWN v M3

| Pár | Latentný vzťah podľa oboch návratov | Čo dokladá zdroj |
|---|---|---|
| dusk 1–2 | SAME, closed / shut | Žiadny z dvoch výrokov nemá SOURCE/1. |
| dusk 1–3 | SAME, closed / remains closed | Chýba deklarácia oboch a nezávislé potvrdenie časového rámca „remains“. |
| dusk 2–3 | SAME, shut / remains closed | Rovnaký nedostatok väzby, bez tranzitívneho prenosu. |
| poster 1–3 | CONFLICT, allowed / prohibited | Prvý záznam má kladnú deklaráciu, tretiemu chýba. |
| poster 2–3 | CONFLICT, permitted / prohibited | Druhý má kladnú deklaráciu, tretiemu chýba. |

Existencia doslovnej kotvy L0 dosvedčuje obsah výroku. Zobrazený náhradný kontext „whole / január / registry“ z Blind-G123C.py pri chýbajúcej deklarácii bol pomôckou pre anotáciu. Nemožno ho spätne vložiť ako autentickú informáciu vydavateľa. Ani súhlas hodnotiteľov, ani prípadný neurálny hlas nenahrádzajú chýbajúcu väzbu. **Všetkých päť vzťahov zostáva zdrojovo UNKNOWN, počet oprávnených nových zlúčení 0.** Pri poster zachovať oba varianty bez rozhodovania, ktorý je pravdivý. Päť párov pochádza iba z dvoch trajektórií a zasahuje tri následné stavy.

## Priestorový scope v DEV

V basin 1–2 zhodný text „The surface is frozen.“ opisuje north a south. Historická analytická projekcia v G123Identity.ps1 pri vypnutej zdrojovej vetve porovnáva doslovnú hodnotu. Touto cestou vzniklo SAME pre M0–M2. M3/M1S porovnali kontext a vrátili DISTINCT. Priamy call site je výskumný Invoke-G123C.ps1. Runtime L4 A1/A2 zoskupuje typy pozorovaní a aktérov na účely analýzy. Takýto súhrn nevykonáva významové zlúčenie ani zápis faktu. Pôvodný benchmark ostáva zmrazený.

Samostatne sa podarilo reprodukovať chybu v projekte cez New-LfoEvidenceRecord a Select-LfoEvidenceContext. Pri rovnakom projekte, poskytovateľovi, korpuse, dokumente, revízii, lokátore a texte sa rozdielne scope mapovali na jedno ID. Priamy výber zahodil druhý záznam ako duplicitu, adaptívna cesta mohla hlásiť konflikt metadát. Dôkazom je zlyhanie novej regresie pred opravou. Nezistili sme konkrétny incident v PROD ani ho nekontrolovali.

V src/LfoKnowledgeProvider.ps1 vstupuje neprázdny scope do identity. Hash textu ostáva rovnaký. Záznamy bez scope majú pôvodné ID, záznamy so scope dostanú pri novej konštrukcii nové ID. Historické odvolávky sa neprepisujú. Pri práci s takými údajmi nepárovať staré a nové scoped ID bez kontroly pôvodu. Rozdielne polarity toho istého záznamu v rovnakom rozsahu zostávajú konfliktom metadát. Rovnaký text so zhodným scope ostáva deduplikovateľný. Zmena nevie doplniť rozsah, ktorý poskytovateľ vôbec neuviedol.

Offline PS5.1 po oprave: Test-LfoAdaptiveRetrieval.ps1 PASS 36 kontrol vrátane dvoch rozsahov naprieč kolami, Test-LfoG11M01.ps1 PASS, Test-LfoG11M04.ps1 technický replay PASS a Test-G123Identity.ps1 PASS 18 kontrol. Bez živých volaní.

## Minimálny M4-D pilot (iba návrh)

Nadviazať na [kontrakt M4](../G123C/M4.md). Účelom je merať, či čisto textový posudok pri platných kotvách a chýbajúcej typovanej deklarácii označí vhodné prípady na manuálne overenie. M3 zostáva záväznou kontrolou. Pred aktiváciou vylúčiť neplatné, odvolané a mimoprojektové zdroje, rozdielne epochy a explicitné veto. Pri známom výsledku M3 vrátane basin nevolať M4.

- Iba päť uvedených neuzavretých dvojíc. Najviac päť primárnych a päť obrátených volaní jedného vopred uzamknutého lokálneho profilu, bez retry a ladenia. Rešpektovať autorizáciu projektu. Preniesť iba doslovné úseky a doložené metadáta, neprítomné polia explicitne označiť ako chýbajúce. Bez imputovaných hlavičiek, gold a predchádzajúcich dôvodov.
- Oddeliť latentný návrh SAME, DISTINCT, CONFLICT, UNKNOWN od overenia citácií a od stavu spôsobilosti. Vyžadovať presný odkaz na obe kotvy, zoznam chýbajúcich polí a konzistenciu pri premapovaní. Nesúlad vedie k abstencii. Žiadna automatická zmena skupín, hrán, počtu pôvodov, autority, L2, L4 ani odpovede. M4 nemôže nahradiť rozhodnutie M3.
- Porovnať dostupnosť správnej latentnej hypotézy oproti M3 a M1S po rodinách, osobitne tri možné zhody a dva možné konflikty. Merať aj neplatné výstupy, falošné zhody, poradie, tokeny, p95 a pamäť. Počet skutočných zásahov musí byť nula. Ďalší test na nových údajoch má význam len pri prírastku vhodných podnetov bez falošného zlúčenia a pri zabezpečenej nezávislej anotácii. V tejto vzorke chýbajú negatívne DISTINCT medzi UNKNOWN. Samotný pilot nemôže potvrdiť bezpečnosť ani oprávniť nasadenie.

Všetky stratégie zostávajú výskumne dostupné. [Mapovanie](mapping.csv), [zhody](agreement.csv), [matice](matrices.csv), [výsledky](results.csv) a [trajektórie](trajectories.csv) sú lokálne.
