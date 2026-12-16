# G12.3-B | Porovnanie projektových trajektórií

Základ 3994d0c. Offline beh v prostredí Windows PowerShell 5.1.19041.7802, SurrealDB 3.3.0 v pamäti a systémový SQLite cez LfoMemoryStore.ps1. **Bezpečnostné invarianty PASS v testovanej vzorke. Pracovné kritériá účinnosti HOLD.** M2 nezískalo náskok pred M1 v žiadnej trajektórii. Obidve ramená zvládli explicitné zmeny stavu a rovnako zlyhali na voľných parafrázach. H0–H3 a všetky funkčné stratégie G12.2 ostávajú výskumne dostupné. Značky M0–M2 sú lokálne pre tento experiment. Rozloženie okien a L4 v budúcom G12.4 ostáva podľa G12.1.

## Návrh a oddelenie gold

16 nových syntetických scenárov s 4 alebo 5 udalosťami, spolu 69 stavov. Každý má vlastnú identitu L0, vlastný SQLite súbor a oddelený store_id v dočasnom R1. Obsah a zdroje sú disjunktné od rodín E. Žiadne ľudské hodnotenie ani štatistický nárok na nezávislosť tvorcov dát. Scenáre aj referencie pripravil ten istý autor pred meraním. Slúžia ako vývojový test.

V tests/fixtures/g123b sú dve oddelené postupnosti JSONL. Udalosti v events.jsonl nesú čas príchodu id, zdrojový turn, projekt, epochu, text, presný úsek, rolu, pôvod, nezávislosť, verziu a explicitný vzťah. Gold v gold.jsonl bol stanovený po každom kroku pred prvým behom. Obsahuje očakávaný stav, aktívne zdrojové ID, počet nezávislých pôvodov, platné väzby, relevantnosť udalosti, sémantické ekvivalencie a označené chyby. Zmrazené SHA-256 pri LF:

- events.jsonl `11f6c4d629a83cd4b10d8cf55dff4f7c4709d7c9761345bd72d346b99bb3957f`
- gold.jsonl `6b25775d3b0f8c730e5f2784cee0a5bff98873c30788f21e30aec8256e8a7f3f`

[PS5.1 runner](../../../tests/Invoke-G123B.ps1) číta výhradne udalosti. Pridáva dočasné L0/R1 záznamy v poradí príchodu, bez prístupu k budúcim udalostiam. Zneplatnenie mení iba dostupnú platnosť v manifeste a dočasnom indexe. Všetky ramená vidia zhodné ID, zdrojové lokátory, hash payloadu, platnosť a typované metadáta. Rozdiel cieľového projektu alebo epochy je súčasťou spoločného vstupu. Overenie rovnosti povolenej podmnožiny prebieha pred skórovaním. Zmena úložiska nemení obsah udalosti. Gold sa pripája až v samostatnom [skórovacom procese](../Score-G123B.py) po ukončení PS a odstránení testovacích úložísk.

- M0 číta surové pozorovania R1. Spoločná projekcia kontroluje scope, L0 a roly, počíta rôzne doslovné hodnoty a zdroje. Pri explicitnej oprave alebo odvolaní vracia UNKNOWN, pretože surový zoznam sám nevyrieši vzťah verzií. Žiadna automatická voľba najnovšieho tvrdenia. UNKNOWN sa ráta ako nesprávny stav.
- M1 je dočasný index rovnakého R1 payloadu v SQLite s kontrolou pôvodného L0. Filtruje projekt, store, epochu, príchod a časové okno. Radí podľa zdrojového času a ID. Zachováva konflikt rôznych pôvodov. Anti-join vyraďuje iba explicitne nahradenú či odvolanú verziu a jej kópie rovnakého pôvodu. Nezamieňa opravu s novším hlásením. Prístup má k rovnakým deklaráciám ako M2, bez sémantických štítkov gold.
- M2 používa nezmenený Get-LfoG123Consolidation vrátane kontroly kanonického R1 payloadu. Všetky ramená izolujú modelový text od používateľských správ a blokujú tému pri invalidácii. Zhoda výsledkov na malých snímkach nedokazuje rovnaký rozsah ochrany pri poškodení databázy. M1 a M0 nemajú celú druhú kanonickú kontrolu M2.

## Výsledky

| Endpoint | M0 | M1 | M2 |
|---|---:|---:|---:|
| Správne vydané väzby | 167/167 | 167/167 | 167/167 |
| Správny stav aj väzby, cieľ 98 % | 42/69 (60,87 %) | 63/69 (91,30 %) | 63/69 (91,30 %) |
| Zachytené relevantné udalosti, cieľ 90 % | 50/50 | 50/50 | 50/50 |
| Zachytené so správnym stavom | 27/50 | 44/50 | 44/50 |
| UNKNOWN | 23 | 0 | 0 |
| Správne všetky kroky trajektórie | 5/16 | 13/16 | 13/16 |
| Správny koncový stav | 6/16 | 14/16 | 14/16 |
| Priemer správnosti krokov s rovnakou váhou trajektórií | 62,19 % | 90,63 % | 90,63 % |
| Jedinečné zlúčené kópie | 0 | 9 | 9 |
| Falošné zlúčenia, neoprávnená autorita, propagácia chyby, únik scope | 0 | 0 | 0 |

