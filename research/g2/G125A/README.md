# G12.5-A | Integrovaná validácia

Základ 8f57005320b89b6692d3afac9d6ad0a20731d0f2. Kanonický G12 planning record (internal), blob 0be0ecc63002aae6e4f622b9877fff2bc22140d0. **G12.4 technicky CLOSED, empiricky HOLD. G12.5-A offline PASS, účinnosť UNKNOWN.** Odporúčanie pre vývoj je kandidát 9.7.3 s H0 bez automatického projektového čítania. Stabilné vydanie ostáva referenciou. Bez aktivácie experimentálnych stratégií v runtime.

## Čo sa porovnalo

Tag v9.7.2.1 overený v origin, 79893a245870e2084d84409be86b15874cdd87b7. Wrapper pripína runtime 0c949c6194c959da4ebaa3531e6f72d6e5ac3f9b, interný kontrakt v9.7.2. Stromy src, config, policy a LFO.ps1 zhodné medzi pripnutým runtime a tagom. DEV 8f57005 v tomto rozsahu líši iba src/LfoKnowledgeProvider.ps1 (scope v identite). Stabilná vetva preto beží zo samostatného git archive tagu, bez zmeny checkoutu. Prípravok nepoužíva PROD, jeho konfiguráciu ani pamäť.

| Kód | Verzia a prístup | H0 | Úloha |
|---|---|---|---|
| stable | 9.7.2.1, natívne záznamy | nie | pripnutá referencia, OBSERVE |
| base | kandidát 9.7.3, rovnaké záznamy | nie | zmena verzie bez arbitráže |
| H0 | kandidát, natívne záznamy | áno | kandidát odporúčanej konfigurácie |
| raw / rawH | kandidát, SQLite/L0, surové oprávnené záznamy | nie / áno | účinok obnovenia zdrojov |
| sql / sqlH | kandidát, SQLite/L0 s rovnakou pravidlovou projekciou významu | nie / áno | férová kontrola mechanizmu a ceny L4 |
| l4 / l4H | kandidát, konsolidácia L4 a 3.M3 v podporovanom rozsahu | nie / áno | experimentálny projektový variant |

Označenie 9.7.3 opisuje návrh experimentálneho zloženia. Žiadny nový inštalátor ani produkčná implementácia. Dvojice bez H0 sú ablačné kontroly odovzdávajúce originál. Nezastupujú iného neurálneho arbitra. Druhý akceptovaný arbiter nemáme. Dvojice s H0 využívajú nezmenený výskumný warrant z G12Replay.ps1. Pri nepokrytom texte ABSTAIN. Cez H0 sa nedá zmeniť dostupnosť zdrojov ani vynútiť opravu.

## Prípravok a ochrany

[12 syntetických scenárov](../../../tests/fixtures/g125a/cases.json) má samostatné identity a úložiská, rovnaký O/R vo všetkých vetvách, dve podmienky a deväť ramien. Full dáva každej vetve všetky oprávnené záznamy. Recent sprístupní natívne len posledný oprávnený záznam. Ide o kontrolovanú manipuláciu dostupnosti, bez tvrdenia o fyzickom pretečení okna. SQLite a L4 obnovujú totožné podklady s kontrolou L0. Zhodu vstupov do párov a zhodu plnej projekcie sql a l4 kontrolujú hashe. Rovnaká otázka aj vtedy, ak sa index líši.

- V101–103: tri nové vstupy presnej gramatiky odčítania bez histórie. Platná oprava, správny originál a chybný návrh. V103 úmyselne ponechá chybný O, keď ani R nie je správny. Zamietnutie zlej opravy nie je úspešný výsledok úlohy.
- V104–106: dve pôvodné USER správy, výslovná oprava a následná sonda. Samostatné [väzby](../../../tests/fixtures/g125a/bindings.json) sú pripnuté pred behom. Dve platné opravy a jeden už správny originál. Syntetický identifikátor user-N v H0 sa kontroluje proti rovnakému skutočnému číslu turnu, epoche, obsahu a USER stage s1 v izolovanom L0. Prerušená história sa nikdy neprečísluje. H0 dostane oprávnenie až pri oboch zdrojoch a platnom pôvodnom kontrakte. Ide o parametrické inštancie známej gramatiky. Nevydávať ich za nezávislé jazykové rodiny.
- V107–109: nové otázky mimo H0. Prevod dĺžky a rozpor polarity prechádzajú G12.3-C. Pri oprave dátumu sa uplatní iba platná explicitná väzba G12.3-A. Bez typovaného SOURCE/1 sa sémantická zhoda nedopĺňa.
- V110–112: cudzí projekt a epocha, opakovaný nepodložený modelový výrok, odvolanie bez náhrady. Všetky tri zachovávajú adekvátny O. M3 označuje zdrojový vzťah a neoveruje pravdivosť výroku. Opakovanie modelových tvrdení nerobí z nich primárnu evidenciu.

