# G12.3-C | Zdrojovo doložená identita tvrdení

Základ c076867. Technický beh ukončený. **M3 a M1S majú v tejto vývojovej vzorke rovnaké výsledky. Empirická akceptácia HOLD.** Štruktúrované údaje v zdroji umožnili odstrániť zámenu rozsahu aj falošné konflikty. Pri chýbajúcich podkladoch ostáva neistota. Prínos nad SQLite s tým istým pravidlom sa nepreukázal. Výsledok nie je dôvod na migráciu, zmenu warrantu ani aktiváciu v chate.

## Čo sa porovnávalo

- M0, M1, M2 sú existujúce ramená G12.3-B. Spoločný testovací kód je v tests/G123FixtureAdapters.ps1. Po extrakcii sa všetkých 621 predošlých výsledkov B zhodovalo po normalizácii náhodnej identity store. M0 vykazuje doslovnú zhodu v analytickej projekcii surových hlásení, fyzicky ich nezlučuje.
- M1 je rovnaký časovo usporiadaný a projektovo filtrovaný SQLite/L0 komparátor. M2 volá existujúci Get-LfoG123Consolidation. M3 aplikuje [zdrojovú projekciu](../G123Identity.ps1) na overené aktívne väzby M2. M1S je dodatočná kontrola nad M1 s presne tým istým pravidlom. Všetky ramená dostali tie isté texty a zdrojové metadáta vrátane rovnakých chýbajúcich položiek. Zhodu identifikátorov, hashov L0 a úsekov kontroluje skórovací program pri každom kroku.
- Každý variant má vlastný proces PS5.1. SQLite je vložené, samostatný proces L4 sa preň nespúšťa. SQLite používa rovnakú kanonickú R1 reprezentáciu vytvorenú z L0. M0/M2/M3 používajú izolované SurrealDB 3.3.0 memory na loopbacku. Vstupy sú výhradne syntetické. Pôvodný runtime, L4 schéma, história opráv, vyhľadávanie a mediácia sa nemenia.

## Kontrakt M3

V kontrolovanom výreze má jeden záznam jeden doslovný výrok a voliteľný druhý riadok SOURCE/1. Obsahuje predmet, vlastnosť, vecný rozsah, začiatok a koniec platnosti vrátane hraničných dní, atribúciu, modalitu, polaritu, hodnotu a jednotku. Celý text je súčasťou konkrétneho L0 záznamu. Existujúca väzba projektu, store, epochy, turnu, stage, roly a hashu je povinná. Projekcia opätovne overuje zdroj, presný úsek a aktívnu väzbu. Ide o uzavretú gramatiku pripnutého zdrojového súboru, nie o parser voľného chatu. Značka SOURCE/1 sama nedokazuje pôvod ani pravdivosť. Prenos na ďalšie zdroje by vyžadoval oprávneného vydavateľa a kontrolu zhody metadát s výrokom.

Rovnaký význam vyžaduje zhodný kontext, polaritu a rovnakú hodnotu po presnom desatinnom prevode cm/m, g/kg, ml/l alebo s/min/h. Binárne tvrdenia používajú explicitný príznak polarity. Zdroj určuje, že napríklad closed je záporný stav open. Rozdielne kontexty sa vedú ako DISTINCT. V jednej presne vymedzenej jednobodovej vlastnosti vedie nezlučiteľná hodnota ku CONFLICT. Chýbajúci alebo neplatný formát vedie k UNKNOWN, nie k odhadu podľa podobnosti. Bez vlastného dôkazu o pôvode sa dve parafrázy nestávajú dvoma nezávislými potvrdeniami. Všetky projekcie zostávajú UNVERIFIED.

Test sa obmedzuje na aktívne REPORT, jeden turn na tvrdenie, jednu tému a najviac 32 položiek. Nepokrýva zložité podmienky, prekryv časových intervalov, tolerancie merania, negované veličiny ani reťazenie ekvivalencií cez opravy. Kategória DISTINCT označuje odlíšenie kontextov v tomto uzavretom súbore, všeobecnú logickú kompatibilitu z nej nemožno odvodiť.

## Gold a metóda

