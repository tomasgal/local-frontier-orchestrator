$script:LfoPrivacyCategories=[ordered]@{
    Authentication='Authentication secrets'
    Identifiers='Personal identifiers'
    Contact='Contact details'
    Financial='Financial identifiers'
    Names='Person names'
    Location='Addresses and location'
    Sensitive='Sensitive attributes'
    Indirect='Indirect identifiers'
}

function Get-LfoPrivacyPolicy($Settings) {
    $mode='OFF'
    if($Settings -and $Settings.ContainsKey('Privacy.Mode')){$mode=$Settings['Privacy.Mode']}
    $choices=@('OFF','LOW','MEDIUM','HIGH')
    if($mode -isnot [string] -or $mode -cnotin $choices){throw 'Invalid privacy mode.'}
    $levels=@{}
    foreach($key in $script:LfoPrivacyCategories.Keys){
        $v=if($Settings){$Settings['Privacy.'+$key]}
        if($null -eq $v -or $v -ceq 'INHERIT'){$v=$mode}
        if($v -isnot [string] -or $v -cnotin $choices){throw 'Invalid privacy category.'}
        $levels[$key]=if($mode -ceq 'OFF'){'OFF'}else{$v}
    }
    [pscustomobject]@{Mode=$mode;Levels=$levels;Active=@($levels.Values | Where-Object {$_ -ne 'OFF'}).Count}
}

function Show-LfoPrivacyStatus($Settings,[switch]$Startup) {
    if($Startup){
        Write-Host 'IMPORTANT NOTICE' -ForegroundColor Red
        Write-Host 'FRONTIER providers may receive conversation context.' -ForegroundColor Red
        Write-Host 'Codex may also access readable local files.' -ForegroundColor Red
        Write-Host 'Privacy Advisor protects delegated prompt content, not filesystem access.' -ForegroundColor Red
        Write-Host 'Use FRONTIER only in environments appropriate for external AI processing.' -ForegroundColor Red
        Write-Host ''
    }
    $policy=Get-LfoPrivacyPolicy $Settings
    if(!$policy.Active){
        Stop-LfoPrivacyWorker
        Write-Host ("Privacy Advisor {0} | No prompt protection." -f $policy.Mode) -ForegroundColor Yellow
    }else{
        Write-Host ("Privacy Advisor {0} | {1}/8 categories enabled. Best-effort local pseudonymization before FRONTIER dispatch." -f $policy.Mode,$policy.Active) -ForegroundColor Cyan
    }
    if ($Startup) { Write-Host '' }
}

function Stop-LfoPrivacyWorker {
    $worker=$script:LfoPrivacyWorker
    $script:LfoPrivacyWorker=$null
    if(!$worker){return}
    try {
        if(!$worker.HasExited){
            try {$worker.StandardInput.Close()} catch {}
            if(!$worker.WaitForExit(800)){
                & "$env:SystemRoot\System32\taskkill.exe" /PID $worker.Id /T /F 2>$null | Out-Null
                if(!$worker.WaitForExit(1000)){$worker.Kill()}
            }
        }
    } catch {} finally {$worker.Dispose()}
}

function Invoke-LfoPrivacyWorker([string]$Text,$Policy,[int]$TimeoutMs=30000) {
    $ErrorActionPreference='Stop'
    if(!$Policy.Active){return [pscustomobject]@{payload=$Text;restore=$null;count=0}}
    if($Text.Length -gt 65536){throw 'Privacy capacity exceeded.'}
    $timer=[Diagnostics.Stopwatch]::StartNew()
    if(!$script:LfoPrivacyWorker -or $script:LfoPrivacyWorker.HasExited){
        Stop-LfoPrivacyWorker
        $psi=[Diagnostics.ProcessStartInfo]::new()
        $psi.FileName=Join-Path $env:LOCALAPPDATA 'LFO-Privacy\9733\.venv\Scripts\python.exe'
        $psi.Arguments='-I -B -u "'+(Join-Path $PSScriptRoot 'privacy_worker.py')+'"'
        $psi.UseShellExecute=$false
        $psi.CreateNoWindow=$true
        $psi.RedirectStandardInput=$true
        $psi.RedirectStandardOutput=$true
        $psi.RedirectStandardError=$true
        $script:LfoPrivacyWorker=[Diagnostics.Process]::Start($psi)
        $script:LfoPrivacyWorker.BeginErrorReadLine()
    }
    $worker=$script:LfoPrivacyWorker
    $utf8=[Text.UTF8Encoding]::new($false,$true)
    $json=ConvertTo-Json @{text=$Text;levels=$Policy.Levels} -Compress -Depth 4
    $send=$worker.StandardInput.WriteLineAsync([Convert]::ToBase64String($utf8.GetBytes($json)))
    if(!$send.Wait([Math]::Max(0,($TimeoutMs-[int]$timer.ElapsedMilliseconds)))){throw 'Privacy timeout.'}
    $read=$worker.StandardOutput.ReadLineAsync()
    if(!$read.Wait([Math]::Max(0,($TimeoutMs-[int]$timer.ElapsedMilliseconds)))){throw 'Privacy timeout.'}
    $frame=$read.Result
    if(!$frame -or $frame -ceq 'ERROR'){throw 'Privacy detector unavailable.'}
    $result=$utf8.GetString([Convert]::FromBase64String($frame)) | ConvertFrom-Json
    if($result.payload -isnot [string] -or !$result.payload -or $null -eq $result.restore -or $null -eq $result.count){throw 'Privacy protocol error.'}
    return $result
}

function Restore-LfoPrivacyAnswer([string]$Answer,$Map) {
    if(!$Map){return $Answer}
    $lookup=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach($p in $Map.PSObject.Properties){$lookup.Add($p.Name,$p.Value)}
    [regex]::Replace($Answer,'\[\[[A-Z_]+_[0-9]+_[a-f0-9]{16}\]\]',[Text.RegularExpressions.MatchEvaluator]{
        param($m)
        if($lookup.ContainsKey($m.Value)){return $lookup[$m.Value]}
        return $m.Value
    })
}
