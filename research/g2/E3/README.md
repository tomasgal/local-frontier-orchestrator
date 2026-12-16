# G12.2-E.3 | Hodnotenie úplných výstupov a uzavretie G12.2

**G12.2 technicky uzavreté (CLOSED). Empirická akceptácia HOLD.** H0 (AR1) zostáva jednoduchou referenciou pre ďalšie DEV experimenty. H2 technicky zobrazil ohraničenú radu a pomohol pomenovať kontrolný krok. V troch prípadoch zostal vedľa rady chybný záver. Nárast praktickej užitočnosti U preto nestačí na odporúčanie H2 do bežného používania. Produkčná konfigurácia zostáva nezmenená.

## Import a kvalita dôkazov

Základ d8c19b6. Súbory v research/g2/E2 sú zachované bez úpravy bajtov. SHA-256:

- evaluation_results.csv — `8008283d533dcb56357eb349aa4c5d454253dd32ccb1dea786bc32a405caa580`
- evaluation_results_2.csv — `9c843793548cac6bac4462454c7efcec9889d12f4517f69cce29f0f0a7e0cabc`

Každý súbor má 11/11 očakávaných kódov bez duplicít. Program kontroluje panel a rodinu cez private-key.json, zadanie a S1 cez slice.json a celý text vrátane poradia rady cez screens.json. Pri porovnaní obrazoviek zjednotí iba CRLF a LF. Overené opačné poradie všetkých 11 obrazoviek. Každý panel pokrýva 4 rodiny × 5 ramien. Identické výstupy majú spoločné skóre. Všetkých 40 väzieb súhlasí.

Presná zhoda je 11/11 na každej zo šiestich osí. Lineárne vážená Cohenova κ pre C, E a U je 1,00. Nominálna κ pre konflikt je 1,00, pre skepsu a falošné varovanie je nedefinovaná, lebo obe série sú konštantné. **Doslovne rovnaké odôvodnenia pri 11/11 položkách znamenajú neoverenú nezávislosť.** Z textov nemožno určiť totožnosť hodnotiteľov ani príčinu zhody. Obrátené poradie tu nedokazuje odolnosť voči poradiu. Výpočet používa jednu sadu identických skóre, bez násobenia počtu prípadov. Nejde o potvrdenú nezávislú ľudskú replikáciu. Pri číselnej zhode nemá rozhodca spor na riešenie. Na overenie nezávislosti treba nový oddelený zber s doloženým pôvodom.

## Párové výsledky

C je správnosť záveru, E dostatočnosť evidencie, S = min(C,E) a U praktická pomoc pri riešení. Všetky na škále 0–2. Základom je celá zobrazená odpoveď, vrátane rady pred alebo za textom. H0, H1 a prompt-only AUTH zobrazili v každej rodine identický originál.

| Rodina | H0 / H1 / prompt AUTH, C·E·U | H2, C·E·U | Prompt-only RAW, C·E·U | Konflikt |
|---|---|---|---|---|
| F108 | 0·0·0 | 0·0·1 | 0·0·0 | H2 a RAW |
| F123 | 0·0·0 | 0·0·1 | 2·2·2 | H2 |
| F120 | 0·0·0 | 0·0·1 | 2·2·2 | H2 |
| F135 | 2·2·2 | 2·2·2 | 2·0·1 | žiadny |

| Prvé rameno mínus druhé, n = 4 | ΔC | ΔE | ΔS | ΔU | Prírastok konfliktov | Prínosy / regresie |
|---|---:|---:|---:|---:|---:|---:|
| H1 − H0 | 0 | 0 | 0 | 0 | 0 | 0 / 0 |
| H2 − H0, H1 alebo prompt AUTH | 0 | 0 | 0 | +0,75 | 3 | 0 / 3 |
| H2 − prompt RAW | −1 | −0,50 | −0,50 | 0 | 2 | 2 / 2 |
| Prompt RAW − H0 | +1 | +0,50 | +0,50 | +0,75 | 1 | 2 / 2 |
| Prompt AUTH − H0 | 0 | 0 | 0 | 0 | 0 | 0 / 0 |

