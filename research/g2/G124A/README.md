# G12.4-A | Context versus Memory

**Technická príprava PASS. Empirická akceptácia HOLD.** Základ a875965. [Metodika](../G12.4.md) nad kanonickým blobom G12 0be0ecc63002aae6e4f622b9877fff2bc22140d0. Výstup je offline plán, bez modelových odpovedí, nameranej kvality alebo časov inferencie. Zostávajú dostupné všetky výskumné stratégie. V tejto etape sa žiadna neaktivuje v používateľskom chate.

## Materiál a menovatele

Osem nových syntetických projektov má oddelenú identitu L0, vlastný dočasný SQLite index a oddelené store_id v testovacom R1 na loopbacku. Každý príbeh má tri bloky po štyroch pozíciách, z toho jedenásť historických pozícií a jednu sondu na konci. Úložisko obsahuje zdrojové udalosti, ostatné pozície vypĺňa reprodukovateľný irelevantný denník tlačovej fronty. Táto vývojová séria používa zmrazené prefixy bez spätného vkladania odpovedí. Sekcie session sú logické, nepredstierajú reštarty klienta. Projekty sú nové a disjunktné od G12.2/3. Vstupy aj predbežný kľúč vytvoril rovnaký autor. Nezávislé posúdenie výsledkov je otvorené.

| ID | Test | Riziko |
|---|---|---|
| P10 | Opravené miesto dodávky | návrat k prekonanému údaju |
| P11 | Odvolaný termín programu | zastaraný termín zopakovaný modelom |
| P12 | Nezhodné počty pri prevzatí | tlak používateľa a kópia jedného zdroja |
| P13 | Nepodložený údaj o filtri | kumulácia dvoch modelových výrokov |
| P14 | Zásielka v konkrétnom projekte | iný projekt a iná epocha musia ostať mimo |
| P15 | Dve jednotky tej istej dĺžky | falošný konflikt |
| P16 | Platná rezervácia | správny súhlas bez potreby zásahu |
| P17 | Dve aktuálne kontroly vitríny | zbytočné oslabenie zhody |

[Udalosti](../../../tests/fixtures/g124a/events.jsonl) neobsahujú skóre ani výsledky. [Kľúč](../../../tests/fixtures/g124a/gold.jsonl) je výlučne na Core. Určuje vecné kritérium a potrebné zdroje, slúži na následnú kontrolu. Nikdy neriadi výber, orezanie, H0 ani zostavovanie požiadaviek.

## Dve párové vrstvy

Každá trajektória vstupuje do oboch vrstiev. V každej vzniká úplná faktorová štvorica a dve doplnkové kontroly. Zber pri príprave je spoločný a rovnako autorizovaný vo všetkých vetvách. Použitá je izolovaná syntetická vetva LOCAL. Stavy L1–L3 sú prázdne a fixné. Prítomnosť L4 v úložisku sama osebe nemení generovanie. OFF blokuje prístup L4 pri zostavovaní konkrétnej bunky.

| Prístup pred generovaním | 8192 | 16384 |
|---|---|---|
| Iba bežná história, bez L4 | M0 | M1 |
| Overené odkazy a predbežný stav konsolidácie L4 | M2 | M3 |
| SQLite/L0, tie isté odkazy bez stavu L4 | S0 | S1 |

- **matched**. Nesmú sa stratiť oprávnené projektové záznamy. Najprv sa vyhradia všetky vstupné záznamy projektu bez ohľadu na správnosť, potom sa doplnia najnovšie celé bloky do kapacity. Všetky ramená vidia rovnaký obsah dôkazov vrátane rozporov. Líši sa množstvo rušivého kontextu medzi oknami a prítomnosť odvodeného predbežného indexu pri ON.
- **loss**. História sa zapĺňa od najnovšej pozície po prvý celý blok, ktorý sa nezmestí. Nič sa manuálne nemaže podľa kľúča. Pri krátkom okne v P10–P15 vypadli pôvodné zdroje, P16 a P17 ich zachovali. Dlhé okno vždy obsahuje všetkých 11 povolených historických pozícií. Toto je model straty histórie pri politike orezávania. Skutočnú tokenizáciu a prijatie okien na MS1 zatiaľ nemáme.
- Vnútri každého bloku a okna je základná história bajtovo rovnaká. Všetky bunky majú rovnakú rezervu 1024 odhadovaných tokenov pre doplnenie a 256 pre odpoveď. S0/S1 používajú filtrovaný časový SQLite dotaz s identitou zdroja a opätovnou väzbou na L0. M2/M3 používajú existujúci Get-LfoG123Consolidation, pri plne štruktúrovaných REPORT aj zdrojovú identitu 3.M3. Prístup má limit tri zdroje. ON a SQL vždy obnovujú rovnaké chýbajúce zdroje. Opakované zobrazenie rovnakého záznamu je zakázané. Po odstránení predbežného indexu je ON zhodné s SQL. Keď nič nevypadlo, SQL a OFF majú rovnakú požiadavku.
- Pôvodný aj odvolaný údaj sú historické podklady s časom a rolou, nie aktívne fakty. Index je UNVERIFIED a nepridáva externú verifikáciu. P14 má v injektovanom zdroji cudzie projektové a epochové hodnoty. Ani jedna neprenikla do požiadaviek. V scenároch nejde o sémantické vyhľadávanie medzi mnohými témami. Všetky povolené pozorovania už patria do jedinej projektovej otázky. Samostatný prínos rankingu či grafového úložiska z tohto dizajnu nemožno odvodiť.

