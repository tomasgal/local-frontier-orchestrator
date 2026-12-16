# Návrh konfiguračného kontraktu G12.5

**Len špecifikácia.** Neexistuje nový konfiguračný súbor, prepínač, provider, editor, loader ani produkčná zmena. Nasledujúce názvy označujú logické polia návrhu. Nie sú platnými príkazmi ani kľúčmi aktuálneho LFO.

| Oblasť | Význam | Návrh správania |
|---|---|---|
| Katalóg stratégií | Identifikátor, verzia, schopnosti, obmedzenia, odkaz na dôkaz, stav implementácie a kompatibilita | Zachovať historické ID a záznamy aj pri negatívnom výsledku |
| Technická dostupnosť | Navrhnutá, dostupná offline, spustiteľná v DEV, akceptovaná pre konkrétne prostredie | Overuje sa z reálnej kombinácie verzie, modelu, kapacity, rolí a zdrojov |
| Empirický stav | UNKNOWN, HOLD, GO, REJECTED s rozsahom platnosti | Výsledok jednej kompetencie nepovýši inú |
| Odporúčanie | Referencia stabilnej verzie, kandidát konfigurácie, odporúčaný profil po akceptácii | Profil má vlastnú revíziu a samostatné rozhodnutie |
| Aktivácia | Požadovaná stratégia, povolený režim, projekty, trasa, trvanie a rozpočet | Explicitná iba v podporovanom prostredí a podľa pôvodného admission |
| Efektívny stav | Skutočne zvolená stratégia, dôvod inhibície, dostupnosť evidencie, verzia politiky a rozsah | Audit po turne oddelí úmysel, schopnosť, autorizáciu a vykonanie |

### Referenčné profily

- Stabilná 9.7.2.1: pôvodná konfigurácia, žiadna tichá zmena používateľských volieb. Na porovnanie je zmrazené OBSERVE.
- Kandidát 9.7.3: H0 pre oprávnené kontrakty v experimente, denné L0–L3, projektová L4 predvolene vypnutá. Empiricky HOLD. Kandidát nie je novým inštalačným defaultom.
- Projektový experiment: identický H0 plus samostatne aktivovaná viazaná L4/3.M3. Roly M0–M3 z G12.4 sú faktory experimentu a neoznačujú stratégie konsolidácie. Používať plne kvalifikované ID etapy.
- Výskum: AR0-RAW/AUTH, AR1–AR5, prompt-only, varianty H0–H3, SQLite aj L4 zostávajú v katalógu podľa skutočnej pripravenosti. AR6–AR8 sú podmienené. M4 iba diagnostická hypotéza bez možnosti zmeny stavu. Žiadny automatický výber iného modelu podľa dostupnosti.

### Pravidlá

Povolenie zásahu sa vždy odvodzuje zo všetkých existujúcich brán vrátane konkrétneho režimu G2. OBSERVE a ADVISE nesmú nahrádzať text. ON pri pamäti nepovoľuje zásah. Pri chýbajúcom dôkaze zachovať originál, vypísať technický dôvod mimo odpovede a v experimente označiť nedostupnosť. Zakázaný tichý prechod na iné rameno alebo vzdialený backend. Neudeliť vyššiu právomoc vôľou používateľa v neoverenom texte.

Projektový manifest musí vymedziť úlohu, vlastníka, oprávnené zdroje, projekt, epochu, role, kvóty, retenciu a explicitné vypnutie. Po vypnutí končí prístup aj zber. Pri zmene scope alebo epochy sa zneplatnia dočasné väzby. Žiadne L4 → L2, profilovanie, čítanie naprieč projektmi ani zber z daily chatu. Zmeny odporúčania, experimentálnej dostupnosti a predvoleného režimu majú samostatné revízie a rollback.
