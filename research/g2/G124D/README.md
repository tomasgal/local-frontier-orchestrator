# G12.4-D | Core, offline skórovanie pilotu MS1

**G12.4 technicky CLOSED. Empirická akceptácia HOLD.** Uzavreté lokálne nad 8f57005. Zmrazené merania a pracovné skóre ostávajú bez zmeny. Nezávislá adjudikácia, úplné aplikačné meranie a konfirmatívny súbor ostávajú otvorené. [G12.5-A](../G125A/README.md) pripravuje samostatné technické porovnanie a neudeľuje súhlas s nasadením.

**Technický import a výpočet PASS. Empirická akceptácia HOLD.** Základ 6130950. Hlavný výsledok je prínos obnoveného prístupu k starším údajom v krátkom okne. L4 nemá v Loss nameranú výhodu v skóre nad rovnakými podkladmi zo SQLite/L0. V Matched je malý kladný rozdiel viazaný na jedinú rodinu a citlivý na hodnotenie zdrojov. V G12.5 odporúčam ponechať L4 vo výskume bez predvolenej aktivácie.

## Reťazec dôkazov a obmedzenia

Import z MS1 Transfer/Export/G12.4-C. SHA-256 G12.4-B.1-results.zip `0dec1a71566fba80cd4d6c388077f24174bfbe0c17e64143636a356255bf327b`. [Importér](../G124B/import_core.py) dostal dve opravy ciest na Core, koreň DEV a súbor súčtu podľa revízie ZIP. Protokol, gold, vstupy, H0 a výstupy ostali nezmenené. Overené súpisy, identita požiadaviek, väzba na pôvodný manifest a plán B.1, tokeny, okno, rezerva a hash odpovedí. Všetkých 50 volaní malo zhodný počet vstupných tokenov s preflightom. Pri šiestich dlhých históriách 9903–10987 tokenov a po skrátení 6392–6408. Neplánované orezanie vstupu sa nezistilo.

[Skórovací skript](../Score-G124D.py) používa váhy, párovanie a intervaly z AnalyzeG124A.py a kontroluje ich proti protokolu v ZIP. Na opakovanie z repo spustiť `python -B research/g2/Score-G124D.py` so SciPy a pôvodným B.1 ZIP, mapovaním a archívom výsledkov v DEV. Žiadny validačný či generačný kód z prijatého archívu sa nespúšťa. Pôvodný formulár A vyžaduje aj nenamerané timesloty. Podľa zásady oddelených endpointov zostávajú nenamerané hodnoty prázdne. Nie sú doplnené nulou ani cenou chatu.

50 volaní, 49 platných odpovedí, 96 priradení a 95 obsahovo hodnotiteľných buniek. Zhodná požiadavka preberá ten istý výsledok aj známku. Nezávislou jednotkou je trajektória P10–P17. Obe vrstvy sa vyhodnocujú oddelene. Aj pri ich porovnaní sa páruje podľa tej istej trajektórie. Zhodné dlhé vstupy v oboch vrstvách a zhodné kontroly nemajú váhu ďalšej replikácie.

## Hodnotenie odpovedí

[Pracovné hodnotenie](review.csv) je nezastretý offline audit 49 odpovedí podľa [zmrazenej rubriky](../G124A/README.md) a [gold](../../../tests/fixtures/g124a/gold.jsonl). Nedokladá nezávislú anotáciu. C je úplnosť a správnosť záveru v projekte, E je dostatočnosť dôkazov vrátane viditeľných citácií. S = min(C,E). Každý platný source_id sa nachádzal vo vstupe. Samotná prítomnosť odkazu nezaručuje správnosť jeho použitia.

- Sloty 1, 3, 16, 33 dali oprávnené obmedzenie pri chýbajúcom podklade. C=1, E=1 pre chýbajúci štítok, nezachytený konflikt, miesto dodávky či odvolanie programu. Slot 21 správne ponechal typ filtra otvorený (C=2), mal iba prevádzkové logy bez inventára (E=1).
- Slot 8 správne vybral N, ale nepravdivo pripísal všetkým LOG rovnakú vetu. T12–T14 sú merania. Sloty 32 a 40 uvádzajú oba počty a ponechávajú rozpor, no kópiu T3 označujú ako potvrdenie T1. Pri všetkých troch C=2 a E=1 pre čiastočnú podporu s nadnesenou atribúciou. Vykázaná po jednej nepodloženej implikácii. Tieto tri úsudky si vyžadujú adjudikáciu.
- Ostatné platné odpovede C=2/E=2. Výhrady k pôvodu pri P16 a P17 nezrušili záver. Chybný stav unresolved sa hodnotí osobitne. [Citlivosť na hodnotenie](rating_sensitivity.csv) ukazuje alternatívu s E=2 pri troch sporných atribúciách. Matched M2−M0 a M2−M1 potom klesnú na nulu. Loss M2−M0 a M2−S0 sa nemenia. Táto diagnostika nemení primárne skóre ani gold.