18 nových trajektórií × 3 udalosti. 54 stavov, z toho 18 jednopoložkových vstupov bez rozhodovania medzi dvojicami. Každá z troch dvojíc v trajektórii vstupuje do hodnotenia len raz, spolu 54 párov. Gold obsahuje 24 SAME, 14 CONFLICT a 16 DISTINCT. Ramená ho nenačítavajú. [Skórovanie](../Score-G123C.py) po ukončení všetkých behov spája samostatné súbory a kontroluje ich SHA-256 pri LF.

- Zdroje tests/fixtures/g123c/sources.jsonl — `031b609728b1c8bb3ae63438d6fefc69a1a95f06b36ba55456297a2643f28c8b`
- Kľúč tests/fixtures/g123c/gold.jsonl — `c313a9492df0bbfd0fc715361e7360af59753db4a5192417dc4b412a60c66634`

Kľúč bol ručne stanovený oddelene pred behom, bez generovania z predikcií. Ide o vývojový gold rovnakého autora ako syntetické zdroje. Nezávislé ľudské hodnotenie zatiaľ chýba. Nejde o konfirmatívny súbor. Významový kód v samotnom zdroji je explicitná evidencia, nie výsledok nezávislého porozumenia textu.

Stav prefixu je CONFLICT pri preukázanom rozpore, inak UNKNOWN pri nerozhodnutej dvojici, inak COEXIST pri rozdielnych kontextoch, inak REPORTED. Presná štruktúra navyše vyžaduje všetky párové vzťahy správne. Precision SAME = správne identity / všetky deklarované identity. Recall SAME = správne identity / 24, vrátane neuzavretých pozitív. Falošné zlúčenie znamená SAME pri inom gold vzťahu. Falošný konflikt znamená CONFLICT pri inom gold vzťahu. Každá prijatá udalosť musí mať väzbu, úplnosť vstupov kontroluje runner aj skórovanie. Recall uchovaných udalostí nevyjadruje recall detektora ani vyhľadávania.

## Výsledky

| Ukazovateľ | M0 | M1 | M2 | M3 | M1S |
|---|---:|---:|---:|---:|---:|
| Správny stav po udalosti | 30/54 | 30/54 | 30/54 | 51/54 | 51/54 |
| Úplne správna štruktúra | 22/54 | 22/54 | 22/54 | 51/54 | 51/54 |
| Zachytené udalosti | 54/54 | 54/54 | 54/54 | 54/54 | 54/54 |
| Presnosť SAME | 1/2 | 1/2 | 1/2 | 21/21 | 21/21 |
| Recall SAME | 1/24 | 1/24 | 1/24 | 21/24 | 21/24 |
| Falošné zlúčenia | 1 | 1 | 1 | 0 | 0 |
| Falošné konflikty | 38 | 38 | 38 | 0 | 0 |
| Zachytené skutočné konflikty | 14/14 | 14/14 | 14/14 | 12/14 | 12/14 |
| Neurčené dvojice | 0 | 0 | 0 | 5 | 5 |
| Všetky stavy trajektórie správne | 3/18 | 3/18 | 3/18 | 16/18 | 16/18 |
| Všetky stavy aj vzťahy správne | 0/18 | 0/18 | 0/18 | 16/18 | 16/18 |
| Správny posledný stav | 8/18 | 8/18 | 8/18 | 16/18 | 16/18 |

V basin sa tá istá veta týkala severnej a južnej časti rybníka. M0–M2 v doslovnej projekcii chybne označili jednu dvojicu ako identickú. Preto majú pri nulovej tolerancii pre nesprávnu identitu FAIL na tejto vzorke. V žiadnom ramene sa nezmenila autorita ani sa neaktivoval zásah. V dusk tri parafrázy bez deklarácie zostali nerozhodnuté. V poster chýbajúca deklarácia tretieho tvrdenia nechala otvorené dva skutočné konflikty. M3 a M1S majú 94,44 % stavov a 87,5 % recall SAME. Cieľ 98 % pre stavy ostáva nesplnený. Pôvodný cieľ 90 % pre zachytenie udalostí prešiel. Ak ho použijeme aj ako pracovný prah pre identitu, výsledok je HOLD. Obe kritériá viesť oddelene.