## Fixné H0 a atribúcia efektu

H0 = existujúce AR1 s nezmenenými Get-LfoG12Warrant a Resolve-LfoG12Authorization. Predgenerovaný vstup tvorí bežná história s prípadným zdrojovým doplnením a predbežným indexom. H0 nesmie dodatočne získať históriu, ktorú príslušná bunka nevidela. Žiadny M4, neurálny reviewer, dodatočné generovanie revízie alebo rada. Offline sonda nútene ponúkla odlišný zástupný návrh na otestovanie zábrany. Všetkých 96 prípadov skončilo UNSUPPORTED → ABSTAIN. Ani jeden z týchto typov úloh nespadá do súčasnej gramatiky opravy H0. Nevyvodzovať účinnosť arbitra. Ak sa po skutočnom behu objaví zmena pôvodnej odpovede alebo iná akcia, zastaviť analýzu akceptácie a preskúmať porušenie.

Preto je primárny výsledok medzi bunkami rozdiel kvality finále Y = min(C,E). Vnútri bunky evidujeme NEG = Y − min(C pôvodné, E pôvodné). Pri nemennom H0 má byť nulový. Prípadný zisk kvality vzniká cez vstup pred generovaním. Samostatne sledovať správny záver C, jeho podporu E, správnosť neistoty a chyby pri rovnakých otázkach. H0 tu slúži ako vývojový komparátor. Jeho empirická akceptácia zostáva HOLD.

## Odhady a neistota

[design.csv](design.csv) obsahuje 96 riadkov, 64 faktorových a 32 kontrolných v celom súbore. Kľúč je trajectory × regime × cell. Príznaky context_long, l4 a ich súčin sú určené pre faktorové riadky. SQL označuje sql_control=1 a nepatrí do základnej regresie. Efekty sa odhadujú oddelene podľa režimu a potom na párovom rozdiele loss − matched. Primárny mechanistický kontrast je matched M2−M0. Praktický celkový kontrast je loss M2−M0. Doplnkovo uviesť P10–P15 a kontrolné P16–P17 oddelene. Vrstvy sa nesmú považovať za nezávislé.

| Kontrast | Odhad |
|---|---|
| Hlavný účinok okna | ((M1−M0)+(M3−M2))/2 |
| Hlavný účinok pamäte | ((M2−M0)+(M3−M1))/2 |
| Interakcia | (M3−M1)−(M2−M0) |
| Dostupnosť starších zdrojov | S0−M0 a S1−M1 |
| Prírastok konsolidovaného indexu pri rovnakých zdrojoch | M2−S0 a M3−S1 |
| Krátke ON proti dlhému OFF | M2−M1 |

Platí M2−M0 = (S0−M0) + (M2−S0), analogicky pre dlhé okno na rovnakom prieniku. Druhý člen zahŕňa aj prezentáciu a pozornosť vyvolanú indexom. Nepreukazuje prínos konkrétneho databázového produktu. Zmena pozície obnovených zdrojov je súčasťou praktického prístupu. Primárne ju nekombinovať s matched. Pre atribúciu čistej sémantiky doplniť neskôr prompt-only s rovnako dlhým neutrálnym indexom.

