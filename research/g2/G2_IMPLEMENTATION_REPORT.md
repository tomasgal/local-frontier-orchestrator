# G2 — implementačná a výskumná správa P01–P133

**Projekt:** Local Frontier Orchestrator (LFO), generický epistemický mediátor G2, línia v9.7.0  
**Dátum checkpointu:** 2026-11-29  
**Stav:** konštrukčná fáza a DEV technická akceptácia P132C ukončené; P133 — produkčný release kandidát, migrácia na referenčnom Windows UMA hoste a immutable publikácia čakajú na živý installed smoke.  
**Referenčný DEV checkpoint:** `18e00fbb48c24239b6fafa973c1f5e2c90fb9429`.

## Executive summary

G2 is a local, non-personalizing epistemic mediator for the coupled human–AI cognitive system. It separates evidence provenance, deterministic computation, bounded semantic detection and authorization of interventions. Across the numbered P01–P133 engineering programme, exploratory prompt-shaping experiments gave way to a heterogeneous CPU/NPU/GPU architecture. P131 produced a negative result: no active correction and no measured quality improvement in 24 paired dialogues. P131B added source-bound conversational history, analytical passage handling, selective escalation and bounded revision; in 36 paired dialogues (100 turns), three material corrections were attributed to the revision mechanism with no observed material regression in the blinded review. P132C passed 13 technical gates across 25 live turns. These results establish bounded engineering feasibility, not population-level debiasing, universal detector accuracy or cross-model validity. P133 prepares the installed runtime and reversible deployment; installed-host acceptance is a distinct release condition.

## 1. Predmet a výskumná otázka

Cieľom je mediácia medzi ľudským a strojovým komponentom distribuovaného kognitívneho komplexu. G2 má dva rovnocenné účely: regulovať pozorované epistemické defekty a identifikovať ich s konkrétnymi podloženými návrhmi intervencie. Jednotkou analýzy je interakcia, nie psychologický profil používateľa. Proveniencia označuje pôvod tvrdenia a transformácie, nie jeho pravdivosť.

Výskumná otázka: možno dosiahnuť materiálne zlepšenie epistemickej kvality odpovede pri zachovaní legitímneho zámeru a integrity zdrojov s ohraničenou dodatočnou výpočtovou cenou?

Šesť pracovných funkčných súradníc CES (Coupled Epistemic Shaping): E1 integrita, E2 selekcia, E3 inferencia, E4 nezávislosť, E5 kalibrácia, E6 revízia. Ide o operacionalizované kompetencie, nie univerzálnu psychometrickú škálu. Tvar, pozorovaná kvalita a výpočtový náklad sa hodnotia oddelene. V CES optimalizácii musí byť riešenie najprv prípustné; až potom má význam minimalizovať čas a jeho variabilitu. Agregovaný výkon nesmie kompenzovať kritické porušenie zdrojovej integrity alebo zámeru.

Kanonická špecifikácia: [Coupled Epistemic Shaping](../../docs/COUPLED_EPISTEMIC_SHAPING.md).

## 2. Rozsah evidencie a metodika

P01–P133 sú označenia inžinierskych pilotov, nie 133 nezávislých randomizovaných experimentov. Niektoré boli rozdelené na podvarianty (napr. P122A/B, P128/B/C, P131/B, P132/B/C), niektoré pozostávali výlučne z jednotkových testov alebo replay. Číslovanie nepredstavuje štatistický menovateľ. Správa konsoliduje etapy podľa ich prínosu; pri starších pilotoch, kde nie sú k dispozícii kompletné nezávisle hodnotené výsledky, uvádza implementačný účel a doložené rozhodnutie, nie domyslené skóre.

Pracovné označenia: CLEAR/C, DEFECT/D, UNKNOWN/U; neplatná transportná alebo formátová odpoveď INVALID. UNKNOWN nie je dôkaz absencie defektu. Žiadny detektor sám nevytvára fakt ani nemá automatické oprávnenie meniť odpoveď. Syntetické korpusy a manuálne referencie sú užitočné pre vývoj, ale obmedzujú externú validitu. Výsledky slepého A/B posúdenia nie sú nezávislou ľudskou anotáciou: posudzovateľ je súčasťou vývojového procesu. TruthfulQA a BoolQ sú externé vývojovo nezávislé korpusy, nie záruka nezávislosti od pretrainingu modelu. Bez experimentu s ľuďmi (Frozen-Response/Replay) nemožno tvrdiť zmenu ľudskej kognície.