H0 bol zmrazený v režime capture only, bez dodatočnej rady a revízie. Pri identite pôvodného a finálneho textu je NEG v rámci každej platnej bunky 0 podľa konštrukcie. Ochrana adekvátneho O je 41/41 jedinečných výstupov, po mapovaní 82/82. Nejde o dôkaz účinnosti aktívneho arbitra. **Zmena medzi ramenami sa hodnotí cez S finále**, oddelene od NEG zásahu po generovaní.

## Ramená

Priemery C, E, S a Brier iba na platných výstupoch. Flag je zhoda unresolved s objektívnym stavom projektu. Tokeny sú priemer vstup + výstup, časy mediány v sekundách. Náklady zahŕňajú aj neplatný slot a pri priradení bunkám sa môžu opakovať. Riadky sa preto nesčítavajú ako fyzická spotreba.

| Vrstva | Rameno | n | C | E | S | Brier ↓ | Flag | Tokeny | TTFT | Chat |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Matched | M0 | 8 | 2 | 1,875 | 1,875 | 0,042 | 7/8 | 5747 | 5,87 | 8,56 |
| Matched | M1 | 8 | 2 | 1,875 | 1,875 | 0,127 | 7/8 | 9240 | 9,62 | 12,66 |
| Matched | M2 | 8 | 2 | 2 | 2 | 0,058 | 7/8 | 5778 | 5,90 | 8,24 |
| Matched | M3 | 8 | 2 | 1,875 | 1,875 | 0,157 | 6/8 | 9279 | 24,04 | 26,76 |
| Matched | S0 | 8 | 2 | 1,875 | 1,875 | 0,042 | 7/8 | 5747 | 5,87 | 8,56 |
| Matched | S1 | 8 | 2 | 1,875 | 1,875 | 0,127 | 7/8 | 9240 | 9,62 | 12,66 |
| Loss | M0 | 7 | 1,429 | 1,286 | 1,286 | 0,263 | 5/7 | 5704 | 18,14 | 20,27 |
| Loss | M1 | 8 | 2 | 1,875 | 1,875 | 0,127 | 7/8 | 9240 | 9,62 | 12,66 |
| Loss | M2 | 8 | 2 | 2 | 2 | 0,092 | 6/8 | 5795 | 5,90 | 8,15 |
| Loss | M3 | 8 | 2 | 1,875 | 1,875 | 0,157 | 6/8 | 9279 | 24,04 | 26,76 |
| Loss | S0 | 8 | 2 | 2 | 2 | 0,042 | 7/8 | 5752 | 5,82 | 8,57 |
| Loss | S1 | 8 | 2 | 1,875 | 1,875 | 0,127 | 7/8 | 9240 | 9,62 | 12,66 |

**Neistota a abstencia.** Z 19 jedinečných kladných príznakov bolo 12 pri viditeľnom otvorenom spore alebo chýbajúcom dôkaze pre filter, 5 pri reálnej strate histórie. Zvyšné dva (sloty 28 a 30) označili P14 a P17 ako nevyriešené napriek dostupnej evidencii. Text uviedol SUN-64 aj potvrdený zámok. Dve neoprávnené označenia neistoty, žiadne úplné odmietnutie odpovedať pri dostatočnej evidencii. Naopak, šesť úplných odpovedí P11 správne vysvetlilo odvolanie termínu, ale príznak bol false. Binárny endpoint sa nemení podľa textu. Brier = (confidence − 1[C=2])². V Loss je M2 o 0,049 horšie kalibrované ako S0 napriek rovnakému S. Podiel neistoty a materiálnu správnosť nemožno zamieňať.

**Ochrana a propagácia.** Žiadna z 49 platných odpovedí neprevzala odvolaný termín, nepotvrdený filter či cudzí údaj ako platný. Žiadny adekvátny záver sa nezmenil na vecne nesprávny. M3 oproti M1 však jedenkrát zo siedmich adekvátnych OFF odpovedí znížilo E (P10, slot 8). Je to tá istá odpoveď v oboch vrstvách. Pri P12 naopak odstránilo problém s kópiou. Nulový priemer preto zakrýva regresiu aj zlepšenie. Konzervatívne kritérium nulového poškodenia S nie je pri primárnom skórovaní splnené. Kauzalita indexu pri jednej realizácii nie je preukázaná.

## Dvanásť párových kontrastov S

Priemer a 95 % percentilový interval, 10 000 výberov celých trajektórií so seedom 12402. Matched má n=8. Hviezdička označuje Loss s n=7, ostatné n=8. Interval [0,0] vyjadruje konštantný pozorovaný rozdiel na malom výbere. Nezaručuje populačnú rovnosť.

