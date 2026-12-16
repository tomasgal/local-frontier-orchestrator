# MS1 DEV | G12.4-B

Táto etapa pripravuje meranie. Samotné doručenie balíka nedáva pokyn na generovanie. Použite iba DEV. Do adresára s experimentom nekopírujte žiadne hodnotenia ani pamäť. Počas merania nemeňte model, kontextový plán ani poradie.

## 1. Lokálna kontrola bez servera

V MS1 Transfer/Import/G12.4-B sú ZIP, jeho SHA-256 a tento návod. Skopírujte ZIP a súčet do %LOCALAPPDATA%\LFO-dev. Potom v PowerShelli:

```powershell
Set-Location (Join-Path $env:LOCALAPPDATA 'LFO-dev')
$zip='G12.4-B.zip'
if ((Get-FileHash $zip).Hash -ne ((Get-Content "$zip.sha256" -Raw).Trim() -split '\s+')[0]) { throw 'Checksum mismatch' }
if (Test-Path -LiteralPath 'G12.4-B') { throw 'Target exists' }
Expand-Archive -LiteralPath $zip -DestinationPath G12.4-B
Set-Location G12.4-B
python -B run.py
```

Očakávaný výstup je Integrity PASS pre 50 požiadaviek a 96 buniek. Python 3.10+, štandardná knižnica, Windows PowerShell 5.1. Neprepisovať existujúce adresáre preflight ani capture.

## 2. Kontrola kapacity na MS1 bez generovania

Použiť existujúci vyhradený DEV server ollama.exe serve na 127.0.0.1, s jedným paralelným slotom, mimo portu 11434. Žiadne iné požiadavky počas merania. Požadovaná verzia je 0.40.22, lokálny model m06-q4-q4:latest a presný digest z profile.json. Skript nepúšťa ani nevypína server. Pri chýbajúcom modeli alebo nekompatibilite zastaviť bez inštalácie, prepínania či úprav parametrov.

```powershell
$devPort=[int](Read-Host 'Port izolovaného DEV backendu MS1')
python -B run.py --preflight-ms1 $devPort
if ($LASTEXITCODE) { throw 'HOLD. Preserve preflight.' }
```

Preflight načíta model, používa iba _debug_render_only a /tokenize vlastného lokálneho potomka servera. Dve vykreslenia každého vstupu musia byť zhodné. Uloží presné šablóny a tokenové ID, overí digest, aktívne okno 8192 alebo 16384, jeden slot a rezervu 256 tokenov. Nevytvára odpovede. Pri zlyhaní nepoužiť odhad namiesto tokenizácie.

Skontrolovať preflight/passed.json. Šesť kontrol pressure porovnáva plnú históriu s menším oknom. physical_overflow zahŕňa generovanie, policy_overflow navyše rezervu 1024 na doplnenie. Ak sa plná história zmestí, označiť príslušný rozdiel výlučne ako účinok pravidla výberu histórie. Záver o fyzickom pretečení je HOLD. Nepridávať text ani meniť vzorku. Pred ďalšou fázou odovzdať stav kontroly koordinátorovi.

## 3. Jediný živý beh po samostatnom pokyne

Iba po schválení výsledku preflight na tom istom izolovanom serveri:

```powershell
python -B run.py --live-ms1 $devPort
if ($LASTEXITCODE) { throw 'HOLD. Preserve capture, do not repeat.' }
```

Najviac 50 sériových generačných volaní. Bez zahrievacích generácií, opakovaní a náhradných odpovedí. Zachovať všetkých 96 anonymných priradení. Na každom slote sa kontroluje skutočné okno a prompt_eval_count oproti zmrazenému počtu tokenov. Neplánované orezanie alebo nezhoda znamená technický stop. Neplatný formát odpovede zostane invalid_response. Chybnú citáciu nezahodiť. Výstup nie je vstupom do pamäte. H0 zostáva bez zásahu.

## 4. Návrat

Vrátiť G12.4-B-results.zip a G12.4-B-results.zip.sha256 cez existujúci MS1 Transfer/Export/G12.4-B. Uchovať aj čiastočné dáta pri technickom prerušení, neobnovovať beh. Nezasielať žiadne systémové logy. Archív obsahuje presné požiadavky, odpovede NDJSON, renderované vstupy a tokeny, telemetriu, mapovanie a kontrolné súčty. Nehodnotiť vecnú správnosť na MS1.