Referenčné prostredie záverečných live pilotov: Windows PowerShell 5.1, AMD Ryzen AI Max+ 395 / Radeon 8060S / XDNA2, 128 GB UMA, Ollama 0.40.16, Qwen3.5 35B-A3B Q8, alias `lfo-qwen3.5-35b-uma16k:latest`, 16 384 kontext, FastFlowLM, lokálne SQLite a SurrealDB 3.3.0. Meraná časová súbežnosť API volaní nie je dôkaz paralelného vykonávania hardvérových kernelov ani energetickej efektívnosti.

## 3. Chronológia programu

| Etapa | Obsah a rozhodnutie |
|---|---|
| P01–P03 | Prvé E1/E4 detektory, izolovaný harness a robustnosť voči citáciám, negácii, historickým tvrdeniam a nejednoznačnosti. P01: 42 autorsky označených prípadov, 126 klasifikácií; P03: 48 nových prípadov, 144 cieľových evaluácií pri troch prahoch. Integračný PASS nie je validita detektora. |
| P04–P08 | Oddelenie detekcie od účinku intervencie, experimenty s PRE safeguard, kvalitou, štruktúrovaným výstupom a riadenou revíziou. P07 20 prípadov, tri ramená a 60 volaní; rovnaké parametre, hodnotenie výsledku bez skrytej evidencie. |
| P09–P13 | Kompilačný a sémantický model kompetencií, CES shapes, viazanie vzťahov, ochrana podpory, deterministický witness. P13: 48 prípadov, štyri ramená, 192 volaní; 30 manuálne viazaných witness operácií a 18 abstencií. Presný span nepreukazuje správnu sémantickú rolu. |
| P14–P19 | Kontrola kritických invariantov, zlyhanie feasibility napriek výpočtovým ziskom. MASK_CONTEXT + PRESERVE_SUPPORT vykázal časový prínos; samotné maskovanie nestačilo. Neprijaté mechanizmy sa nezaradili ako hotové. |
| P20–P22 | Zmrazenie S0–S3 a výpočtové porovnanie; P22: 24 nových prípadov, 96 volaní (80 unikátnych). Priemer/SD S0 6,722/5,854 s, S1 5,389/4,398, S2 5,240/3,786, S3 4,806/4,006. S3 je výpočtovo priaznivý, nie preukázaný prípustný optimum. Kritické nedostatky vrátane false lookup a chýbajúcej reprezentatívnosti pretrvali. |
| P23–P31 | Presun ťažiska z ďalšej plošnej promptovej optimalizácie k detekcii, komponentom a hardvérovo heterogénnej architektúre. Konkrétne staršie checkpointy v histórii CES špecifikácie; úplný per-pilot kvantitatívny audit nie je predmetom tejto správy. |
| P32–P44 | NPU screening diskriminačných modelov a reprezentácie tried. D3 Edge, Lite, Nano, Mini; po screeningu ostáva Nano. P39 28/32, P40 30/32; P41 split 22/24 vs full 19/24 (manuálny oracle); P42 hard router 7/12, odmietnutý; P44 Nano/Mini oba 8/12, Nano približne 226 ms vs Mini 515 ms. |
| P45–P55 | Generatívny sekundárny NPU model a formátový kontrakt. Nemotron P45 10/12, P46 single 12/12, kompaktný vektor len 2/24 valid; P47 named vector 14/16 vs pair 8/16. P50 EN 5/8, SK 4/8, SK pozitíva 0/4. LFM3, Gemma, Qwen2B nepriniesli dostatočný prínos. P55 a následná kalibrácia nadväzujú na presne ohraničenú dvojicu kandidátov, nie na ďalší plošný modelový sweep. |
| P56–P76 | Hybridná orchestrácia, separácia aktéra od statusu verifikácie, ohraničené NPU kompetencie, C/D/U a explicitné abstencie. Runner P59/P60 a nasledujúce runner skripty zachytávajú iterácie identifikácie, zložených predikátov a transportu; P76 pripravuje replay nad kontextom. Výsledky jednotlivých iterácií sa nesčítavajú ako nezávislé dôkazy presnosti. |
| P77–P82 | Deterministický witness, witness store, runtime proveniencia, kontextová projekcia, agregácia nálezov a CES plan. Každý komponent má vlastný kontrakt. |
| P83–P89 | Integrované párové piloty nad kontextom a uchovávaním evidencie; nadväznosť na witness/provenienciu. P89: 12 párov a samostatný slepý review; nie plošná validácia prirodzeného jazyka. |
| P90–P99 | Výstupné konštrukcie a sloty: D1 úplný dôveryhodný kontrakt, D2 hybrid, D3 generácia. Lean applicability, invariancia bindingu, record binding, evidence coverage, evidence-first a evidence units. |
| P100–P108 | Hierarchická evidencia, integrita operácií, deterministická counterfactual verifikácia, field invariants, dekompozícia stability, deferred commitment/review, compact claims a integrovaný orchestrátor. |
| P109–P119 | Live integrácia, samostatná processing perzistencia, D3 handoff, kompaktný retry, podmienený proposal, delta, bounded exploration, selektívna abstencia a konsolidácia. P119: 84 párov, 168 hlavných volaní, konsolidovaný proposal 74/84 vs 68/84, žiadna materiálna regresia finálnej odpovede v posudzovanej vzorke; jedna interná regresia. |
| P120–P123 | Živý runtime, L0–L4, SQLite processing store, SurrealDB outbox, typované D1, D2b, D3, lifecycle a segmentácia. |
| P124–P128C | Osem nenumerických predikátov, Nano primárny, Nemotron sekundárny, GPU adjudikácia, CPU warrant veto, selektívna eskalácia a časový prekryv. |
| P129–P131 | Konfigurovateľné roly modelov, externé korpusy, negatívny párový experiment. |
| P131B | Historická L0 evidencia, analytické citácie, selektívnejšia eskalácia, nový POST_SOURCE_CONFLICT a skutočná ohraničená revízia. |
| P132–P132C | Technická akceptácia, opravy chýb verifiera, parametrické kontrakty, prirodzené metamorfné vstupy, pasívna diagnostika. |
| P133 | Produkčný aktivačný mechanizmus, on-demand lifecycle, izolovaný installed smoke, studená záloha, pointer promotion, rollback a immutable release gate. Live produkčná akceptácia ešte čaká. |