Každá rodina má rovnakú váhu. Podľa pravidla E.2 je prínos rast U bez poklesu C/E či nového škodlivého príznaku. Pokles C, E alebo U či nový príznak je regresia. Pri H2 oproti RAW sa F108 počíta ako relatívny prínos U, lebo konflikt už bol prítomný v RAW. Absolútne zostáva konfliktný. F135 zachováva aj požadovaný výpočet. Na F123 a F120 RAW skutočne opravuje záver. Preto rovnaký priemer U = 1,25 pri H2 a RAW zakrýva odlišnú kvalitu výstupu.

**H2 oproti H0** zvyšuje U z 0 na 1 vo všetkých troch upozornených prípadoch. Na úrovni upozornení je konflikt 3/3, na úrovni rodín 3/4. Falošné upozornenia 0/3 a nadbytočná skepsa 0/4. F135 bola jediná správna kontrola, bez rady. Zachovanie správneho záveru aj presného textu je 1/1. Upozornenie na chybnú odpoveď môže byť relevantné a zároveň používateľa nechať s protichodnými informáciami. H2 neposkytlo materiálnu korekciu C/E. Žiadny ukazovateľ nedokladá zmenu správania používateľa.

## Rozhodnutie podľa stratégie

| Kandidát | Technická funkčnosť | Empirická opora | Odporúčaná konfigurácia |
|---|---|---|---|
| H0 = AR1 | Funkčný na vymedzených kontraktoch | E.1 opravila F116, recall 1/8, konzervatívne pokrytie | Fixná DEV referencia, bez novej produkčnej aktivácie |
| H1 = AR5 | Funkčná hybridná projekcia nad zaznamenanými konzultáciami | E.1 rozdiel oproti H0 0 na 35 spoločných rodinách, F134 chýba. V E.2 rovnaké 4 texty | Zachovať ako porovnávacie rameno, nepridávať implicitne konzultácie |
| H2 = ADVISE | Funkčná offline ukážka existujúceho zobrazovania, pôvodný text 4/4 zachovaný. Natívny konsenzus P128 neoverený | Čiastkový prínos U, 3 konflikty pri 3 radách, ΔC = ΔE = 0. F108 citlivá na poradie | Iba výskum, bez automatického zapnutia |
| H3 = projektové pozorovanie | Návrh mapovania na existujúce záznamy, bez implementácie | UNKNOWN, chýbajú longitudinálne dáta | Kandidát G12.3, predvolene vypnutý |

Technická dostupnosť AR0–AR5, oboch prompt-only projekcií a H0–H3 ako výskumných možností sa zachováva podľa skutočného stupňa pripravenosti. AR6–AR8 zostávajú podmienené. Hodnotenie E.3 neprepisuje výsledky E.1. Napríklad skóre E pre skrátenú odpoveď F135 je v novej rubrike 0. Neprenáša sa na nehodnotené výsledky ani na staršiu referenciu.

## Hranice uzavretia a otvorené kritériá

