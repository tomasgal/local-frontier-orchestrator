# Explicit opt-in only. All LFO profiles use the same local CPU detector.
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$root=Join-Path $env:LOCALAPPDATA 'LFO-Privacy\9733'
$stage=$root+'.'+[guid]::NewGuid().ToString('N')
$revision='091984b5fbce4c161abc4776ed0f4e3206e1b374'
$base="https://huggingface.co/bardsai/eu-pii-anonimization-multilang-v3/resolve/$revision"
if(Test-Path -LiteralPath $root){throw 'Privacy runtime already present. Close LFO and move it aside before reinstalling.'}
$null=New-Item -ItemType Directory -Path "$stage\model\onnx" -Force
try {
    & py.exe -3.12 -I -m venv "$stage\.venv"
    if($LASTEXITCODE){throw 'Requires Windows x64 Python 3.12 with venv and py.exe.'}
    $python="$stage\.venv\Scripts\python.exe"
    & $python -I -m pip --isolated install --disable-pip-version-check --only-binary=:all: --require-hashes --no-deps -r "$PSScriptRoot\privacy-win312.lock"
    if($LASTEXITCODE){throw 'Privacy wheel installation failed.'}
    & $python -I -m pip check
    if($LASTEXITCODE){throw 'Privacy dependency check failed.'}
    $pins=Get-Content "$PSScriptRoot\..\src\privacy-model.json" -Raw | ConvertFrom-Json
    foreach($pin in $pins.PSObject.Properties){
        $name=$pin.Name
        $file=if($name -eq 'pii_detector.py'){"$stage\$name"}else{"$stage\model\$name"}
        Invoke-WebRequest -UseBasicParsing "$base/$name" -OutFile $file -TimeoutSec 600
        if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ine $pin.Value){throw "Privacy checksum failed for $name"}
    }
    [IO.Directory]::Move($stage,$root)
} finally {
    if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}
}