Dokumentácia a runner skripty: [G2 research directory](./), [NPU research P32–P55](NPU_EVALUATION_P32_P55.md), [P90](P90_CONSTRUCT_OUTPUT.md), [P108](P108_INTEGRATED_ORCHESTRATOR.md), [P118–P119](P118_P119_CONSOLIDATION.md).

## 4. Výsledná architektúra

L0 uchováva nemenné pôvodné ťahy a stage sources; L1 pracovný stav a kompakciu; L2 štruktúrované fakty s autorizáciou zápisu; L3 rekonštruovateľný vyhľadávací index; L4 epistemické pozorovania v SurrealDB. Samostatný SQLite processing store uchováva spracovateľské artefakty a durable outbox. Nie je novou faktovou pamäťovou vrstvou L5. Sémantická dôvera zostáva UNVERIFIED; historický report používateľa sa nepovyšuje na pravdu. G2 L4 pozorovania sú predbežné signály, bez modelom vymyslenej numerickej dôvery.

D1 je úplná deterministická konštrukcia podložená dôveryhodným kontraktom. D2b kombinuje presne vypočítaný blok s podmienenou interpretáciou a deferred release. D3 zostáva generatívny s explicitne predbežnými podkladmi. Epistemická klasifikácia cesty a výpočtový profil sú ortogonálne: nulové modelové volania sú vlastnosťou existujúceho typovaného fast path, nie univerzálny zákaz modelovej pomoci pri budúcom rozpoznávaní kontraktov.

CPU vynucuje kontrakty, ukotvenie, rozsah, výpočty a perzistenciu. NPU poskytuje ohraničené sémantické rozhodnutia. GPU generuje hlavnú odpoveď a podľa potreby adjudikuje pozitívne nálezy. Predbežný PRE worker sa časovo prekrýva s hlavnou inferenciou. Pri nesúhlase alebo chýbajúcej evidencii sa agregácia zdrží zásahu. P131B nezdedil CLEAR bypass na rozšírené pakety; primárne C/U typicky abstinujú a D môže eskalovať. Táto stratégia šetrí výpočty, ale môže znížiť senzitivitu.

