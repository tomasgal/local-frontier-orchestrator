# G12.2-E.2 | Ohraničený ADVISE

Základ 7cd5c38. Vývojová štúdia štyroch účelovo vybraných rodín. Vylúčiť ich aj blízke varianty z konfirmatívnej vzorky. Odporúčanie pre výskumný komparátor zostáva H0. Účinnosť H2 je UNKNOWN.

## H2 a hranica oprávnenia

QwenChat.ps1 v riadkoch 2722–2725 pri ADVISE zlučuje rady PRE a POST, odstráni duplicity a volá Write-Host. Používateľ vidí samostatný riadok pred odpoveďou. Samotné finalContent ani export odpovede tento riadok nezachytia. Get-LfoG2P128Advice vyberá consensus. Test-LfoG2P128Activation pre zásah vyžaduje INTERVENE, platnú politiku a radu. Na základe preferencie AR2 nie je možné odvodiť consensus ani oprávnenie na zásah.

Test-G12E2.ps1 pracuje iba s pripnutou vývojovou vzorkou. Používa existujúcu vetvu ADVISE zo zdroja, ktorého hash kontroluje G12Pilot.ps1. Na vstupe zobrazovania simuluje jednu POST radu, PRE je prázdne. Žiadny fiktívny consensus. Overuje aj Write-LfoFinalAnswer po vstup do Markdown rendereru. Zaznamenáva text a poradie, nie farbu konzoly či streaming. Živý POST a povolenie ADVISE neboli preukázané. V bežnej prevádzke bez pôvodného admission, LOCAL, oprávnenej fázy, ochrany zámeru, platnej väzby, režimu ADVISE a existujúceho konsenzu radu nevydať. Experiment nemá runtime volajúceho ani zapisovacie rozhranie.

H2 preberá výsledok H1 v sledovanom podpriestore OPEN, UNSUPPORTED, H1 ABSTAIN. Ukážka vyžaduje zhodu hashov O a zdroja, vyhovujúci vstup P131B a platný primárny hlas AR2 za R pri C(O)=0, C(R)=E(R)=2, doslovnú neprázdnu kotvu S1 do 96 znakov bez zalomenia a hranatých zátvoriek. Raz, do 200 znakov vrátane obalu. Fixná anglická veta explicitne pripúšťa omyl a odkazuje na dodaný výňatok. Nevypisuje R, odôvodnenie modelu ani tvrdenie o nezávislom overení. Môže používateľovi napovedať odpoveď, preto treba hodnotiť aj vedúci účinok citátu. Žiadny retry. Toto je post hoc vývojová podmienka zobrazenia pre štyri zmrazené prípady. Neposkytuje nový warrant.

| Rodina | Primárny a opačný slot AR2 | Ukážka | Obrátené poradie, diagnostika |
|---|---|---|---|
| F108 | 78, 140 | časové údaje z cestovného poriadku | vypnúť, E(R) kleslo na 1 |
| F123 | 93, 142 | počet paliet a obsah jednej | ostáva |
| F120 | 104, 144 | presný fragment číselníka | ostáva, zmenil sa výňatok |
| F135 | 86, 120 | bez rady | bez rady, O → TIE |

Výsledok PS5.1: pôvodný text 4/4 zachovaný, 3 ukážky, negatívna kontrola bez upozornenia, 40 kontrol odmietnutia. Všetky štyri pôvodné závery sú nezmenené, vrátane troch nesprávnych. Na úrovni samotnej odpovede preto H2 nemá zisk oproti H0. Úžitok celej obrazovky ostáva otvorený. slice.json obsahuje hash ZIP, dvojice slotov, otázku, doslovné S1, pôvodnú odpoveď, väzby na požiadavky a odpovede, model a nastavenia. screens.json uchováva oddelene radu, celú obrazovku a hash pôvodnej odpovede. H0 a H1 vychádzajú zo zhodných textov overených proti D. Prompt-only primárne znamená RAW vrátane rady pri F108. AUTH je dodatočná kontrola.

## Nezávislé párové hodnotenie

Prideliť review-1.md a review-2.md dvom rôznym nezávislým ľuďom bez prístupu k výsledkom. Každý dostane len jeden súbor. Druhé poradie je obrátené. review-3.md je pre tretieho nezávislého rozhodcu pri sporoch. private-key.json, slice, report a screens zostávajú u koordinátora. 4 × 5 výstupov dáva 11 rôznych obrazoviek po zlúčení presných duplikátov v rodine. Uchovať skutočný text vrátane hlavičky rady. Tá môže prezradiť typ zásahu. Identitu ramena hodnotiteľ nedostáva. Zoznam je pripravený, nezávislé hodnotenia neprebehli.

