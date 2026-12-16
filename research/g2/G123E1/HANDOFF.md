# G12.3-E.1 | MS1 DEV | 10 zadaní

Iba izolovaný offline výskum. Balík obsahuje desať zmrazených tiketov v poradí spracovania. Nemeňte vstupy, poradie ani parametre. Žiadne dopĺňanie údajov, opakovanie chybných výstupov, vyhľadávanie alebo aktivácia pamäte. Všetky úsudky sú predbežné. Oprávnenie na konsolidáciu zostáva vypnuté.

## Príprava bez inferencie

Na MS1 z existujúceho Transfer/Import/G12.3-E skopírujte ZIP aj súbor .sha256 do %LOCALAPPDATA%\LFO-dev. Spúšťajte iba z DEV mimo PROD. V PowerShelli:

```powershell
Set-Location (Join-Path $env:LOCALAPPDATA 'LFO-dev')
$zip='G12.3-E.1.zip'
if ((Get-FileHash $zip).Hash -ne ((Get-Content "$zip.sha256" -Raw).Trim() -split '\s+')[0]) { throw 'Checksum mismatch' }
if (Test-Path -LiteralPath 'G12.3-E.1') { throw 'Target already exists' }
Expand-Archive -LiteralPath $zip -DestinationPath G12.3-E.1
Set-Location G12.3-E.1
python -B run.py
```

Vyžaduje Python 3.10+ so štandardnou knižnicou. Očakávaná kontrola je 10 tiketov, päť obrátených dvojíc. Bez prepínača sa nič nepripája na backend.

## Živý beh iba po samostatnom pokyne na MS1

Použite existujúci vyhradený DEV server Ollama z experimentu D, výlučne na 127.0.0.1 a samostatnom porte. Žiadny zdieľaný server, bežný port 11434, iný model, automatická inštalácia ani aktualizácia. Server musí zostať dostupný počas celého behu. Predpoklad je verzia 0.40.22, m06-q4-q4:latest s digestom 87ac37d132039bb23a804acf2cbed34e03f7f55d8cc4bfa55fa51f213339c27d a kontext 16384. Pri nesúlade zastaviť bez zmeny konfigurácie. Samotný klient server nespúšťa ani nevypína.

```powershell
$devPort = [int](Read-Host 'Port izolovaného DEV servera MS1')
python -B run.py --live-ms1 $devPort
if ($LASTEXITCODE) { throw 'HOLD. Preserve capture. Do not retry.' }
```

Desať samostatných POST /api/chat, bez histórie. Streamované odpovede, think=false, seed 132, temperature=0, num_predict=256. Parametre profilu sú pevné v run.py. Kontroly verzie, inventára a rezidencie sú iba čítania. Pri technickej chybe zastaviť a zachovať rozpracovaný adresár capture. Neplatný JSON, nesprávny tiket, citácia či nedokončenie z dôvodu limitu ostávajú bez kandidáta. UNKNOWN je platná abstencia.

## Odovzdanie

Po úspešnom behu vrátiť iba G12.3-E-results.zip a G12.3-E-results.zip.sha256 cez existujúci MS1 Transfer/Export/G12.3-E. Archív obsahuje presné požiadavky, odpovede NDJSON, observations.jsonl a manifest. Nespracovávať výsledky proti referenciám na MS1.

Každý záznam viaže tiket, zdroje, hash požiadavky a dostupnej odpovede, predbežný jazykový vzťah, úsudok o evidencii, neistotu, doslovné citácie s intervalom [start,end), chýbajúce polia a samostatné rozhodnutie hostiteľa. Trvania Ollama sú v ns, ďalšie jednotky vyjadrujú prípony. Veľkosti sú v bajtoch. Zachovať všetky výsledky vrátane technických chýb. Výstup nie je vstupom do L4/L2 ani do odpovede používateľovi.
