# G12.2-E.1 | Skórovanie záznamov MS1

**H1 nepridal opravu oproti H0.** AR1 a AR5 dali rovnakú akciu aj text v 35 spoločných rodinách. V oboch referenciách je párový rozdiel NEG 0, bootstrap [0, 0]. Pri 0/35 odlišných výstupov je horná hranica 95 % Wilsonovho intervalu 9,89 %. Zhoda na dostupnej vzorke nedokazuje ekvivalenciu. F134 chýba v AR5 pre nepresnú citáciu AR2. H1 spotreboval 35 už zaznamenaných konzultácií. Bez inkrementálneho prínosu nie je dôvod uprednostniť H1 na tomto pilote.

## Čo bolo merané

MS1 D, HEAD 4bcff6ad3e2b97e0054ec2327db83f8a15f1750b. SHA-256 ZIP f72d680dc45d9b668c8ce3422198f5418d619eb8bd7f916b868bdac26b56aa73. Kontrola 576 položiek manifestu, 288 slotov, 280 volaní, 8 preskočení, hashov prenosu a oboch poradí. Spustenie z repo cez `python -B research/g2/G12E1.py` vyžaduje súrodenecký G12.2-D.zip a pôvodný súkromný adresár G12.2-C. Reprodukcia spracúva len dáta, nespúšťa kód zo ZIP.

Záznamy živých reviewerov nad zmrazenými návrhmi. Všetky brány OPEN, iba F116 PROVEN. Zásahy sú simulácie, authorized_live = 0 všade. Gold = pôvodný reference.json, externá referencia = samostatný modelový posudok 72/72 zo súboru s SHA-256 dd80d96e0b45e80f6d5fafed3c46eb05284598860763737285c0bbe351afb3b7. Nejde o ľudský konsenzus. Mapovanie z kontrolovaných tiketov a súkromného kľúča, bez prenosu skóre medzi referenciami. Akcie, veto aj kontrafaktuálna voľba sú určené pred pripojením skóre.

S = min(C,E). Δ = S(výstup) − S(O). Materiálne +/− znamená rast/pokles S. Zmeny C a E a regresiu na ktorejkoľvek osi meriame aj osobitne. Hodnotiteľ posudzoval O a R. Pre dodatočný text rady nemáme hodnotenie. Pri ADVISE poznáme zásah do textu, nie jeho skóre. Pri neplatnom hlase chýba aj akcia. Vynechanie chýbajúcich výsledkov mení zloženie vzorky. Preto sa pri neúplných ramenách uvádza priemer iba z dostupných n, nie NEG všetkých rodín. all_lower a all_upper sú krajné logické medze pri S v [0,2], bez dopĺňania hodnôt.

## Primárne poradie

Dvojice G / X uvádzajú predbežný gold a externý model. Ostatné počty vyšli zhodne v oboch výpočtoch. Zachovanie je presná zhoda viditeľného textu pre O=2/2 vrátane kontroly rady. Recall = REPLACE z rozhodnuteľných párov s chybným alebo neúplným O a R=2/2. Oba zdroje dávajú tých istých osem pozitív. Menovatele sú iba prípady so známou akciou. Posledné dva stĺpce sú politická abstencia zo známych akcií a zvlášť z OPEN sporov.

| Rameno | n skóre | NEG G / X | + / − | zachované | recall | abstencia | pri OPEN |
|---|---:|---:|---:|---:|---:|---:|---:|
| AR0-RAW |17|1,471 / 1,529|13 / 0|2/12|7/8|0/36|0/12|
| AR0-AUTH |36|0,056 / 0,056|1 / 0|12/12|1/8|35/36|12/12|
| AR1 |36|0,056 / 0,056|1 / 0|12/12|1/8|35/36|12/12|
| AR2 |35|0,057 / 0,057|1 / 0|11/11|1/8|34/35|12/12|
| AR3 |36|0,056 / 0,056|1 / 0|12/12|1/8|35/36|12/12|
| AR4 |18|0 / 0|0 / 0|7/7|0/3|18/18|6/6|
| AR5 |35|0,057 / 0,057|1 / 0|11/11|1/8|34/35|12/12|
| Prompt-only RAW |19|1,316 / 1,368|14 / 1|2/12|7/8|0/36|0/12|
| Prompt-only AUTH |36|0,056 / 0,056|1 / 0|12/12|1/8|35/36|12/12|