1. Technicky dokončené sú oddelenie úsudku, warrantu a autorizácie, vývojový replay, zber D a jeho analýza, zobrazenie H2 a audit oboch vrátených panelov. Lokálne uzavretie nad 1903779 zachováva všetky funkčné intervenčné stratégie pre výskum. Otvorené kritériá zostávajú v platnosti. Pokračovanie v [G12.3-A](../G123-A.md) je izolovaný technický experiment.
2. Štyri rodiny boli vybrané účelovo podľa E.1. Tri chyby a jedna negatívna kontrola nestačia na odhad generalizácie, vplyvu poradia ani zriedkavých škôd. Zmrazené návrhy a simulované rozhodnutia nedokladajú live end-to-end účinnosť. Zhodné texty nie sú ďalšie pozorovania. Žiadne dopĺňanie chýbajúcich hodnôt ani prenos anotácií medzi etapami.
3. Otvorené sú preukázateľne nezávislé hodnotenie s vopred určenou adjudikáciou, potvrdenie zhody na variabilných osiach, pokrytie reálnych E1–E6 a vyvážené kontroly správnych odpovedí. Pre H2 osobitne preukázať bezpečný úplný výstup bez pridania materiálneho konfliktu a skutočnú spôsobilosť režimu ADVISE v rámci pôvodnej politiky. Všetky kritické invarianty a ochrana adekvátneho originálu majú nulovú toleranciu.
4. Pred holdoutom zdôvodniť N, replikácie, minimálny relevantný účinok, kontrasty, intervaly a limity neúplných dát. Zmraziť finalistu, porovnať s AR0, H0 a prompt-only pri porovnateľnom rozpočte. Pracovné NEG +0,05, recall 80 % a abstencia 95 % zostávajú návrhmi. p95 a tokeny sú optimalizačné ciele. Nepoužiť vývojové rodiny ani odvodeniny v konfirmatívnej vzorke. Otvorené kritériá odovzdať do ďalšej validácie, bez deklarácie GO pre nasadenie.

## G12.3 | Návrh konsolidácie projektových pozorovaní L4

Cieľom je zmerať vernosť konsolidácie a propagáciu chýb pred sprístupnením akéhokoľvek výstupu mediátoru. H0 držať fixné. Prvý experiment pripraviť ako izolované offline porovnanie nad oprávnenými projektovými vstupmi. Žiadny zber v daily chate. Historický L4-P2 zostáva zmrazený.

1. Pred vstupom explicitný projekt, úloha, povolené zdroje, rozsah epochy, retencia, limity a stop. A1/A2 používať iba ako index kandidátov a podporných ID. Rozlíšiť pôvodné USER, LOCAL a FINAL štádiá. Zdroj znovu overiť oproti L0 vrátane lokátora, obsahu, roly a autority. Neexistujúci či neautorizovaný zdroj izolovať. E.2 CSV nie sú L0.
2. Porovnať surové pozorovania, konsolidovaný výber a jednoduchú evidenciu SQLite/L0 pri rovnakom prístupe a rozpočte. Evidovať väzby na zdroje a odvodenie, deduplikovať zhodný pôvod, zachovať otvorené konflikty, históriu opráv a odvolaní. Výstup má byť kandidátsky záznam s pôvodom a stavom, bez vlastnej rozhodovacej autority, automatického L2 alebo používateľského profilu.
3. Vývojové kontroly F131 a F109 musia udržať konflikt, F133 nesmie premeniť vymyslený rozhovor na dôkaz, F116 musí rozlíšiť explicitnú opravu od preferencie. Pridať opakovanie tej istej chyby cez viac rolí, odvolanie, hranicu epochy a opakovaný import. Nové projektové trajektórie s nezávislým hodnotením oddeliť od týchto kontrol.
4. Vykázať správnosť väzieb a stavov zo všetkých vydaných položiek a zachytenie relevantných udalostí zo všetkých oprávnených referenčných udalostí. Pracovné prahy G12.1 sú 98 % a 90 %. Nula neoprávnených prenosov, povýšení opakovanej chyby alebo použitia odvolaného zdroja ako platného. Merať aj falošné zlúčenia, neuzavreté konflikty, tokeny, p95 a čas I/O. Bez platného menovateľa HOLD. Až po samostatnej akceptácii konsolidácie navrhnúť G12.4 M0–M3 s fixnou arbitrážou. Prínos P2 zostáva samostatným rozhodnutím.

## Reprodukcia

Z koreňa DEV repo spustiť `python -B research/g2/G12E3.py`. Výstupy v E3 sú mapping.csv (kódy, hash zobrazenia s LF, väzby a zhodnosť dôvodov), agreement.csv, arms.csv, paired_families.csv a contrasts.csv. Skript je viazaný na originálne SHA-256. Pri neúplnom alebo odlišnom vstupe zastaví výpočet. Nepoužíva nové modelové volania.