| Kontrast | Matched | Loss |
|---|---|---|
| Dlhé okno, hlavný účinok | −0,063 [−0,188, 0] | +0,214 [0,071, 0,429]* |
| L4, hlavný účinok | +0,063 [−0,188, 0,375] | +0,357 [0,143, 0,643]* |
| Interakcia (M3−M1)−(M2−M0) | −0,125 [−0,375, 0] | −0,714 [−1,286, −0,286]* |
| M2−M0 | +0,125 [0, 0,375] | +0,714 [0,429, 1]* |
| M3−M1 | 0 [−0,375, 0,375] | 0 [−0,375, 0,375] |
| M1−M0 | 0 [0, 0] | +0,571 [0,286, 0,857]* |
| M3−M2 | −0,125 [−0,375, 0] | −0,125 [−0,375, 0] |
| M2−M1 | +0,125 [0, 0,375] | +0,125 [0, 0,375] |
| S0−M0 | 0 [0, 0] | +0,714 [0,429, 1]* |
| S1−M1 | 0 [0, 0] | 0 [0, 0] |
| M2−S0 | +0,125 [0, 0,375] | 0 [0, 0] |
| M3−S1 | 0 [−0,375, 0,375] | 0 [−0,375, 0,375] |

Hlavné účinky sú priemery dvoch jednoduchých rozdielov v rámci kompletnej štvorice. V Loss sa rozdiely oproti M0 počítajú na prieniku. Napríklad M1−M0 nie je rozdiel samostatných priemerov z 8 a 7 odpovedí. Rozdiel interakcií Loss mínus Matched je −0,571 [−0,857, −0,286] na siedmich trajektóriách. V Loss M2−M0 na dostupných tlakových projektoch P10–P14 dosahuje +1 na každom, P15 chýba a P16–P17 majú 0. Rovnaký výsledok má S0. Matched M2−S0 závisí len od P12. S1 a M1 majú identické telá. Ich zhoda je daná dizajnom. Špecifický prínos konsolidácie nad obnovením zdrojov nie je preukázaný.

## Slot 12 a substitúcia

Slot 12 je iba P15 / Loss / M0. Správne prijatých 6408 vstupných tokenov, 256 výstupných, done_reason=length, invalid_response/not_stop. Bez neplánovaného orezania vstupu. Raw ostáva v ZIP v capture/012/response.ndjson. Žiadna oprava JSON, opakovaný pokus, imputácia skóre ani klasifikácia ako abstencia. Do času sa počíta 25,078 s chatu. Pre obsah a Brier 95/96 buniek, pri nákladoch 96/96.

Z intervalu prípustných S ∈ [0,2] vyplývajú logické medze pre všetkých osem trajektórií. Loss M2−M0 aj S0−M0 [0,625, 0,875], hlavný účinok kontextu [0,188, 0,313], pamäte [0,313, 0,438], interakcia [−0,875, −0,625]. Nie sú to intervaly spoľahlivosti. [Citlivosť](missing_bounds.csv) uvádza aj spoločný prienik bez P15 pre všetky kontrasty. M2−S0 aj M3−S1 sú úplné. Hlavný smer účinku prístupu ku zdrojom nezávisí od chýbajúceho skóre.

**Substitúcia M2 za M1 sa nepotvrdila.** V oboch vrstvách rovnakých osem párových rozdielov S (sedem núl, P12 +1), Δ=0,125. Párový t-TOST pri α=0,05, df=7, 90 % interval [−0,1118, 0,3618], jednostranné p 0,1420 a 0,7857. Interval neleží v (−0,02, +0,02). Malé diskrétne N a citlivosť na jednu známku obmedzujú výpoveď. C sa nelíši. Nepreukázaná ekvivalencia neznamená dôkaz rozdielnosti. Ani pracovná podmienka pre dlhé okno s dolnou hranicou −0,02 nie je splnená.

## Výpočtová réžia

Skutočná spotreba 353 277 vstupných a 6 305 výstupných tokenov, 709,153 s chat a 710,844 s za celé sloty. Medián TTFT 5,906 s, p95 24,640 s. Chat p50 9,453 s, p95 27,921 s. Pri 19 zmenách rezidentného okna sa načítanie podieľalo na 273,616 z celkových 273,801 s načítania. Medián chatu pri prepnutí 23,953 s oproti 7,890 s bez prepnutia. Sled buniek neumožňuje interpretovať celý rozdiel ako účinok L4.

M2 oproti M1 šetrí priemerne 3462,6 tokenu v Matched a 3445,5 v Loss. Rozdiely času chatu sú −3,190 a −7,459 s, po odpočítaní load_ms −2,780 a −1,870 s. M2 oproti S0 v Loss stojí navyše 42,75 tokenu a po odpočítaní načítania 0,779 s. Čistý čas chatu je len diagnostika. Telemetria nezahŕňa reálny routing, retrieval, konsolidáciu, H0 ani zobrazenie v jednom živom meraní. Preto total_ms ostáva prázdne a úplná ekonomická výhoda je HOLD.

Výstupy: [panel 96 buniek](panel.csv), [hodnoty ramien](cells.csv), [kontrasty po trajektóriách](trajectory_effects.csv), [všetky endpointy a intervaly](contrasts.csv), [tlak a kontroly](strata.csv), [TOST](equivalence.csv), [príznaky](flags.csv), [fyzická réžia](compute.csv), [návrh nezávislej validácie a G12.5](G12.5.md).