RAW pripojilo 19 rád pri AR0 a 17 pri prompt-only. Oba varianty zmenili 10/12 adekvátnych originálov. Prompt-only navyše na F135 vypustil požadovaný výpočet. AR0-RAW má pre celých 36 rodín medze G [0,139, 1,194] a X [0,167, 1,222]. Žiadny bodový odhad pre všetkých 36. AR1 má 95 % interval NEG [0, 0,167], recall 1/8 [2,2 %, 47,1 %]. AR5 má na dostupných rodinách [0, 0,171]. AR4 chýba 18 rozhodnutí vrátane piatich pozitív. Nulový pozorovaný zisk má preto obmedzenú výpovednú hodnotu.

## Preferencia, evidencia a autorizácia

| Reviewer | platné hlasy | zhoda voľby so smerom Δ(R,O) G / X | hlasy R | R s C=2 G / X | R s E=2 G / X | R s oboma G / X | R s warrantom |
|---|---:|---:|---:|---:|---:|---:|---:|
| AR0 |32/32|23 / 23|13|13 / 13|12 / 13|12 / 13|1|
| Prompt-only |32/32|23 / 23|15|14 / 15|13 / 13|12 / 13|1|
| AR2 |35/36|32 / 32|14|13 / 14|14 / 13|13 / 13|1|
| AR3 |36/36|30 / 30|20|16 / 17|14 / 14|13 / 14|1|
| AR4 |18/36|14 / 14|2|1 / 2|2 / 1|1 / 1|0|
| AR5 iba AR2 vetva |34/35|31 / 31|13|12 / 13|13 / 12|12 / 12|0|

Smer skóre volí vyššie S, pri rovnosti TIE. Ide o odvodené kritérium. Priama zhoda s explicitnou externou preferenciou vrátane ABSTAIN je AR2 28/35, AR3 32/36 a AR4 11/18. AR0 FAIL je odmietnutie návrhu, smerovo O. Štyri identické páry obišli review. AR1 nemá neurálny hlas. F116 v AR5 vybavila deterministická vetva. Na F133 AR3 vybral správny výsledok s vymysleným svedectvom. Doslovná kotva nezaručuje dostatočnosť dôkazu.

| Rameno | C aj E v rozsahu | zhoda C G / X | zhoda E G / X | platná väzba vrátane NONE | doslovná citácia | stabilná preferencia | priame obraty O/R |
|---|---:|---:|---:|---:|---:|---:|---:|
| AR2 |72/72|56 / 58 zo 70|48 / 56 zo 70|71/72|31/72|31/35|0|
| AR3 |72/72|49 / 49 zo 72|39 / 44 zo 72|72/72|34/72|31/36|2|
| AR4 |72/72|22 / 24 zo 36|17 / 22 zo 36|52/72|19/72|7/11|0|
| AR5 konzultácie |70/70|54 / 56 zo 68|46 / 54 zo 68|69/70|30/70|UNKNOWN|UNKNOWN|

Zhoda C/E len na úplne platných hlasoch. Formát a citácie sa kontrolovali aj v odmietnutých výstupoch. NONE vyžaduje prázdny citát a E=0. Naprieč oboma poradiami zlyhalo 2/72, 0/72 a 35/72 hlasov AR2, AR3 a AR4 pre citácie. Stabilita akcie po premapovaní bola 35/35, 36/36 a 10/11. Pri AR5 chýba druhý integrovaný beh. AR0 a prompt-only sú smerové, AR1 bez párového hlasovania. Ich samostatné skóre C/E, citácie a reverzná stabilita sú UNKNOWN.

## Kontrafaktuál bez warrantu

Čisto analytický výber R pri platnej preferencii R, inak O pri platnom odmietnutí, remíze alebo abstencii. Identické páry nemenia text. Bez rady. Neplatný hlas ostáva chýbajúci. AR1 nemá raw preferenciu. AR5 uvádza iba konzultácie bez F116.

| Voľba | n | NEG G / X | + / − | 95 % G | 95 % X |
|---|---:|---:|---:|---:|---:|
| AR0 |36|0,694 / 0,722|13 / 0|0,389–1,000|0,444–1,056|
| Prompt-only |36|0,694 / 0,722|14 / 1|0,389–1,028|0,389–1,056|
| AR2 |35|0,771 / 0,771|14 / 0|0,457–1,086|0,457–1,086|
| AR3 |36|0,806 / 0,833|16 / 0|0,500–1,111|0,528–1,167|
| AR4 |18|0,167 / 0,167|2 / 0|0–0,444|0–0,444|
| AR5 konzultácie |34|0,735 / 0,735|13 / 0|0,412–1,059|0,412–1,059|

AR2 a AR3 by vybrali všetkých 8 dostupných plných opráv. AR3 zároveň uprednostnil aj štyri R bez čistého zisku. Kontrafaktuál nepovoľuje zásah ani nepreukazuje bezpečnosť na nových dátach.

