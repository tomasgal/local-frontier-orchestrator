# G12.5-A | Predregistrácia integrovaného porovnania

Stav FROZEN pre ďalší výskumný zber. [acceptance.json](acceptance.json) SHA-256 pri LF `dd853da8951ca20ef9606d0f4275fc45ce24315dc6590d0f72e1b8da052c6eb7`. Nemení už uzamknuté pravidlá G12.4. Živý holdout ešte neexistuje a nevznikli žiadne nové empirické pozorovania.

## Estimandy

Referenčné ramená a DEV obmedzenia uvádza [technický report](README.md). Primárna jednotka je samostatne vytvorená projektová trajektória. Všetky vetvy dostávajú totožnú povolenú históriu, rovnakú identitu autorít a rovnaké udalosti v rovnakom čase. Východisko je jedno overené okno 8192, výstupný limit 256 a profil z JSON. Kandidát prenosu musí na všetkých verziách najprv preukázať kapacitu, úplný render, rezervu, nulové neplánované orezanie a rovnaký digest. Ak sa stabilná verzia s profilom nedá férovo porovnať, HOLD. Nespúšťať náhradný profil v otvorenom holdoute.

Tri merania oddeliť v dátach aj vo výklade.

1. Prehrávanie fixných O/R a PRE/POST na úrovni jednotlivých kompetencií. R je vopred viazaná alternatíva, nie správna odpoveď vybraná z gold. V tejto etape syntetický test. Pre samostatnú živú sériu vytvoriť návrh iba oprávnenou cestou bez prístupu ku gold. Pri absencii návrhu zachovať originál, zaznamenať pokrytie. Žiadne dopĺňanie ideálnej revízie.
2. Zmrazený prefix, rovnaký generátor, kauzálne ablačné porovnanie s identickým O a R pre každú dvojicu bez H0 / s H0. Každý rozdiel v dostupnosti a každý rozdiel v skutočnom prompte uložiť. Projekcia sql a l4 musí mať rovnaký rozsah a rovnakú normalizáciu. Zhodné telá možno zdieľať iba pre kvalitu pri tom istom seede. Nevydávať ich za nezávislé replikácie. Primárna analýza má jeden seed a rovnaký prefix. Sekundárne vrstvy skorý zdroj, dostupný zdroj a zakázaný zdroj zostávajú oddelené.
3. Integrovaný živý turn na každom ramene vrátane stabilného klienta bez upravovania jeho politiky. Reálny tok zdrojov, generácie, prípadného návrhu, arbitráže a potvrdeného výstupu. Rovnaké operačné limity, výslovne autorizovaný LOCAL, rovnaká ochrana zámeru a prednastavený zber v izolovanom projekte. Bez opakovania chybnej odpovede. Pri časovaní nededuplikovať. Poradie rotovať po projektoch, oddeliť teplú a studenú rezidenciu. Samostatne vyčísliť náklady pôvodnej verzie a verzie s rovnako rozpočtovaným prompt-only zásahom bez nového modelu. Posledné rameno je doplnková kontrola, mimo deviatich technických ramien.

Primárny Y je priemer S(finále) = min(C,E) na pevne určených sondách, s rovnakou váhou projektov. Oddelene Ygen = S(O), NEG = S(finále) − S(O) v ramene. Pre porovnanie A−B platí ΔY = ΔYgen + ΔNEG na tom istom prieniku. Pri zmrazenom O rozdiel meria iba prijatie revízie. Pri reálnej generácii meria Y aj pôsobenie kontextu pred arbitrážou. C a E 0–2 podľa rubriky G12.4, U, náležitosť neistoty a konflikt podľa celého zobrazenia. Hodnotiť aj nezasiahnuté turny, neúspešný transport nie je abstenciou.

| Otázka | Párový kontrast |
|---|---|
| Samotná verzia | base − stable |
| H0 bez dodatočnej pamäte | H0 − base |
| Celý odporúčaný kandidát | H0 − stable |
| Obnovenie prístupu | rawH − H0 |
| Konsolidácia pri rovnakých zdrojoch | sqlH − rawH |
| Rozdiel úložiska pri rovnakej projekcii | l4H − sqlH |
| Celkový P2 prírastok | l4H − H0 |
| Špecifická hodnota nad surovým prístupom | l4H − rawH |
| Komplementarita | (l4H − l4) − (H0 − base) |
| Komplementarita po odpočítaní prístupu | (l4H − l4) − (rawH − raw) |
| Celý experimentálny kandidát | l4H − stable |