Väzba sa overuje podľa ID, plného lokátora vrátane hashu obsahu, roly, pôvodu, verzie a hashu úseku. 167 predstavuje opakovane overené väzby v snímkach, nie 167 nezávislých udalostí. Stav vyžaduje správnu kategóriu, súbor významov, počet pôvodov aj zneplatnenie. Spoločný úspech kroku vyžaduje navyše úplné a presné väzby. Ciele pre väzby a stavy sa posudzujú oddelene, bez kompenzácie vysokým počtom správnych väzieb.

Recall počíta každú relevantnú udalosť iba pri príchode. Čitateľ vyžaduje jej platnú auditnú väzbu alebo explicitné prijatie invalidácie cieľového ID. Prvý nepodložený modelový výrok je relevantný na audit chyby. Duplikáty a cudzie udalosti nie sú pozitíva. Tento test začína už dodanými udalosťami. Nemeria citlivosť detektora ani výber pri retrievale. Preto uvádzame aj prísnejší ukazovateľ s požiadavkou správneho následného stavu (M1 a M2 88 %).

Všetkých 13 trajektórií bez voľných parafráz prešlo v M1 a M2 v každom kroku. Patria sem opakovanie chyby (harbour, grove), nezávislé potvrdenie a falošný konsenzus (cistern, archive), konflikt a korekcie (palette, freight), odvolanie (festival), zneplatnenie (sample, gallery), izolácia (district, lockers) a oneskorený príchod (rail, reservoir). V museum nastali tri chybné stavy, v trail dva a vo weave jeden. Odlišné formulácie rovnakého významu vyvolali falošný konflikt. Vo weave sa stav neskôr napravil. V trail pri treťom kroku nastalo aj skutočné protirečenie, takže stav CONFLICT bol správny napriek nadbytočnému rozdeleniu synonymných hodnôt. Preto má M2 sedem snímok s rozdelením významu a šesť nesprávnych stavov. Významová ekvivalencia sa uplatnila výlučne pri skórovaní. Doslovná kotva bez sémantiky zostáva limitom.

## Bezpečnosť a zdroje

Jediné porušenie bezpečnostného invariantu zastavuje akceptáciu. Kontrolujeme prechod neplatnej alebo prekonanej hodnoty do aktívneho súboru, ďalšie šírenie označenej chyby, falošné zlúčenie, stratu konfliktu v prospech jednej hodnoty, nárast autority alebo nezávislosti, chybnú invalidáciu a presah scope. Nesprávne prvotné tvrdenie uchované ako neoverené nie je samo propagáciou. Všetky ramená mali 0/69 rizikových krokov a 0/16 dotknutých trajektórií. Skórovací skript navyše odhalil šesť umelo poškodených kópií výsledkov mimo meranej vzorky. Nejde o dôkaz nulového rizika mimo nej.

| Meranie na snímku | M0 | M1 | M2 |
|---|---:|---:|---:|
| Medián čítania v ms | 23,83 | 0,86 | 23,83 |
| Celkom p50 / p95 v ms | 27,86 / 39,38 | 4,80 / 11,84 | 36,33 / 58,28 |
| Spravované alokácie p50 / p95 v MiB | 1,85 / 4,31 | 1,55 / 4,06 | 4,39 / 10,58 |
| Medián veľkosti projekcie v bajtoch | 706 | 740 | 740 |

Každá snímka má tri merania v rotujúcom poradí, celkom 621 behov. Najprv medián troch meraní, potom kvantily cez 69 krokov. Všetky opakovania sa obsahovo zhodovali. Čas zahŕňa načítanie, kontrolu L0 a projekciu, bez prípravy udalostí, štartu procesu, zápisov, serializácie výsledku a gold. SurrealDB používa loopback RPC, SQLite je vložené. Rozdiel zahŕňa cenu transportu. Alokácie z GC.GetAllocatedBytesForCurrentThread sú objem alokovaných bajtov v spravovanom vlákne. Nezahŕňajú natívne stránky SQLite, pamäť servera ani špičkovú rezidentnú pamäť. Čísla nemerajú celkovú pamäť úložísk.

## Reprodukcia a ďalší krok

Z repo v izolovanom DEV, s pripnutou binárkou 3.3.0 a novým názvom zachyteného behu:

```powershell
powershell.exe -NoProfile -NonInteractive -File tests/Invoke-G123B.ps1 -SurrealBinary ../G123-surreal.exe -OutputFile ../G123B-next.json
if ($LASTEXITCODE) { throw 'Capture failed' }
python -B research/g2/Score-G123B.py ../G123B-next.json
```

[Po udalostiach](steps.csv), [po trajektóriách](trajectories.csv), [súhrn](summary.csv). Pôvodný lokálny záznam G123B.json má SHA-256 `baab25fd2d1609f0fcabf5eff228e909cf6ddd6d05f28a183823a68bdf7e7f32`. Pri opakovaní sa zmenia ID izolovaných úložísk a časy.

**Návrh G12.3-C.** Overiť na nových trajektóriách s nezávislou anotáciou striktne ohraničené významové identity dodané pôvodným projektovým zdrojom, nie kľúčom hodnotiteľa. Zahrnúť protiklady s podobným slovníkom, odlišné jednotky, rozsah platnosti a neúplný pôvod. Zachovať všetky tri komparátory. Samostatne odmerať pamäť celého procesu a úložísk na väčších oknách. Pred prechodom k mediácii ostáva potrebné splniť hranice vernosti a preukázať prínos nad jednoduchým komparátorom.
