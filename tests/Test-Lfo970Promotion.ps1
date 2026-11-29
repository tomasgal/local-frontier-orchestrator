$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$utf8=New-Object Text.UTF8Encoding($false)
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'install/Invoke-Lfo970Promotion.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Promotion script parse failed'}
foreach($n in @('Assert-P133','Read-P133Json','Save-P133Json','Get-P133Hash','Set-P133State','Copy-P133Verified','New-P133SmokeConfig')){
    $fn=@($ast.FindAll({param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -ceq $n},$true))
    if($fn.Count -ne 1){throw ('Missing helper '+$n)}
    . ([scriptblock]::Create($fn[0].Extent.Text))
}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('p133-contract-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $tmp
try{
    $file=Join-Path $tmp 'state.json'
    Save-P133Json $file @{value=1}
    Save-P133Json $file @{value=2}
    Assert-P133 ((Read-P133Json $file).value -eq 2) 'Atomic JSON replace failed'
    $source=Join-Path $tmp 'src';$null=New-Item -ItemType Directory -Path $source
    [IO.File]::WriteAllText((Join-Path $source 'a.txt'),'fixture',$utf8)
    $v=Copy-P133Verified $source (Join-Path $tmp 'backup')
    Assert-P133 ($v.files -eq 1 -and $v.bytes -eq 7) 'Verified copy fixture'
    $config=Join-Path $tmp 'smoke.psd1'
    $memory=Join-Path $tmp "memory's"
    $cred=Join-Path $tmp 'runtime.xml'
    New-P133SmokeConfig (Join-Path $root 'config/QwenChat.config.psd1') $config $memory 'http://127.0.0.1:32123' $cred
    $parsed=Import-PowerShellDataFile -LiteralPath $config
    Assert-P133 ($parsed.Memory.DataDirectory -ceq $memory -and $parsed.L4.CredentialPath -ceq $cred) 'Smoke config escaping'
    $state=[pscustomobject]@{SourceRef='v9.6.8';SourceCommit='old';AppRoot='old';LFO=[pscustomobject]@{RuntimeContract='v9.6.8';MemoryDirectory='preserve';ConfigPath='preserve'}}
    $next=Set-P133State $state 'new' ('a'*40)
    Assert-P133 ($next.LFO.RuntimeContract -ceq 'v9.7.0' -and $next.AppRoot -ceq 'new' -and $next.LFO.G2RuntimeEnabled -eq $true -and $next.LFO.MemoryDirectory -ceq 'preserve' -and $next.LFO.ConfigPath -ceq 'preserve') 'Promotion must preserve data/config pointers'
    Write-Host 'P133 migration helper contracts PASS'
}finally{Remove-Item -LiteralPath $tmp -Recurse -Force}

# Robocopy success is 0..7, not necessarily zero. All backup checks passed.
$global:LASTEXITCODE=0