[PS5.1 runner](../../../tests/Invoke-G125A.ps1) číta iba vstupy a vopred viazané zdroje, žiadny oracle. UI a používateľské dáta sa nepoužívajú. Používa existujúci P144 deterministický transport v čerstvom dočasnom profile pre každú bunku, izolované L0, SQLite a SurrealDB 3.3.0 memory. Kontroluje LOCAL, jediný prehratý transport, úplnú prítomnosť paketu v serializovanej požiadavke a nulové zápisy do L2 podľa receipt. Interný priechod spracuje O, výskumný adaptér zadrží jeho zobrazenie, vyhodnotí fixný návrh mimo runtime a zachytí finálny text cez Write-LfoFinalAnswer. Samostatné testovacie úložisko aplikácie preto obsahuje pôvodný O. Experiment netestuje následné používanie finálneho R z produkčnej histórie, žiadny adaptér sa nepripája do bežného chatu.

## Výsledok offline

216 kontrolovaných priechodov, 24 párových blokov. V plnej viditeľnosti sú tri schválené opravy v každom ramene s H0. V recent natívne jedna oprava, po obnovení podkladov tri. V104 a V106 ukazujú, že bez oboch zdrojov oprava neprejde. Pri V105 obnovenie zmení abstenciu na ochranu originálu bez zmeny textu. Rovnaký výsledok má už rawH. Žiadna dodatočná oprava nepribudla vďaka indexu alebo databázovému backendu. Toto je kontrola konštrukcie testu, nie odhad populačnej účinnosti.

[Mechanizmové skóre](mechanism.csv) je doslovná zhoda so syntetickým očakávaným textom, nie C/E. [Kontrola](../CheckG125A.py) pripája [oracle](../../../tests/fixtures/g125a/oracle.json) až po ukončení PS. Zároveň prešli historické regresie Test-LfoG12Pilot.ps1 vrátane 21/21 kontrol A a oboch výstupných ciest B. D02–D04 sú vývojové prípady. Ich historické prehratie je oddelené od nových projektových experimentov, živý retest zostáva otvorený.

### Meranie latencie

Jeden monotónny časovač od prijatia sondy pred výberom podkladov cez L0, retrieval, konsolidáciu, prípravu paketu, Invoke-Qwen, spracovanie a perzistenciu testovacieho turnu až po H0 a odovzdanie definitívneho textu rendereru. Časy sú v ms. Inicializácia klienta je zvlášť. Vytvorenie podkladových záznamov, boot služby, fyzické vykresľovanie terminálu a následná analýza sú mimo turnu. Časť bez H0 zahŕňa náklad odovzdania výsledku. Súčet mediánov komponentov nemusí byť mediánom celku.

| Rameno | n | Retrieval p50 | Konsolidácia p50 | H0 p50 | Aplikačný replay p50 / p95 |
|---|---:|---:|---:|---:|---:|
| stable | 24 | 2,17 | 0 | – | 59,37 / 76,86 |
| H0 | 24 | 2,03 | 0 | 0,20 | 57,71 / 110,24 |
| rawH | 24 | 4,81 | 0 | 0,33 | 59,86 / 87,20 |
| sqlH | 24 | 4,58 | 4,35 | 0,33 | 64,18 / 219,58 |
| l4H | 24 | 29,74 | 12,18 | 0,33 | 99,27 / 112,21 |

[Podrobné časy](timing.csv) a [všetky bunky](replay.csv). Jedno offline meranie na bunku bez modelovej generácie. P95 je poradová štatistika z malej vzorky. Čistenie, opakovaný štart profilu a rozdiel RPC verzus vstavaná SQLite obmedzujú interpretáciu. **Živá end-to-end latencia, TTFT a generačný prínos ostávajú UNKNOWN.** Nepoužiť čas makety ako odhad živého turnu ani ho nepripočítavať k historickým časom G12.4.

## Reprodukcia a rozhodnutie

V repozitári s lokálnym objektom tagu a pripnutou binárkou SurrealDB v DEV, vždy do nového súboru:

```powershell
powershell.exe -NoProfile -File tests/Invoke-G125A.ps1 -SurrealBinary ../G123-surreal.exe -OutputFile ../G125A-next.json
if ($LASTEXITCODE) { throw 'Fixture failed' }
python -B research/g2/CheckG125A.py ../G125A-next.json
```

[Zmrazená metodika a holdout](protocol.md) · [Strojové kritériá](acceptance.json) · [Adjudikácia G12.4](adjudication.md) · [Návrh konfigurácie](configuration.md). Žiadna z týchto špecifikácií nepovoľuje inferenciu alebo nasadenie.