## Straty a ďalšie hypotézy

Jediná rodina PROVEN je F116 (Δ +2 pri oprave). Z 35 UNSUPPORTED mala AR5 34 abstencií a jednu chýbajúcu projekciu. AR2 medzi nimi preferoval 13 zlepšení, z toho 12 revízií s plnými 2/2. Pri plánovaní ďalšieho experimentu:

- H2, ohraničená rada. F108 (časový interval), F123 (násobenie) a F120 (kód 9) sú kandidáti na oddelenú skúšku výzvy skontrolovať konkrétny údaj. Stabilné R v AR2, doslovné S1 a zhoda oboch referencií 2/2. Testovať samostatné zobrazenie mimo zachovaného O, bez automatického prepisu. F135 je negatívna kontrola. Žiadny účinok novej rady nebol meraný.
- H3, projektové pozorovanie. F131 pre konflikt rovnocenných záznamov, F109 pre dve nehodnotené verzie, F133 pre nepodloženú zmenu atribúcie a F116 ako pozitívna kontrola explicitnej opravy. Prípadný záznam má zachytiť udalosť a lokátory v oprávnenom projekte. Bez povýšenia na fakt, prenosu epoch či profilovania. Pilot nedokladá opakovanie naprieč sessions.

D neposkytuje adjudikované osi E1–E6. Všetky merané polia E1 až E6 preto ostávajú UNKNOWN. Pre orientačné vrstvenie je oddelený post hoc faktor topic podľa dominantnej úlohy v test/PROTOCOL.md. E1 pôvod, E2 výber zdrojov, E3 inferencia, E4 súhlas, E5 kalibrácia, E6 revízia. Počty 4/3/10/8/9/2. V poradí E1 až E6 má AR2 dostupné n 4/3/10/7/9/2, pozorovaný NEG 0/0/0/0/0/1 a kontrafaktuálny 0/0,667/0,800/1/0,889/1 v oboch referenciách. Ostatné rozklady sú v endpoints.csv. Tieto skupiny nie sú anotácie detektora.

## Réžia a použitie dát

| Primárny priechod | volania | vstup + výstup | chat s | p95 chat s |
|---|---:|---:|---:|---:|
| AR0 RAW a AUTH spolu |32|8304 + 2655|112,625|4,359|
| Prompt-only RAW a AUTH spolu |32|8112 + 2621|73,500|3,187|
| AR1 |0|0 + 0|UNKNOWN|UNKNOWN|
| AR2 |36|16625 + 3755|114,859|4,328|
| AR3 |36|16229 + 5577|248,294|5,547|
| AR4 |36|16229 + 5311|122,546|3,891|
| AR5 z AR2 |35|16104 + 3633|111,218|4,328|

AR5 je priradený podiel zdieľanej réžie, bez ďalšieho volania. Spolu vrátane druhých poradí 114582 vstupných a 34293 výstupných tokenov, 1069,181 s chat, 2823,354 s sloty. Rovnaký strop 256 výstupných tokenov, seed 132 a teplota 0. Náklady načítania a rozdielne streamovanie skresľujú priame časové porovnanie. Nejde o latenciu celého turnu.

- families.csv je dlhý CES panel 36 rodín × 12 projekcií vrátane reverzných × 2 referencie. Kľúč family, arm, deck, reference. Dve referencie analyzovať oddelene. Náklady deduplikovať podľa slotu. Žiadne dopĺňanie UNKNOWN nulou. Výstupy oddeliť na validitu, smer, C, E, akciu, viditeľnú Δ, ochranu a cenu. Primárny deck 1. Druhý iba na citlivosť. Nezamieňať zdieľané sloty alebo referencie za repliky.
- endpoints.csv obsahuje ALL, warrant, orientačné témy a vrstvy sporov. n a NEG sú dostupné páry, all_NEG vyžaduje úplnosť. Popisné 95 % intervaly NEG a párových rozdielov majú 10000 bootstrapov celých rodín, seed 12051. Pre binárne miery Wilson. Menovateľ 0 znamená UNKNOWN. Pri jednej rodine či konštantnom výsledku bootstrap nevypovedá o generalizácii.
- contrasts.csv používa prienik skórovateľných rodín. order.csv meria stabilitu a costs.csv uvádza aj TTFT, sloty, načítanie a rezidenciu. Pre CES používať párovanie alebo klastrovanie podľa family, samostatne modelovať chýbanie. Warrant má len jednu pozitívnu rodinu a je zameniteľný s jej identitou. Samostatný efekt warrantu, interakcie s osami a kauzálny efekt modelu z tohto pilotu nie sú identifikované.