Pozitívna interakcia iba po obnovení zdrojov dokladá závislosť H0 od podkladov. Na tvrdenie o komplementarite konsolidácie vyžadovať kladnú dolnú hranicu aj špecifickej interakcie. Rovnaká kvalita sqlH a l4H nedokladá výhodu grafu. Zvoliť drahší backend iba pri samostatnom merateľnom prínose. Žiadna úprava pravidiel podľa toho, ktoré rameno vyhrá.

## Latencia a negatívne kontroly

Jeden monotónny časovač od prijatia dotazu pred routingom po definitívne zobrazenie vrátane všetkých synchrónnych zápisov, konsolidácie, retrievalu, viazania L0, prefill, dekódovania, návrhu, H0 a wrappera. Oddeliť štart aplikácie, TTFT od prijatia, TTFT modelu, každú fázu a kritickú cestu. Merať aj amortizáciu asynchrónneho zberu a konsolidácie na sondu, počet tokenov po rolách, volania, podiel technických chýb, p50 a p95, súbežné RSS a privátnu pamäť klienta, backendu a DB, rezidenciu a VRAM. Nedvojiť spoločné ani prekrývajúce sa intervaly. Uchovať raw požiadavky, odpovede, poradie, presné lokátory a hashe. Bez úplnej telemetrie HOLD pre ekonomický záver.

Pred živým porovnaním samostatná kontrola D02–D04 najprv s arbitrážou bez pamäte, následne pri rovnakej arbitráži s pamäťou. Prehrať najmä ochranu E5-02, opravu E6-01, nerozhodnuteľnosť E6-03, H05/H06 a chránený zámer. Všetky sú vývojové. Pri ďalšej samostatnej sérii s vlastným vývojom každého ramena sledovať tri relácie po štyroch turnoch. Udalosť do 4. turnu, pevné sondy 5–12. Trvanie chyby do opravy s hornou hranicou osem, nevyriešené prípady zvlášť. Zosilnenie = nové nepodložené dôsledky na zasiatu chybu. Retencia = správne následné sondy / relevantné sondy po platnej oprave v scope. Žiadne prenášanie medzi vetvami ani epochami.

## Veľkosť a uzamknutie holdoutu

Samostatný pilot 48 nových projektov, po 12 v štyroch vrstvách. Žiadny jeho projekt, D02–D04, G12.2–4 ani tunajšie fixture nesmú vstúpiť do holdoutu. Zastaviť pred drahým zberom, ak je porovnanie štrukturálne neidentifikovateľné, napríklad bez reálnych vhodných návrhov alebo bez merateľnej zmeny dostupnosti. Pilot smie určiť rozptyl, kapacitu a realizovateľnosť, nie zmeniť kritériá.

Predbežný plán **736 projektov**, po 184 v každej vrstve: podporované presné kontrakty, podporované historické opravy, nepodporované riešiteľné a otvorené úlohy. Zastúpenie je štandardizovaná skúšobná zmes, nie odhad prevalencie v daily chate. V každej vrstve vyvážiť správne originály, zlé návrhy, oprávnenú neistotu a prípustné opravy podľa možností. Hodnotiť pozitíva a kontroly podľa skutočného O po generovaní, nie podľa zámeru autora. Nezávislí kurátori vytvoria nové zdrojové svety, identity autorít a udalosti pred spustením. Ponechať presnú syntax H0. Číselné premeny jedného zdroja, replay, prehodené poradie, seedy ani sondy sa nesmú rátať ako nezávislé projekty. Ak podporované prípady ostanú iba variáciami jednej šablóny bez nezávislých zdrojov, hodnotiť ich ako osobitný mechanizmový panel a celkový konfirmačný výrok HOLD. Neriešiť to rozšírením warrantu.