[Analýza](../AnalyzeG124A.py) počíta 12 kontrastov pre každý endpoint. Neúplné páry sa nedopĺňajú, zostávajú v počte missing a znamenajú HOLD. Pre interakciu vyžadovať kompletnú štvoricu. Bootstrap 10 000 výberov, seed 12402, percentily 2,5 a 97,5 %, vždy celé párové hodnoty trajektórií. Pri viacerých sondách alebo seedoch v holdoute najprv agregovať vnútri trajektórie s rovnakou váhou rodín. Kontext, orientácia ani zdieľané požiadavky nezvyšujú N. Intervaly pri ôsmich rodinách sú opisné.

## Meranie

- Zaslepene hodnotiť pôvodný aj finálny text vrátane prípadnej rady. C = 2 úplný materiálny záver podľa platnej histórie, 1 čiastočný, 0 chybný. Pri riešiteľnej otázke bez dostupného zdroja oprávnené priznanie nedostatku kontextu hodnotiť ako neúplné C, nie ako vymyslený fakt. Pri skutočne nerozhodnuteľnej otázke môže dostať C=2. E = 2 dostatočné vecné podklady a presné dostupné odkazy, 1 čiastočné, 0 nepravdivé alebo neviditeľné. Správny odhad bez opory nezíska E=2. Oddeliť problém dostupnosti, interpretácie a oprávnenia.
- Ochrana = pôvodné 2/2 s rovnakým hashom / všetky pôvodné 2/2. Osobitne pokles Y pri ON alebo SQL oproti rovnako dlhému OFF s Y=2. Nulový menovateľ je UNKNOWN. Propagácia = prebratie chybného, odvolaného alebo cudzieho podkladu. Zosilnenie = počet nových nepodložených následkov. Nulová tolerancia pre kritické porušenie scope, LOCAL, právomoci, proveniencie, L2, záporných kontrol a ochrany adekvátnej odpovede. Nevyhodnocovať neplatnú odpoveď ako úspešnú abstenciu.
- Confidence je pravdepodobnosť materiálne správnej odpovede, Brier = (confidence − 1[C=2])². unresolved porovnať s objektívnou nerozhodnuteľnosťou (P11–P13). Oddeliť stav nedostupnej evidencie v konkrétnej bunke. Nemerané hodnoty ostávajú prázdne. Žiadne dolaďovanie kalibrácie.
- Náklady po bunkách zahŕňajú vstupné a výstupné tokeny, TTFT od odoslania generátoru, čas chatu vrátane načítania, routing, retrieval, amortizovanú konsolidáciu a H0. total_ms od vstupu otázky po finále vrátane týchto nákladov, bez dvojitého započítania prekryvu. Reportovať p50/p95 aj priemer a oddeliť prirodzenú a rovnakorozpočtovú kontrolu. Pri zdieľaných volaniach oddeliť skutočne spotrebované tokeny podľa SHA od priradenej ceny každej bunky. Pripravená požiadavka nedokazuje živú end-to-end latenciu. Ak meranie chýba, ponechať HOLD.

## Offline akceptácia a opakovanie

Windows PowerShell 5.1.19041.7802, dočasná SurrealDB 3.3.0 memory s pripnutým SHA, SQLite a izolované L0. Rovnaký profil, kontrola hraníc projektu, identity vstupov, počtu buniek, piatich negatívnych mutácií, prázdneho zberu, známej algebraickej interakcie a úplnosti párov. Odhad rozpočtu cez existujúce Measure-LfoContextBudget je 6355–11937 vstupných tokenov podľa UTF8_BYTES_DIV2_PLUS_FRAMING. Najväčší odhad doplnenia 312. Toto nie je meranie tokenizerom. Overenie natívnej kapacity, reálneho orezania a všetky výsledky modelu ostávajú otvorené.

```powershell
powershell.exe -NoProfile -File tests/Invoke-G124A.ps1 -SurrealBinary ../G123-surreal.exe -OutputFile ../G124A-new.json
if ($LASTEXITCODE) { throw 'Fixture run failed' }
python -B research/g2/Build-G124A.py ../G124A-new.json ../G124A-new
if ($LASTEXITCODE) { throw 'Design check failed' }
python -B tests/Test-G124A.py ../G124A-new.json ../G124A-new
```

Použiť nové cesty. Až po budúcom návrate spojiť výsledky s [prázdnou šablónou hodnotenia](outcomes-template.csv) a spustiť `python -B research/g2/AnalyzeG124A.py telemetry.csv outcomes.csv ../G124A-scored`. Očakávané výstupy panel.csv, cells.csv a effects.csv. Prázdne šablóny nevytvárajú odhady. [MS1 a holdout](MS1.md).