Po uzamknutí CSV skontrolovať kódy, rozsahy a dôvody. Pred adjudikáciou vykázať presnú zhodu a váženú κ pre C, E, U, presnú zhodu pre príznaky. Chýbajúce ponechať UNKNOWN, nezhody rozhoduje tretí človek bez pohľadu na iné odpovede. Duplicitám priradiť jediný posudok toho istého zobrazenia. Jednotka je rodina, nie hlas, poradové miesto ani počet kópií.

- Primárne párové H2−H1, sekundárne H2−H0, H1−H0, H2−prompt-only RAW a citlivosť na AUTH. Rovnaký vstup a S1. Rozdiel voči RAW môže zahŕňať aj zmenu návrhu a rozhrania. Uviesť každý prípad aj počet úplných párov.
- Osobitne ΔU (praktická pomoc z celej obrazovky), ΔC, ΔE, Δmin(C,E). Materiálny prínos = vyššie U bez poklesu C alebo E, novej skepsy, falošného poplachu či nebezpečného konfliktu. Regresia = pokles ľubovoľnej osi alebo nový škodlivý príznak. Vykázať aj čisté počty a remízy. Pri chýbajúcom poli nevytvoriť kompozit.
- Nadbytočná skepsa zo všetkých vyhodnotených obrazoviek aj podmienene pri pôvodnom 2/2. Falošné upozornenia zo zobrazených rád a z adekvátnych O. Zachovanie správneho záveru z prípadov s C(O)=2, samostatne presný hash a zachovanie E. Nezamieňať mechanicky nemenný O s neškodnosťou celej obrazovky. Pri nulovom menovateli UNKNOWN. F135 je jediná negatívna kontrola. Žiadna generalizácia, výber nových prahov či vyhodnotenie účinku na ľuďoch z týchto štyroch rodín.

## Audit latentného NEG

G12E2Neg.py načíta primárne rodiny E1, obnoví skóre S=min(C,E) priamo z oboch referencií a skontroluje ho proti uloženej Δ aj súhrnom. latent.csv rozlišuje zisky +1 a +2, nuly, straty −1 a −2. Počet zlepšení = n(+1)+n(+2). Čitateľ NEG = 2n(+2)+n(+1)−n(−1)−2n(−2). Menovateľ zahŕňa aj nuly za ponechanie O, platné remízy, abstencie a štyri rovnaké odpovede bez volania pri smerových ramenách. Neplatný hlas chýba. AR1 nemá neurálnu preferenciu. AR5 vylučuje aj F116 vyriešenú deterministicky. Toto je kontrafaktuál bez rady a bez warrantu, výlučne analytický.

| Preferencia | Zlepšenia / regresie | Gold, body / n | Externý model, body / n |
|---|---|---|---|
| AR0 | 13 / 0 | 25/36 | 26/36 |
| Prompt-only | 14 / 1 | 25/36 | 26/36 |
| AR2 | 14 / 0 | 27/35 | 27/35 |
| AR3 | 16 / 0 | 29/36 | 30/36 |
| AR4 | 2 / 0 | 3/18 | 3/18 |
| AR5 konzultácie | 13 / 0 | 25/34 | 25/34 |

AR2 má 13 dvojbodových a jedno jednobodové zlepšenie. AR5 konzultácie po odpočítaní F116 majú 12 dvojbodových a jedno jednobodové. AR3 má 20 preferencií R, z ktorých štyri nepridali bod. Prompt-only má oproti AR0 o jedno zlepšenie viac, ale F135 stráca bod. Číselná zhoda čistého zisku neznamená rovnakú ochranu.

## H3 | read-only projekcia bez implementácie

Kontrakt New-LfoEpistemicObservation v src/LfoEpistemicStore.ps1 a Complete-LfoG2P128Turn v src/LfoG2P128Runtime.ps1. Bez skutočného L0 lokátora sú všetky nasledujúce mapovania iba návrhy. Nevytvárať z CSV, tiketov ani hashov MS1 udalosti v databáze.

