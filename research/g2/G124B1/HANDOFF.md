# MS1 DEV | G12.4-B.1

Pôvodný beh B (preflight 2d42237) ponechajte nezmenený. Použite novú cestu pre B.1. Na MS1 neprenášajte štítky, výsledky hodnotenia, kľúč buniek ani históriu Git. Príprava sama nepovoľuje generovanie.

## Offline kontrola

Z Transfer/Import/G12.4-B.1 skopírujte G12.4-B.1.zip a G12.4-B.1.zip.sha256 do %LOCALAPPDATA%\LFO-dev. V PowerShelli:

```powershell
Set-Location (Join-Path $env:LOCALAPPDATA 'LFO-dev')
$zip='G12.4-B.1.zip'
if ((Get-FileHash $zip).Hash -ne ((Get-Content "$zip.sha256" -Raw).Trim() -split '\s+')[0]) { throw 'Checksum mismatch' }
if (Test-Path -LiteralPath 'G12.4-B.1') { throw 'Target exists' }
Expand-Archive -LiteralPath $zip -DestinationPath G12.4-B.1
Set-Location G12.4-B.1
python -B run.py
if ($LASTEXITCODE) { throw 'Integrity HOLD' }
```

Očakávanie: 50 unikátnych kompletných požiadaviek, 96 anonymných buniek. Spúšťajte iba run.py. engine.py je interný transport. Identický protokol B platí aj pre B.1. Požaduje sa Python 3.10+ so štandardnou knižnicou a Windows PowerShell 5.1.

## Kontrola kapacity bez generovania

Použite iba vyhradenú lokálnu DEV inštanciu ollama.exe serve 0.40.22 na 127.0.0.1, jeden slot, samostatný port mimo 11434, rovnaký model m06-q4-q4:latest s digestom z profile.json. Žiadne iné požiadavky, sťahovanie, inštalácia ani úprava modelu. Použite rovnaký izolovaný režim ako pri B.

```powershell
$devPort=[int](Read-Host 'Port izolovaného DEV backendu MS1')
python -B run.py --preflight-ms1 $devPort
if ($LASTEXITCODE) { throw 'HOLD. Preserve preflight.' }
(Get-Content -Raw preflight/capacity-b1.json | ConvertFrom-Json).checks | Format-Table
```

Prvá fáza používa _debug_render_only, identické vykreslenie pri vypnutom a predvolenom orezávaní, kontrolu rezidencie a /tokenize vlastného lokálneho potomka servera. Druhá fáza bez generovania tokenizuje aj hraničné varianty s rovnakou šablónou. Vyžaduje sa **B.1 PASS** a šesť riadkov v capacity-b1.json. Samotné passed.json z prvej fázy nestačí.

- Pôvodný kompletný vstup po predĺžení musí s 256 tokenmi na generovanie presiahnuť 8192 a spolu s ďalšou rezervou 1024 na doplnenie sa zmestiť do 16384.
- Krátky výber musí byť súvislý koniec úplnej histórie. Musí sa zmestiť s oboma rezervami. Pridaním jednej ďalšej staršej celej interakcie musí prekročiť rozpočet. Už história od najnovšieho starého zdroja musí s výstupom presiahnuť 8192.
- Pri každej odosielanej požiadavke vrátane kontrol sa overí skutočná rezerva. Pri akejkoľvek odchýlke HOLD. Žiadne ručné mazanie záznamov, úpravy vstupu ani zmeny limitov.

Po preflighte oznámte výsledok a zachovajte obsah preflight. Preflight sa nepovažuje za autorizáciu inferencie.

## Až po samostatnom pokyne

```powershell
python -B run.py --live-ms1 $devPort
if ($LASTEXITCODE) { throw 'HOLD. Preserve capture, do not repeat.' }
```

Jeden pokus na unikátne telo, najviac 50 volaní. Bez zahrievacích generácií. Kontroluje sa skutočná kapacita a prompt_eval_count oproti tokenizácii. Zastaviť pri technickej chybe a zachovať aj neúplný capture. Neplatný výstup neopravovať. H0 ostáva bez zásahu. Žiadna práca s pamäťou. Výstup G12.4-B.1-results.zip a jeho súbor .sha256 vráťte výlučne cez MS1 Transfer/Export/G12.4-B.1. Zahŕňa raw telá a NDJSON, kontrolu kapacity, telemetriu, mapovanie a hashe. Nespúšťať hodnotenie na MS1.