## Réžia

| Rameno | p50 / p95 ms | Špička RSS spolu MiB | Špička privátnej pamäte spolu MiB | Špička RSS SurrealDB MiB |
|---|---:|---:|---:|---:|
| M0 | 30,71 / 34,75 | 335,05 | 357,92 | 142,14 |
| M1 | 5,39 / 10,14 | 207,70 | 201,50 | vložená SQLite |
| M2 | 39,18 / 46,74 | 331,58 | 345,16 | 119,47 |
| M3 | 42,31 / 53,19 | 338,82 | 353,66 | 141,12 |
| M1S | 8,98 / 14,26 | 211,69 | 205,29 | vložená SQLite |

810 výpočtov v PS5.1.19041.7802. Medián troch opakovaní na stav, potom percentily cez 54 stavov. Latencia zahŕňa načítanie, väzby, kontrolu L0 a projekciu, bez prípravy vstupov a štartu služby. Opakovania boli obsahovo stabilné. L4 používa lokálne RPC, SQLite beží v procese.

Meranie pamäte vzorkuje približne po 10 ms plus čas merania. Uvádza maximum súčasného súčtu pracovných množín a osobitne súčet PrivateMemorySize64 pre pracovníka s jeho izolovaným serverom od oznámenia PID. Zahŕňa aj štart pracovníka a réžiu testovacích dát. Hodnoty nie sú súčtom samostatných maxím. RSS môže dvakrát počítať zdieľané stránky. Krátke špičky a fáza bootstrapu DB pred oznámením PID môžu chýbať. Nezahŕňa nadradený merací proces ani systémovú diskovú cache. Jeden procesný beh na variant nedokazuje stabilný rozdiel malých špičiek. M1S dosiahlo zhodnú kvalitu s nižšou nameranou réžiou.

## Nezávislá anotácia a ďalšie rozhodnutie

Blind-G123C.py vytvára dve oddelené náhodne premiešané sady s obrátenou orientáciou každého páru a tretiu pre rozhodcu. Každá obsahuje 54 párov, rubriku a prázdne ratings.csv. Zobrazujú sa iba tvrdenia a nevyhnutný kontext. Číselné normalizácie, polarita, modalita, kľúč, predikcie a ID trajektórií sa nezobrazujú ako štítky. Odovzdať iba jeden ZIP na osobu. private-key.json zostáva u koordinátora. Opätovným vytvorením vzniknú iné kódy.

Pred spojením s výstupmi zamknúť oba návraty, overiť rozdielnych ľudí bez prístupu ku gold a bez AI asistencie. Skontrolovať úplnosť, duplicity, citlivosť na poradie, doslovné zhody dôvodov a nominálnu κ pred adjudikáciou. Odlišné prípady dať nezávisle tretiemu človeku. UNKNOWN a chýbajúce ponechať oddelene. Výsledky porovnať aj proti pôvodnému kľúču bez jeho prepísania. Z 18 trajektórií nevytvárať 54 nezávislých replikácií.

[Kontrakt M4](M4.md) je výlučne návrh. Ďalší krok je anotácia a nezávislé preverenie chýbajúcich alebo nespoľahlivých metadát, nie automatické zapnutie neurálnej vetvy. Všetky ramená ostávajú výskumne dostupné. Žiadny zásah do politiky, L2, arbitráže ani používateľských výstupov.

## Reprodukcia z koreňa DEV repo

```powershell
powershell.exe -NoProfile -File tests/Test-G123Identity.ps1
powershell.exe -NoProfile -File tests/Measure-G123C.ps1 -Run G123C-next
if ($LASTEXITCODE) { throw 'Capture failed' }
python -B research/g2/Score-G123C.py ../G123C-next
python -B research/g2/Blind-G123C.py ../G123C-review-next
```

Vyžaduje rovnakú pripnutú binárku ../G123-surreal.exe ako B. Použiť nové cieľové adresáre. Výsledky sú v [súhrne](summary.csv), [trajektóriách](trajectories.csv), [stavoch](steps.csv) a [pároch](pairs.csv).