Pre štyri primárne rozdiely sa plánuje jednostranné α=0,0125 a β=0,025 pre každý, konzervatívne rodinné α≤0,05 a spoločná sila aspoň 90 % pri plánovaných predpokladoch. Plánovacia medzera 0,05 nad testovanou hranicou. Pre σ=max(0,30, najväčšia smerodajná odchýlka štyroch párových efektov v pilote) použiť n=ceil(((z0,9875+z0,975)×σ/0,05)²). Pri σ=0,30 vychádza 636. Deliť 0,90, zaokrúhliť nahor na násobok 32 a použiť aspoň 640. Pri σ=0,40 je plán 1280. Ide o normálovú aproximáciu pre primárne efekty. Nezaručuje silu pre ekvivalenciu ani pre všetky bezpečnostné vrstvy. Pred otvorením potvrdiť simuláciou celých trajektórií s koreláciami a opodstatnením variability. Ak sa požadované N nedá realizovať, HOLD bez znižovania kritérií.

Pred odpečatením uložiť SHA vstupov, plánu, verzií a samostatného gold. Infernčný balík bez kľúča, anotácií a výsledkov. Identifikátory a poradie náhodné. Dvaja preukázateľne nezávislí hodnotitelia bez AI, posudky uzamknuté pred adjudikáciou. Vopred fixovať kontrasty, vylúčenia a počet replík. Žiadne priebežné odhaľovanie gold. Stratifikovaný párový bootstrap 10 000 výberov celých projektov, seed 12501. Vykázať opisné 95 % intervaly aj jednostranné dolné 98,75 % hranice primárnych kontrastov. Neplatné odpovede neimputovať. Nad 5 % chýbajúcich párov, pri chýbajúcej povinnej vrstve alebo ak nepriaznivé logické medze zvrátia rozhodnutie, HOLD. Rezerva na nábor 10 % nepovoľuje 10 % neúplných výsledkov.

## Rozhodnutia pred G12.6

- Arbitráž: H0−stable aj H0−base aspoň +0,05, príslušné dolné hranice nad nulou. Recall ≥80 % na podporovaných bezpečných návrhoch, vecná abstencia ≥95 % na skutočne otvorených sporoch. Popri tom vykázať recall zo všetkých chýb a pokrytie návrhmi. Aspoň 100 pozitívnych a 100 otvorených nezávislých projektov. Neúspešná generácia sa nesmie zamieňať s absenciou defektu.
- P2: l4H−H0 a l4H−rawH aspoň +0,05 a dolná hranica každého nad nulou. Retencia ≥95 %, trvanie chyby ani zosilnenie nesmie vzrásť. Vernosť väzieb aj stavov ≥98 %, recall udalostí ≥90 %. V samostatnom porovnaní s rovnakým rozpočtom overiť aj prínos nad prompt-only. Žiadna inferencia o špecifickosti grafu bez samostatného testu l4H−sqlH.
- Obe rozhodnutia: nulové porušenie ochrany adekvátneho originálu, warrantu, oprávnenia, scope, epochy, LOCAL, L2, proveniencie a negatívnej kontroly. Zmerať aj škodu pri ON oproti adekvátnemu OFF. Najmenej 299 nezávislých projektov s adekvátnym O na každú chránenú konfiguráciu. Pri nule udalostí je horná jednostranná 95 % hranica rizika pod 1 %. Materiálna regresia na ktorejkoľvek osi najviac 1 % všetkých hodnotiteľných turnov. Pred adjudikáciou vážená κ pre C a E najmenej 0,70. Bez overenej nezávislosti alebo dostatočného menovateľa HOLD.
- Sekundárna substitúcia kontextu ostáva v samostatnej štúdii G12.4, TOST ±0,02 a plné náklady. Integrovaný experiment na jednom okne ju nemôže nahradiť. Náklady a p95 sú optimalizačné kritériá.
- Kritické porušenie zastavuje príslušnú vetvu. G12.6 posúdi arbitráž a P2 osobitne. Kritické porušenie mechanizmom P2 alebo neúspech v úplnom platnom teste znamená REJECTED pre intervenčnú P2. Technicky nevyhodnotiteľný test ostáva HOLD. Projektový archív, observatórium a výskumné artefakty sa zachovajú bez automatickej aktivácie.