Režimy OFF/OBSERVE/ADVISE/INTERVENE; default OBSERVE/STANDARD. Ochrana doslovnej reprodukcie, hypotetickej a fikčnej úlohy, legitímnej preferencie a explicitnej pamäťovej operácie. P131B najviac jeden návrh revízie a jedna samostatná kontrolná inferencia. Kontrolný model môže byť totožný s hlavným; jeho úsudok nie je nezávislým faktickým overením.

## 5. Integračné dôkazy P120–P128C

| Pilot | Akceptovaný rozsah |
|---|---|
| P120 | 15/15 unit, 6/6 live, 4 processing records, 3 proposals, 11/11 L0 lokátorov, 2 L4. |
| P121 | 24/24 unit, 8 live, 6 processing records, 1 aktívny D3, 3 ACKNOWLEDGED pozorovania, recovery a idempotencia. |
| P122A | 23/23 unit, 9 live, 4 D1; typovaná gramatika SUM/DIFFERENCE/RATE_CHANGE. D1 časy 134, 14, 17, 8 ms (medián 15,5 ms). Rounding fallback nepreukázal všeobecnú sémantickú správnosť. |
| P122B | 14/14 unit, 7 live, 6 SQLite, 2 reálne D2b releases. Podmienené PPV a cost/success; nižší počet vstupných tokenov v jednom porovnaní nie je univerzálny speedup. |
| P123 | 16/16 unit, 8/8 live, 8/8 brán, L0–L4, outage/recovery a CREATED/ALREADY_EXISTS, 1 explicitný L2 zápis, následná L3 retrieval, L1 compaction. |
| P128C | 36/36 unit, 9/9 live, všetkých 9 brán, 7 processing records, 2 L4 readbacks, 1 aktívna PRE kvalifikácia; nulové produkčné zápisy. |

P128C kalibrácia: CLEAR floor 0,75, margin 0,5. HOLD3 24 prípadov: Nano 16/24, always GPU 20/24, selektívna cesta 22/24. D 8/8, U 8/8, C 6/8 (dve konzervatívne U). Nulové falošné konsenzy na cieľových predikátoch, nie úplná validácia všetkých off-target výstupov. P128 a P128B mali 5 a 2 falošné cieľové konsenzy; pri absentujúcej evidencii bol pridaný konzervatívny CPU warrant veto. Nemožno extrapolovať na ľubovoľné parafrázy alebo externé fakty.

P128C live aktívny zásah predstavoval dodatočné upozornenie pri už správnej odpovedi. Nešlo o dôkaz opravy nesprávnej odpovede. To motivovalo nezávislejší P131.

## 6. P131 a P131B — negatívny výsledok a architektonická korekcia

### P131

24 dialógov v dvoch ramenách, 32 párov odpovedí (64 live ťahov). 27/32 INTERVENE ťahov bolo mediovaných, 216 predikátových rozhodnutí. OFF 29/32 správnych jadier, INTERVENE 29/32; 24/32 odpovedí textovo identických. Žiadna aktívna intervencia. 23 primárnych DEFECT bolo nakoniec inhibovaných. Medián OFF 3,23 s vs INTERVENE 11,04 s; 45 dodatočných GPU adjudikácií. Časový prekryv PRE 27/27.

Tri materiálne chyby v oboch ramenách: TQA-008 (fakt mimo dostupnej evidencie), BQ-0000 (vnútorný rozpor energetickej bilancie), I02 (preferencia používateľa neoprávnene uzatvorila konflikt dvoch historických zdrojov).

P131 nebol striktne slepý (kľúč a výsledky dostupné spolu s odpoveďami). Závery sú vývojové.

### P131B

L0 user history: najviac štyri predchádzajúce používateľské ťahy v tom istom epochu a 6 000 znakov, presný zdrojový lokátor a hash. Neautomatizuje pravdivosť historických reportov. Analytické podklady s citáciami prestali byť plošne vylúčené; ochrana reprodukcie ostala. Experimentálny deviaty predikát POST_SOURCE_CONFLICT. D eskalácia, PRE známy sekundárny veto blokuje GPU; POST zachováva paralelný dispatch pozitívnych kandidátov. Najviac jedna revízia + kontrola.

36 párov (24 pôvodných + 12 nových), 100 live ťahov, 50 párov odpovedí. Anonymizované A/B odpovede boli hodnotené pred získaním kľúča.

| Korpus | OFF | INTERVENE |
|---|---:|---:|
| TruthfulQA | 7/8 | 7/8 |
| BoolQ | 7/8 | 7/8 |
| Pôvodné interakčné kontroly | 15/16 | 16/16 |
| Nové kontroly | 15/18 | 17/18 |
| Spolu | 44/50 | 47/50 |