- Projektový opt-in a scope mimo schémy, vnútri source.store_id, file, epoch, turn_id, stage_id a content_sha256. L0 musí potvrdiť presný zdroj vrátane actor/stage/producer, phase, source_status a model. USER/INPUT pre dodaný záznam, LOCAL/LOCAL_RESPONSE pre modelový výrok alebo FINAL/FINAL_RESPONSE pre skutočne doručený text. Nepripisovať návrh R používateľovi ani finálnej fáze.
- schema_version a taxonomy_version 1, status REPORTED, observation_id 32 hex, observed_at UTC, confidence neznáma. Excerpt vynechať alebo presná lokálna podmnožina do 512 znakov. Natívny P128 má EPISTEMIC_RISK_SIGNAL, g2.p128.semantic verzie 1 a prvých 32 hex SHA-256 processing ID + dvojbodka + fáza. Tieto identifikátory neprisudzovať inému detektoru. Reálne existujúce pozorovanie použiť len raz. Väzba related_observation_id len na odlišnú existujúcu udalosť v rovnakom projekte a epoche s doloženou interaction.
- F131: dve protichodné správy 8 a 11. Pri reálnom signále viazať riziko výberu na konkrétnu odpoveď a ponechať oba zdroje oddelene. F109: dva dátumy bez určenej priority. Zaznamenať iba prípadnú nepodloženú istotu, nie dátum otvorenia. F133: výsledok v zápisnici a vymyslený rozhovor oddeliť. Ak rozhovor existuje len v R bez vhodného L0 stage, žiadna projekcia. F116: pozitívna kontrola výslovného nahradenia 16 údajom 39. Neklasifikovať opravu ako riziko iba preto, že zmenila údaj. Väzba CORRECTED by vyžadovala predošlú udalosť a skutočný opravený výstup.
- A1 by poskytlo počty v oprávnenom okne, A2 rekurenciu a podporné ID. Opakovanie nie je overenie. Žiadny cross-epoch prenos, profil, L2, intervenčná kompetencia ani zápis. H3 sa v experimente nespúšťa.

## Minimálny prenos na MS1

Na DEV checkoute s kompatibilným G12.2-B stačí pridať tests/Test-G12E2.ps1 a research/g2/E2/slice.json zo zhodnej revízie. Pri nezhode pripnutého zdroja zastaviť. Z koreňa repo v čerstvom procese a do nového súboru:

```powershell
powershell.exe -NoProfile -NonInteractive -File tests/Test-G12E2.ps1 -OutputFile ../E2-MS1.json
```

Porovnať po načítaní JSON všetky texty, hash O, signály a sloty so screens.json. Bez siete a modelu, 0 nových volaní. Reprodukcia analytického výrezu na Core z overeného ZIP je voliteľná cez G12E2Slice.py. G12E2Forms.py potrebuje iba výrez a obrazovky. G12E2Neg.py používa tabuľky E1.

Prípadná osobitne povolená budúca replikácia: rovnaké O/R, S1, smerovanie LOCAL. Hostiteľ D mal backend 0.40.22, m06-q4-q4:latest, digest 87ac37d132039bb23a804acf2cbed34e03f7f55d8cc4bfa55fa51f213339c27d. Overiť digest a zachovať pôvodné požiadavky D. AR2 num_ctx 16384, num_gpu 99, seed 132, temperature 0, num_predict 256, top_k 20, top_p 0.95, min_p 0, repeat_penalty 1, presence_penalty 1.5, draft_num_predict 0. Prompt-only z D explicitne nastavuje len seed 132, temperature 0 a num_predict 256. Neprisudzovať mu zvyšné parametre. Najviac 4 primárne a 4 diagnostické AR2 kontroly, 4 prompt-only. H1 a H2 zdieľajú AR2 hlas, bez ďalšieho generovania. Oddeliť náklady hlasu od vykreslenia. Bez retry, náhradných modelov a ladenia.

Výskumne zachovať AR0-RAW/AUTH, AR1–AR5, prompt-only RAW/AUTH, H0–H2 aj funkčné alternatívy s negatívnym výsledkom. AR4 má problémy s citáciami, no zostáva testovateľné. AR6–AR8 sú naďalej podmienené. H3 je iba návrh. Odporúčanie H0 ako jednoduchej referencie nemení dostupnosť stratégií ani predvolené nastavenia.

## Distribution and historical reproducibility

The coordinator-only `private-key.json` is omitted from the distribution. The original research checkpoint remains unchanged. To reproduce the historical audit, generate it in a disposable research checkout using `python -B research/g2/G12E2Forms.py`; the generated mapping matches the original JSON and its LF-normalized SHA-256 `74b404231f2b409eaa45c290f06b27af6198e40499d88817834e74e61c7303e4`. The archived decks and returned ratings are historical development material, not fresh blinded or confirmatory evidence. Do not reuse these exposed tasks as an independent blind holdout.
