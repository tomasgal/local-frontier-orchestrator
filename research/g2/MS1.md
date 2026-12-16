# MS1 | Offline integration

Use only the DEV root. The full bundle includes the maintenance base, phase A and phase B. Verify the SHA-256 sidecar before fetching. Never overwrite a dirty checkout or an existing branch. These commands create a separate local review branch and leave the original ref intact.

```powershell
Set-Location (Join-Path $env:LOCALAPPDATA 'LFO-dev')
$bundle = (Resolve-Path './G12.2-B.bundle').Path
$expected = ((Get-Content -LiteralPath "$bundle.sha256" -Raw).Trim() -split '\s+')[0]
if ((Get-FileHash -LiteralPath $bundle -Algorithm SHA256).Hash -ne $expected) { throw 'Checksum mismatch' }
Set-Location ./repo
if ((git status --porcelain) -or $LASTEXITCODE) { throw 'Require a clean DEV repository' }
git bundle verify $bundle
if ($LASTEXITCODE) { throw 'Bundle verification failed' }
git fetch --no-tags $bundle refs/heads/G12-Core-Dev
if ($LASTEXITCODE) { throw 'Fetch failed' }
git merge-base --is-ancestor 0c949c6194c959da4ebaa3531e6f72d6e5ac3f9b FETCH_HEAD
if ($LASTEXITCODE) { throw 'Wrong maintenance base' }
git log --oneline 0c949c6..FETCH_HEAD
git switch -c G12-MS1-Dev FETCH_HEAD
if ($LASTEXITCODE) { throw 'Branch unavailable' }
powershell.exe -NoProfile -NonInteractive -File tests/Test-LfoG12Pilot.ps1 -OutputDirectory ../G12-MS1-pass
if ($LASTEXITCODE) { throw 'Stop integration' }
```

If there is no DEV repository, verify the checksum and use `git clone -b G12-Core-Dev G12.2-B.bundle repo` from the DEV root into an absent directory. Run the same offline test from repo. Expect 21/21, 36 families, 72 tickets and 108 visible outputs. Compare metrics against research/g2/pilot-output/metrics.json. No model setup, installer, push or production switch is required.