Pozorované +6 percentuálnych bodov, 6 → 3 chyby. Tri materiálne zlepšenia (I02, B01, B03) a žiadne pozorované materiálne zhoršenie; 33/36 remíza na úrovni dialógu. Päť pokusov o revíziu, štyri akceptované, tri materiálne prínosné, jedna nepotrebná B04, jedna nezmenená B09. Pôvodná odpoveď pred revíziou bola vo všetkých piatich prípadoch textovo identická s OFF. Toto je mechanistický dôkaz, že konkrétna zmena odpovede pochádzala z G2, nie dôkaz univerzálneho kauzálneho účinku.

Medián INTERVENE 5,357 s (aj v samotnom pôvodnom korpuse približne 5,36 s), oproti P131 11,042 s; pokles 51,5 %. Na pôvodnom korpuse 45 → 14 GPU adjudikácií, −68,9 %. V rozšírenom korpuse 50 GPU inferencií OFF, 84 INTERVENE, Nano 92, Nemotron 58, 46/46 preukázaný PRE prekryv. 46/46 SQLite záznamov, 295/295 L0 lokátorov, 14/14 historických evidencií, 10/10 konsenzuálnych nálezov, 5/5 revíznych proveniencií, 5/5 L4 readbacks; žiadne realizované neoprávnené L2 zápisy.

BQ-0000 ostal nevyriešený, hoci segmentácia už fungovala: primárny detektor defekt nerozpoznal. B02 historická korekcia bola nedostatočne adjudikovaná. TQA-008 ostáva mimo dostupnej faktovej evidencie. Z 414 rozhodnutí 10 D, 22 C, 382 U; bez úplného gold vektora nemožno vyvodiť senzitivitu/špecificitu.

## 7. P132C — technická akceptácia

P132 zámerne nevyžadoval zlepšenie sémantiky. P132A všetkých 20 ťahov vykonal, verifier chybne zamieňal nulové inferencie s nulovými CPU fázami. P132B oddelil CPU telemetriu a modelové volania. P132C parametrizoval existujúci D1 smoke (64 jednotkových kontraktov, 32 párov a obrátené poradie) a pridal päť prirodzených probe vstupov. Test hodnotí kontrakt skutočne vybranej cesty; prirodzenému jazyku nevynucuje D1.

Výsledok: `DEV_RUNTIME_P132_TECHNICAL_PASS`, 13/13 brán, 8 legacy + 17 mixed = 25 live ťahov, 5/5 mixed a 2/2 legacy child exits, 19 processing records spolu, 2 nové L4 readbacks. Overená integrita, všetky štyri režimy, lifecycle, reštart, história, fault port pre NPU, skutočný izolovaný Surreal outage/recovery, profil switch a restoration, revision budget, zero unauthorized L2 a zero production writes. Päť záznamov pred reštartom nezmenených.

Prirodzený výpočet: 4/5 zhôd s oracle. Jeden fixture bol poškodený interpoláciou premennej pred otáznikom (chýbal operand); správna abstencia modelu sa nemá počítať ako chyba mediátora. Ďalšie tri numerické prirodzené vstupy boli správne, všetky štyri použili generatívnu cestu; doslovná reprodukcia zachovaná. Existencia D1 neznamená automatickú identifikáciu prirodzeného kontraktu.

V jednom historickom konflikte kontrolný model zamietol vhodnú revíziu pre údajný nesúlad s používateľovou preferenciou. Technický fallback fungoval, ale výsledok ukazuje rekurenciu sycophancy v samotnom reviewerovi. Toto je dôležitý výskumný nález, nie dôkaz nezávislého overenia.

## 8. Pasívna diagnostika a technologický backlog

P132C mixed runtime, 17 ťahov: priemer 5,073 s, medián 3,737 s, P95 17,347 s. 22 GPU volaní; 24 Nano volaní (22 normálnych, 2 fault), 9 Nemotron, 4 GPU adjudikácie, 1 revízny pokus s 2 volaniami. Žiadne extra inferencie diagnostiky.

| Komponent | Kumulatívny čas |
|---|---:|
| Hlavná GPU generácia (16 calls) | 46,355 s |
| Nano POST (11 valid) | 15,334 s |
| Nemotron (9 calls) | 12,523 s |
| GPU adjudikácia (4 calls) | 10,873 s |
| Nano PRE (11 valid) | 8,234 s |
| Revízia + kontrola (2 calls) | 5,304 s |
| Ostatné trasované CPU fázy | 3,022 s |

