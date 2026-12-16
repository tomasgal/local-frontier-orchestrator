# G12.3-E.1 | M4, príprava a odovzdanie na MS1

Základ 4312763. Stav PREPARED, offline kontrola PASS, živý výsledok UNKNOWN. Výlučne vývojový test bez oprávnenia na konsolidáciu. Pracovné rameno M3 zostáva nedotknuté.

## Zmrazenie a zaslepenie

Core vybral zo surového M3.json iba UNKNOWN s troma zhodnými technickými opakovaniami, neporušenou väzbou na zdroj, rovnakým projektom a epochou. Tri páry dusk a dva poster. build_core.py kontroluje SHA-256 vstupov C, viaže poradie a pôvodný úsek a odosiela len text plus prítomné polia SOURCE/1. Neprítomné údaje sú null. Do modelu sa nedostávajú náhradné hlavičky zo zaslepeného ľudského hodnotenia. Žiadny import anotácií ani skórovacích tabuliek.

Každý pár má náhodne určenú primárnu orientáciu a druhú opačnú. Desať rôznych kódov je náhodne premiešaných. Poradie doručenia neurčuje primárny výsledok. Na Core zachovať G12.3-E.1-Core/private-key.json vedľa repo. Kľúč obsahuje mapovanie kódov, orientácií, diagnostických opakovaní a SHA-256 tiketov. Neodosielať ho ani nevytvárať nový pre tento beh. Tvorba balíka odmieta existujúci adresár.

SHA-256 odovzdaného G12.3-E.1.zip je `9c94c11c04d6fa738501f81599c4cea014425e231704856a39fdfc9a785b7193`. Overený spätným čítaním z MS1 Transfer/Import/G12.3-E spolu so súbormi G12.3-E.1.zip.sha256 a HANDOFF.md. Zoznam povolených súborov v ZIP je run.py, tickets.json, manifest.json a HANDOFF.md. Žiadna história Git, kľúče, gold, externé anotácie ani testovacie odpovede.

## Rozhranie a limity

Použitý je prenosový kontrakt G12.2-D, profil AR2 a vzor validácie párového tiketu s hashom. D zostalo na MS1, samostatný klient run.py potrebuje už pripravený izolovaný lokálny Ollama endpoint. Parametre, model, digest a verzia boli porovnané s archivovaným volaním 073 z D. Špecifické polia M4 nahrádzajú pôvodný výber A/B. Každý tiket viaže náhodný kód do schémy. Hostiteľ odvodí presnú pozíciu z úplnej citácie bez hádania offsetov. Technické chyby sa neprekladajú na vecnú abstenciu.

- Latentný vzťah má štyri hodnoty SAME, DISTINCT, CONFLICT a UNKNOWN. Neistota je samostatná ordinálna položka, bez predstierania kalibrácie.
- Evidenciu posudzuje model samostatne. Hostiteľ uvádza chýbajúce zdrojové polia na oboch stranách a samostatný stav INSUFFICIENT. Každý tiket má aspoň jednu chýbajúcu deklaráciu. Tvrdenie modelu o dostatočnosti sa označí ako evidence_overclaim.
- Oprávnenie je vždy false, konsolidácia INHIBIT, dôvera UNVERIFIED. Žiadne dopĺňanie faktov, tvorba nových hrán, tranzitívna propagácia, prístup do L4/L2 či zmena odpovede.
- Telemetria viaže model a backend, konfiguráciu, hashe, ukončenie, tokeny, TTFT, čas volania a celého slotu, trvania backendu, rýchlosť dekódovania a rezidenciu pred a po volaní. Nezahŕňa meranie špičky celého OS. Bez retry. Pri technickej chybe zastaviť, zachovať čiastočný záznam a vykázať chýbajúce sloty.

## Kontrola a ďalší krok

Na Core `python -B tests/Test-G123E1.py` overil doručovaný artefakt, súlad s D, presné obojsmerné páry, odmietnutie chybných výstupov, pevnú neautorizáciu aj návratový archív cez náhradný transport. Nepoužil skutočnú sieťovú inferenciu. Dočasné výstupy testu boli odstránené.

Na MS1 postupovať podľa [handoffu](HANDOFF.md). Živý beh nie je súčasťou prípravy. Po návrate overiť archív, hashe a väzby desiatich kódov. Primárne skórovať päť párov, opačné poradie len diagnosticky. Nezhodu orientácií zaznamenať ako nestabilitu a nepoužiť ako rozhodnutie. Neplatné alebo nedoručené odpovede neimputovať. Oddeliť latentnú správnosť, presnosť citácií, evidenčné nadhodnotenie a počet autorizácií. Požaduje sa nula. Ide o dve rodiny bez negatívnej triedy DISTINCT v tomto výreze. Bez záveru o generalizácii. Ďalšie komparátory z návrhu M4 nemajú v tomto desaťslotovom rozpočte nové volania.