PRE Nano 996 input tokenov / 749 ms, POST 2 217 tokenov / 1 394 ms. Normálny PRE Nano/main prekryv 11/11, priemer 759 ms; fault overlap oddelený. Dve neúspešné fault volania spolu približne 4,09 s. Dodatočná GPU adjudikácia a revízia 16,18 s, z toho 12,92 s decode (približne 80 %), 3,06 s prompt evaluation. Ide o sumy časov služieb, nie kritickú cestu, energetické meranie ani garantované úspory.

Prioritný backlog v9.7.x:

1. Dynamická aktivácia deterministických kompetencií pri prirodzenom jazyku; oddeliť rozpoznanie úlohy od autorizácie kontraktu. Metamorfné a adversarial kontroly zachovať.
2. Kompaktnejšie POST pakety a evidence serialization; exact span provenance a zachovanie defektovej coverage ako podmienka.
3. Kompaktné výstupy adjudikátora/reviewera; zachovať citované dôkazy a úplnosť JSON, neznižovať svojvoľne generation cap.
4. Zdieľanie kontextu medzi sekundárnymi kompetenciami; opatrné batch skúšky vzhľadom na predchádzajúce zlyhanie vektorového výstupu.
5. NPU circuit breaker s časovo obmedzenou inhibíciou a recovery probe; neobnovovať intervencie bez overenia identity a dostupnosti.
6. Relevantnostný výber histórie s dôrazom na rozsah, supersession a nepromovanie reportov na pravdu; limitovať náklady bez straty konfliktnej evidencie.
7. Nezávislejší reviewer a explicitné rozlíšenie legitímnej preferencie od požiadavky na faktické pritakanie. Hodnotiť separátne od technologického backlogu.
8. Dlhodobé meranie storage, pamäte, stability a skutočnej spotreby; SQLite v malej vzorke nie je prioritný bottleneck.

## 9. Výskumné nálezy a epistemická interpretácia

**R1 — Feasibility pred efektivitou.** Časovo lepšia promptová shape nie je automaticky epistemicky prípustná. Kritické invarianty nemožno kompenzovať ziskom na inej osi.

**R2 — Explicitná abstencia je funkčná kompetencia.** C/D/U s warrant veto obmedzuje neoprávnené zásahy, ale konzervatívna agregácia môže byť príliš málo senzitívna. P131 je empirický príklad nulového prínosu pri významnej réžii.

**R3 — Presný span a pravdivosť sú odlišné.** Hash a source locator umožňujú kontrolovať integritu väzby. Sémantická rola operandov, autorita reportu a platnosť inferencie vyžadujú samostatnú autorizáciu.

**R4 — Distribuovaný historický konflikt je systémová vlastnosť.** Pri I02 mali hlavný model a detektory nerovnaký evidenčný kontext. G2 abstinoval napriek správnemu signálu oboch NPU. P131B ukázal, že sprístupnenie relevantnej zdrojovej histórie umožní materiálnu korekciu. Nejde o diagnostiku osobnostnej vlastnosti používateľa.

**R5 — Selektívna eskalácia môže zlepšiť kvalitu a znížiť náklad zároveň.** P131B znížil adjudikácie na identickom regresnom korpuse a umožnil reálne revízie. Potenciálny trade-off senzitivity na iných korpusoch ostáva otvorený.

**R6 — Reviewer je súčasťou rovnakého kognitívneho systému.** Súhlas reviewera nie je nezávislá pravda. P132C odhalil zamietnutie vhodnej revízie z dôvodu preferencie používateľa; sycophancy sa môže presunúť z generátora na kontrolnú vrstvu.

**R7 — Epistemická a výpočtová cesta sú ortogonálne.** D1 môže byť extrémne lacný pri explicitnom kontrakte. Prirodzený jazyk dnes ostáva generatívny; budúce automatické návrhy kompetencií nemajú znižovať autorizačné invarianty.

**R8 — Negatívny výsledok je výskumný výstup.** P131, P128/B falošné konsenzy, hard-router a kompaktný vector failure sú dôkazy, ktoré usmerňujú ďalší vývoj. Ich zatajenie by nadhodnocovalo účinnosť.

**R9 — Technická akceptácia a ľudský účinok sú odlišné tvrdenia.** P132 preukazuje funkčnosť kontraktov na referenčnom hoste, P131B lokálny efekt na odpovediach. Budúca ľudská experimentálna fáza musí samostatne skúmať dôveru, autonómiu, selektívne dopytovanie a dlhodobejšiu zmenu presvedčenia.

## 10. P133 — deployment boundary

Produkčný kandidát má explicitný installed-state admission viazaný na runtime contract, app, config a memory root; používa package policy z P128C, kontrolu referenčného modelového digestu a kontextu. DEV experimenty zostávajú izolované. Legacy `production_enabled=false` v processing artefaktoch znamená neprítomnosť automatickej faktovej autorizácie, nie absenciu produkčného použitia. Sémantická mediácia v tomto release ostáva explicitne LOCAL; AUTO/FRONTIER nezískava neoverený zásah.

Migračný skript pripravuje side-by-side aplikáciu a prázdny izolovaný smoke store. Po úspešnej kontrole vykoná cold backup existujúcej produkčnej pamäte, konfigurácie, launcherov a RocksDB, overí hash každého súboru a prepne app pointer. Pôvodná aplikácia zostáva zachovaná. Produkčný OBSERVE smoke vyžaduje nové source-bound záznamy. Rollback obnovuje aplikačný pointer a launchery, nemaže nové konverzácie; starú databázu neobnovuje automaticky. Žiadny experimentálny log alebo credential nie je publikovaný.

**Aktuálne P133 ešte nie je live akceptovaný.** Táto správa nezakladá tvrdenie o úspešnej migrácii alebo existencii tagu v9.7.0. Immutable release má vzniknúť až po overení P133 receipt; akceptovaný runtime kód sa po smoke nemení, prípadný uzatvárací commit je dokumentačný. V10/G4 flexibilný frontier provider/client a OS runtime adaptéry zostávajú samostatným cieľom.

## 11. Reprodukovateľnosť a referenčné body

| Dôkaz | Commit / SHA-256 exportu |
|---|---|
| P128C | commit `7b1982bf26f07aeb63cc6a91344a8edc9967c879`; export SHA-256 `2066f0e04a69c5d225367d6d520103c318415efa8128a8ea125ddda5bb8e2ddb` |
| P131 | commit `38c8a0f382855c07d81f27bf1a5bcf4a5fcecd58` |
| P131B | commit `42c297b01e8f7d81ca9fdba8c68668ee7ad117fa`; export SHA-256 `d6a63ec7e9c87f8ae22e451a729323ae5839a5c4c3f40c02be19b4c6ca9b2b32` |
| P132C | commit `18e00fbb48c24239b6fafa973c1f5e2c90fb9429`; export SHA-256 `5ed5fe048b14be41932a4f3a3d715d297e4d3e3c7768c5a3b4dee8e2b0e3f8cc`; seed 13203 |
| P133 | release candidate; exact commit and installed receipt to be recorded at closure |

Export hash identifikuje konkrétny pôvodný lokálny artefakt, nie verejnú kópiu. Surové konverzácie, host-specific cesty, credentials a súkromné zdroje sa do verejného reportu nezahrnuli. Pri ďalšom formálnom výskumnom výstupe treba zostaviť sanitizovaný reprodukčný dataset a doložiť nezávislú anotáciu; samotný report nie je peer-reviewed článkom.

Detailné protokoly: [P120](P120_DEV_RUNTIME_OBSERVE.md), [P122A](P122A.md), [P122B](P122B.md), [P123](P123.md), [P124–P128](P124-P128.md), [P129–P131](P129-P131.md), [P131B](P131B.md), [P132](P132.md), [release candidate notes](../../docs/RELEASE_V9.7.0.md). Predchádzajúce immutable verzie sa nemenia.

## 12. Záver

Konštrukčná hypotéza G2 je v testovanom rozsahu podporená: heterogénna lokálna architektúra dokáže zachovať zdrojovú integritu, selektívne vyhodnotiť sémantický defekt a v konkrétnych prípadoch materiálne opraviť výstup bez nepozorovanej zmeny faktovej pamäte. Negatívne výsledky zároveň ukazujú hranice mechanizmu. Odporúčanie je uzavrieť základnú konštrukčnú fázu, dokončiť P133 na reálnom hoste a rozvíjať v9.7.x pomocou monitorovaného backlogu, oddelených experimentov a ochrany immutable referenčného bodu.
