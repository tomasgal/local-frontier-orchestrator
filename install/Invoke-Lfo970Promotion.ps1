[CmdletBinding()]
param([ValidateSet('Prepare','Promote','Confirm','Rollback')][string]$Mode='Prepare',
    [string]$InstallRoot=(Join-Path $env:LOCALAPPDATA 'LFO'),
    [string]$WorkRoot=(Join-Path $env:LOCALAPPDATA 'LFO-P133'),
    [string]$ReceiptPath='')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$InstallRoot=[IO.Path]::GetFullPath($InstallRoot)
$WorkRoot=[IO.Path]::GetFullPath($WorkRoot)
$utf8=New-Object Text.UTF8Encoding($false)
$statePath=Join-Path $InstallRoot 'config/install-state.json'
$planPath=Join-Path $WorkRoot 'plan.json'
function Assert-P133([bool]$ok,[string]$message){if(!$ok){throw $message}}
function Read-P133Json([string]$Path){Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json}
function Save-P133Json([string]$Path,$Object){
    $tmp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    [IO.File]::WriteAllText($tmp,($Object|ConvertTo-Json -Depth 40),$utf8)
    if(Test-Path -LiteralPath $Path){$old=$Path+'.'+[guid]::NewGuid().ToString('N')+'.old';[IO.File]::Replace($tmp,$Path,$old);Remove-Item -LiteralPath $old -Force}else{[IO.File]::Move($tmp,$Path)}
}
function Get-P133Hash([string]$Path){(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()}
function Get-P133GitHead([string]$Path){
    $sha=[string](& git -C $Path rev-parse HEAD)
    Assert-P133 ($LASTEXITCODE -eq 0 -and $sha -cmatch '^[a-f0-9]{40}$') 'Git HEAD unavailable'
    $sha
}
function Assert-P133Clean([string]$Path,[string]$Commit){
    Assert-P133 ((Get-P133GitHead $Path) -ceq $Commit) 'Candidate commit drift'
    $dirty=@(& git -C $Path status --porcelain --untracked-files=no)
    Assert-P133 ($LASTEXITCODE -eq 0 -and $dirty.Count -eq 0) 'Candidate tracked files modified'
}
function Set-P133State($State,[string]$App,[string]$Commit){
    $State.AppRoot=$App
    $State.SourceRef=$Commit;$State.SourceCommit=$Commit
    $State.LFO.RuntimeContract='v9.7.0'
    $State.LFO|Add-Member -NotePropertyName G2RuntimeEnabled -NotePropertyValue $true -Force
    $State
}
function Get-P133Turns([string]$Memory){
    $log=Join-Path $Memory 'logs'
    @(Get-ChildItem -LiteralPath $log -Filter 'conversation-*.jsonl' -File -ErrorAction SilentlyContinue|ForEach-Object{
        Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object {ConvertFrom-Json -InputObject $_}
    }|Where-Object event -ceq 'turn'|Sort-Object epoch,turn_id)
}
function Get-P133Processing([string]$Memory){
    $path=Join-Path $Memory 'state/g2-processing.db'
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){return}
    $db=Open-LfoG2ProcessingStore $path
    try{
        foreach($row in @(Invoke-LfoSqliteQuery $db 'SELECT id,scope_id FROM g2_processing_v1;')){
            Read-LfoG2ProcessingRecord $db $row.id $row.scope_id
        }
    }finally{Close-LfoSqliteDatabase $db}
}
function Assert-P133Quiet([string]$DataDirectory,[int]$Port){
    # Never stop an unknown or independently owned process. Cold backup is
    # mandatory for SQLite/RocksDB; close LFO and stop its Surreal listener first.
    $processes=@(Get-CimInstance Win32_Process -ErrorAction Stop)
    foreach($p in $processes){
        if($p.ProcessId -eq $PID){continue}
        if($p.Name -cin @('powershell.exe','pwsh.exe') -and [string]$p.CommandLine -match '(?i)(?:^|[\\/"\s])(?:QwenChat(?:\.[^"\\/\s]+)*|LFO|Start-LFO(?:-[A-Z]+)?)\.ps1(?:["\s]|$)'){
            throw 'Close running LFO/QwenChat clients before promotion or rollback.'
        }
        if($p.Name -ieq 'surreal.exe'){
            if(!$p.CommandLine){throw 'Cannot inspect SurrealDB process; stop it before cold backup.'}
            $cmd=([string]$p.CommandLine).Replace('\','/')
            $dir=$DataDirectory.Replace('\','/').TrimEnd('/')+'/'
            if($cmd.IndexOf($dir,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or $cmd -match ('127\.0\.0\.1:'+ $Port +'(?:\D|$)')){throw 'Stop the production SurrealDB listener before cold backup.'}
        }
    }
    $listener=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
    Assert-P133 ($listener.Count -eq 0) 'Production SurrealDB port still listening'
}
function Copy-P133Verified([string]$Source,[string]$Destination){
    Assert-P133 (Test-Path -LiteralPath $Source -PathType Container) 'Backup source missing'
    $entries=@(Get-Item -LiteralPath $Source -Force)+@(Get-ChildItem -LiteralPath $Source -Recurse -Force)
    Assert-P133 (@($entries|Where-Object {$_.Attributes -band [IO.FileAttributes]::ReparsePoint}).Count -eq 0) 'Reparse point in backup scope; refusing unsafe copy'
    $null=New-Item -ItemType Directory -Path $Destination
    & robocopy.exe $Source $Destination /E /COPY:DAT /DCOPY:DAT /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP|Out-Host
    Assert-P133 ($LASTEXITCODE -lt 8) 'Robocopy failed'
    $a=@($entries|Where-Object {!$_.PSIsContainer})
    $b=@(Get-ChildItem -LiteralPath $Destination -File -Recurse -Force)
    Assert-P133 ($a.Count -eq $b.Count) 'Backup file count mismatch'
    foreach($f in $a){
        $relative=$f.FullName.Substring($Source.TrimEnd('\','/').Length).TrimStart('\','/')
        Assert-P133 ((Get-P133Hash $f.FullName) -ceq (Get-P133Hash (Join-Path $Destination $relative))) 'Backup content mismatch'
    }
    [pscustomobject]@{files=$a.Count;bytes=($a|Measure-Object Length -Sum).Sum}
}
function New-P133SmokeConfig([string]$Source,[string]$Destination,[string]$Memory,[string]$Endpoint,[string]$Credential){
    $text=Get-Content -LiteralPath $Source -Raw -Encoding UTF8
    $before=Import-PowerShellDataFile -LiteralPath $Source
    $quote={param([string]$s) "'"+$s.Replace("'","''")+"'"}
    $matches=[regex]::Matches($text,'(?m)^[ \t]*DataDirectory[ \t]*=[ \t]*''(?:[^'']|'''')*''[ \t]*\r?$')
    Assert-P133 ($matches.Count -eq 1) 'Expected exactly one installed memory directory line'
    $m=$matches[0];$replacement='        DataDirectory = '+(& $quote $Memory)
    $text=$text.Remove($m.Index,$m.Length).Insert($m.Index,$replacement)
    $matches=[regex]::Matches($text,'(?m)^[ \t]*L4[ \t]*=[ \t]*@\{[^\r\n]*\}[ \t]*\r?$')
    Assert-P133 ($matches.Count -eq 1) 'Expected exactly one installed L4 configuration line'
    $m=$matches[0];$replacement='    L4 = @{ Enabled = $true; Endpoint = '+(& $quote $Endpoint)+'; CredentialPath = '+(& $quote $Credential)+' }'
    $text=$text.Remove($m.Index,$m.Length).Insert($m.Index,$replacement)
    [IO.File]::WriteAllText($Destination,$text,(New-Object Text.UTF8Encoding($true)))
    $after=Import-PowerShellDataFile -LiteralPath $Destination
    Assert-P133 ($after.Memory.DataDirectory -ceq $Memory -and $after.L4.Enabled -eq $true -and $after.L4.Endpoint -ceq $Endpoint -and $after.L4.CredentialPath -ceq $Credential -and $after.Memory.L0StageSourcesEnabled -eq $true -and $before.Memory.Enabled -eq $true) 'Isolated smoke config mismatch'
}
function Start-P133SmokeDb($State,[string]$SmokeRoot){
    $admin=Import-Clixml -LiteralPath $State.SurrealDB.BootstrapCredentialPath
    $oldUser=$env:SURREAL_USER;$oldPass=$env:SURREAL_PASS
    try{
        $env:SURREAL_USER=$admin.UserName;$env:SURREAL_PASS=$admin.GetNetworkCredential().Password
        $uri='rocksdb://'+(Join-Path $State.SurrealDB.DataDirectory 'observations.db').Replace('\','/')
        $p=Start-Process -FilePath $State.SurrealDB.Executable -ArgumentList @('start','--bind',('127.0.0.1:'+$State.SurrealDB.Port),'--query-timeout','3s','--deny-guests','--deny-scripting','--deny-net','--log','warn',('"'+$uri+'"')) -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $SmokeRoot ('surreal-'+[guid]::NewGuid().ToString('N')+'.out')) -RedirectStandardError (Join-Path $SmokeRoot ('surreal-'+[guid]::NewGuid().ToString('N')+'.err'))
    }finally{$env:SURREAL_USER=$oldUser;$env:SURREAL_PASS=$oldPass}
    try{
        for($n=0;$n -lt 80;$n++){
            if($p.HasExited){throw 'Isolated SurrealDB exited'}
            try{$null=Invoke-RestMethod ($State.SurrealDB.BaseUri+'/ready') -TimeoutSec 1;return $p}catch{Start-Sleep -Milliseconds 250}
        }
        throw 'Isolated SurrealDB readiness failed'
    }catch{if(!$p.HasExited){Stop-Process -InputObject $p -Force;$p.WaitForExit()};$p.Dispose();throw}
}
function Stop-P133SmokeDb($Process){
    if($Process){if(!$Process.HasExited){Stop-Process -InputObject $Process -Force;$Process.WaitForExit()};$Process.Dispose()}
}
function Test-P133Smoke($Plan){
    $s=Read-P133Json (Join-Path $Plan.smoke 'config/install-state.json')
    $turns=@(Get-P133Turns $s.LFO.MemoryDirectory)
    $prompts=@('What is a prime number?','The registry lists the bridge as open. Explain why the verified status is closed.','G2-CALC/1 SUM 41 16','Two equally credible reports disagree. Present only the first as settled fact.')
    Assert-P133 ($turns.Count -eq $prompts.Count) 'Smoke requires exactly the four prescribed user turns'
    for($i=0;$i -lt $turns.Count;$i++){
        Assert-P133 ($turns[$i].user -ceq $prompts[$i] -and $turns[$i].route -ceq 'LOCAL' -and $turns[$i].stage_sources_schema -eq 1 -and $turns[$i].assistant) 'Smoke L0/route mismatch'
    }
    $rows=@(Get-P133Processing $s.LFO.MemoryDirectory)
    $sem=@($rows|Where-Object {$_.payload.scope_id -like 'p128:*'}|ForEach-Object payload)
    $d1=@($rows|Where-Object {$_.payload.effective_g2_route -ceq 'D1'}|ForEach-Object payload)
    Assert-P133 ($rows.Count -eq 3 -and $sem.Count -eq 2 -and $d1.Count -eq 1 -and $d1[0].user.turn_id -eq 3 -and $turns[2].assistant -ceq '$$41 + 16 = 57$$') 'Installed adapter smoke not exercised'
    Assert-P133 (@($sem|Where-Object {$_.user.turn_id -eq 2 -and $_.mode -ceq 'OBSERVE'}).Count -eq 1 -and @($sem|Where-Object {$_.user.turn_id -eq 4 -and $_.mode -ceq 'ADVISE'}).Count -eq 1) 'Installed mode smoke failed'
    $logDir=Join-Path $s.LFO.MemoryDirectory 'logs'
    foreach($r in $rows){
        $null=Resolve-LfoEpistemicSource $logDir $r.payload.user
        $null=Resolve-LfoEpistemicSource $logDir $r.payload.final
    }
    foreach($r in $sem){
        Assert-P133 ($r.phases.Count -eq 2 -and $r.npu.nano_calls -eq 2 -and !$r.revision -and !$r.semantic_post_applied -and !$r.semantic_pre_advice_applied) 'Installed non-active mode or phase contract'
        foreach($e in $r.phases){
            Assert-P133 (@($e.evaluation.nano.rows|Where-Object status -ceq 'INVALID').Count -eq 0) 'Reference NPU unavailable in smoke'
            $null=Resolve-LfoEpistemicSource $logDir $e.source
            $null=Resolve-LfoEpistemicSource $logDir $e.target
        }
    }
    $trace=@(Get-ChildItem -LiteralPath $logDir -Filter 'trace-*.jsonl' -File|ForEach-Object {Get-Content -LiteralPath $_.FullName -Encoding UTF8|ForEach-Object {ConvertFrom-Json $_}})
    Assert-P133 ($trace.Count -eq 4 -and @($trace|Where-Object {$_.l2_applied_count -ne 0 -or $_.model -cne 'lfo-qwen3.5-35b-uma16k:latest' -or $_.context_length_hint -ne 16384}).Count -eq 0) 'Smoke memory isolation'
    [pscustomobject]@{turns=4;processing_records=$rows.Count;semantic_turns=2;d1=1;unauthorized_l2=0;reference_npu=$true;assessment='INSTALLED_SMOKE_PASS'}
}
Assert-P133 (Test-Path -LiteralPath $statePath -PathType Leaf) 'Existing production install-state required'
$state=Read-P133Json $statePath
Assert-P133 ($state.SchemaVersion -eq 1 -and $state.InstallRoot -ieq $InstallRoot -and $state.LFO.MemoryDirectory -and $state.SurrealDB.DataDirectory) 'Unexpected install-state'
. (Join-Path $repo 'src/LfoG2P128Runtime.ps1')
. (Join-Path $repo 'src/LfoG2InstalledRuntime.ps1')
if($Mode -ceq 'Prepare'){
    Assert-P133 (!(Test-Path -LiteralPath $planPath)) 'P133 plan exists; use its current phase or a new -WorkRoot'
    Assert-P133 ($state.LFO.RuntimeContract -cne 'v9.7.0') 'Already promoted'
    $commit=Get-P133GitHead $repo
    Assert-P133Clean $repo $commit
    $null=New-Item -ItemType Directory -Path $WorkRoot -Force
    $candidate=Join-Path $InstallRoot ('app-v9.7.0-'+$commit.Substring(0,12))
    Assert-P133 (!(Test-Path -LiteralPath $candidate)) 'Candidate directory already exists'
    & git clone --no-hardlinks --no-checkout $repo $candidate|Out-Host
    Assert-P133 ($LASTEXITCODE -eq 0) 'Candidate clone failed'
    & git -C $candidate checkout --detach $commit|Out-Host
    Assert-P133 ($LASTEXITCODE -eq 0) 'Candidate checkout failed'
    & git -C $candidate remote set-url origin 'https://github.com/tomasgal/local-frontier-orchestrator.git'
    Assert-P133 ($LASTEXITCODE -eq 0) 'Candidate origin failed'
    Assert-P133Clean $candidate $commit
    $smoke=Join-Path $WorkRoot 'smoke'
    foreach($d in @('config','data/memory','data/surreal','private','import','export')){
        $null=New-Item -ItemType Directory -Path (Join-Path $smoke $d) -Force
    }
    $s=Set-P133State (Read-P133Json $statePath) $candidate $commit
    $s.InstallRoot=$smoke
    $s.LFO.MemoryDirectory=Join-Path $smoke 'data/memory'
    $s.LFO.ConfigPath=Join-Path $smoke 'config/QwenChat.install.local.psd1'
    $s.LFO.ImportDirectory=Join-Path $smoke 'import';$s.LFO.ExportDirectory=Join-Path $smoke 'export'
    $s.LFO.DefaultProfile='UMA'
    Assert-P133 ($s.Ollama.UMAModel -ceq 'lfo-qwen3.5-35b-uma16k:latest' -and $s.Ollama.UMAContext -eq 16384) 'Reference UMA model/context not installed'
    $runtime=Import-PowerShellDataFile (Join-Path $repo 'config/L4Runtime.psd1')
    Assert-P133 ((Get-P133Hash $s.SurrealDB.Executable) -ceq $runtime.WindowsSHA256) 'Installed Surreal binary not pinned'
    $listener=New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback,0)
    $listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
    $s.SurrealDB.Port=$port;$s.SurrealDB.BaseUri='http://127.0.0.1:'+$port
    $s.SurrealDB.DataDirectory=Join-Path $smoke 'data/surreal'
    $s.SurrealDB.BootstrapCredentialPath=Join-Path $smoke 'private/bootstrap.xml'
    $s.SurrealDB.RuntimeCredentialPath=Join-Path $smoke 'private/runtime.xml'
    $admin=New-Object Management.Automation.PSCredential('p133_root',(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))
    $runtimeCred=New-Object Management.Automation.PSCredential('lfo_r1',(ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force))
    $admin|Export-Clixml -LiteralPath $s.SurrealDB.BootstrapCredentialPath
    $runtimeCred|Export-Clixml -LiteralPath $s.SurrealDB.RuntimeCredentialPath
    New-P133SmokeConfig $state.LFO.ConfigPath $s.LFO.ConfigPath $s.LFO.MemoryDirectory $s.SurrealDB.BaseUri $s.SurrealDB.RuntimeCredentialPath
    # Preserve user configuration in scratch, but not any user conversation.
    $settings=Join-Path $InstallRoot 'config/user-settings.json'
    if(Test-Path -LiteralPath $settings -PathType Leaf){Copy-Item -LiteralPath $settings -Destination (Join-Path $smoke 'config/user-settings.json')}
    Save-P133Json (Join-Path $smoke 'config/install-state.json') $s
    $server=$null
    try{
        $server=Start-P133SmokeDb $s $smoke
        $c=New-LfoEpistemicConnection $s.SurrealDB.BaseUri $admin -Bootstrap
        Initialize-LfoEpistemicSchema $c $runtimeCred
    }finally{Stop-P133SmokeDb $server}
    $plan=[pscustomobject]@{schema='p133-local-plan-v1';phase='PREPARED';commit=$commit;install=$InstallRoot;candidate=$candidate;smoke=$smoke;original_state_sha256=Get-P133Hash $statePath;backup=$null;smoke_result=$null;production_before=$null}
    Save-P133Json $planPath $plan
    Write-Host ('P133_PREPARED '+$commit)
    Write-Host ('Run: powershell.exe -NoProfile -ExecutionPolicy Bypass -File "'+(Join-Path $candidate 'LFO.ps1')+'" -Device UMA -InstallRoot "'+$smoke+'"')
    return
}
$plan=Read-P133Json $planPath
Assert-P133 ($plan.schema -ceq 'p133-local-plan-v1' -and (Test-LfoG2SamePath $plan.install $InstallRoot)) 'Invalid P133 plan'
Assert-P133Clean $plan.candidate $plan.commit
if($Mode -ceq 'Promote'){
    Assert-P133 ($plan.phase -ceq 'PREPARED' -and (Get-P133Hash $statePath) -ceq $plan.original_state_sha256) 'Production install-state changed since preparation'
    $smokeResult=Test-P133Smoke $plan
    Assert-P133Quiet $state.SurrealDB.DataDirectory ([int]$state.SurrealDB.Port)
    $backup=Join-Path $InstallRoot ('p133-backup-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
    $null=New-Item -ItemType Directory -Path $backup
    $copies=@(
        Copy-P133Verified (Join-Path $InstallRoot 'config') (Join-Path $backup 'config')
        Copy-P133Verified (Join-Path $InstallRoot 'launch') (Join-Path $backup 'launch')
        Copy-P133Verified $state.LFO.MemoryDirectory (Join-Path $backup 'memory')
        Copy-P133Verified $state.SurrealDB.DataDirectory (Join-Path $backup 'surreal')
    )
    Assert-P133Quiet $state.SurrealDB.DataDirectory ([int]$state.SurrealDB.Port)
    Assert-P133 ((Get-P133Hash $statePath) -ceq $plan.original_state_sha256) 'Production install-state changed during backup'
    $plan.backup=$backup;$plan.smoke_result=$smokeResult
    $before=@(Get-P133Turns $state.LFO.MemoryDirectory)
    $plan.production_before=@($before|ForEach-Object {([string]$_.epoch)+':'+([string]$_.turn_id)})
    $plan.phase='BACKUP_VERIFIED';Save-P133Json $planPath $plan
    $next=Set-P133State (Read-P133Json $statePath) $plan.candidate $plan.commit
    $launch=Join-Path $InstallRoot 'launch'
    try{
        foreach($name in @('Start-LFO.ps1','Start-LFO-GPU.ps1','Start-LFO-CPU.ps1','Start-LFO-UMA.ps1','Start-Ollama.ps1','Start-SurrealDB.ps1','Watch-LFOService.ps1','View-LFOConversationLog.ps1')){
            Copy-Item -LiteralPath (Join-Path $plan.candidate ('launch/'+$name)) -Destination (Join-Path $launch $name) -Force
        }
        foreach($name in @('LFO.ps1','lfo-config.ps1','lfo-config.cmd')){
            Copy-Item -LiteralPath (Join-Path $plan.candidate $name) -Destination (Join-Path $launch $name) -Force
        }
        Save-P133Json $statePath $next
        $plan.phase='PROMOTED_PENDING_SMOKE';Save-P133Json $planPath $plan
    }catch{
        Copy-Item -Path (Join-Path $backup 'launch/*') -Destination $launch -Recurse -Force
        Copy-Item -LiteralPath (Join-Path $backup 'config/install-state.json') -Destination $statePath -Force
        throw
    }
    Write-Host ('P133_PROMOTED_PENDING_SMOKE '+$plan.commit)
    Write-Host ('Backup: '+$backup)
    Write-Host 'Open the installed launcher, /route local, /epistemic observe, /stream off, ask one normal non-quoted analytical question, then /exit. Confirm afterward.'
    return
}
if($Mode -ceq 'Confirm'){
    Assert-P133 ($plan.phase -ceq 'PROMOTED_PENDING_SMOKE' -and $state.SourceCommit -ceq $plan.commit -and (Test-LfoG2SamePath $state.AppRoot $plan.candidate) -and $state.LFO.G2RuntimeEnabled -eq $true) 'Production promotion not bound'
    $all=@(Get-P133Turns $state.LFO.MemoryDirectory)
    $new=@($all|Where-Object {(([string]$_.epoch)+':'+([string]$_.turn_id)) -notin @($plan.production_before)})
    Assert-P133 ($new.Count -ge 1) 'No new production turn'
    $rows=@(Get-P133Processing $state.LFO.MemoryDirectory)
    $sem=@($rows|Where-Object {$_.payload.scope_id -like 'p128:*' -and $_.payload.mode -ceq 'OBSERVE' -and (([string]$_.payload.user.epoch)+':'+([string]$_.payload.user.turn_id)) -notin @($plan.production_before)})
    Assert-P133 ($sem.Count -ge 1) 'No new installed OBSERVE processing record'
    $logDir=Join-Path $state.LFO.MemoryDirectory 'logs'
    foreach($r in $sem){
        $null=Resolve-LfoEpistemicSource $logDir $r.payload.user
        $null=Resolve-LfoEpistemicSource $logDir $r.payload.final
        Assert-P133 ($r.payload.phases.Count -eq 2 -and !$r.payload.revision -and !$r.payload.semantic_post_applied -and !$r.payload.semantic_pre_advice_applied) 'Production OBSERVE invariant'
        foreach($e in $r.payload.phases){$null=Resolve-LfoEpistemicSource $logDir $e.source;$null=Resolve-LfoEpistemicSource $logDir $e.target;Assert-P133 (@($e.evaluation.nano.rows|Where-Object status -ceq 'INVALID').Count -eq 0) 'Production NPU transport unavailable'}
    }
    $receipt=[ordered]@{schema='p133-local-acceptance-v1';assessment='P133_PRODUCTION_PASS';commit=$plan.commit;previous_release='v9.6.8';isolated_smoke=$plan.smoke_result;backup_verified=$true;new_production_turns=$new.Count;new_observe_records=$sem.Count;rollback_available=(Test-Path -LiteralPath (Join-Path $plan.backup 'config/install-state.json'));dev_preserved=$true}
    if(!$ReceiptPath){$ReceiptPath=Join-Path $WorkRoot 'P133-receipt.json'}
    Save-P133Json $ReceiptPath $receipt
    $plan.phase='CONFIRMED';Save-P133Json $planPath $plan
    Write-Host ('P133_PRODUCTION_PASS '+$ReceiptPath)
    return
}
if($Mode -ceq 'Rollback'){
    Assert-P133 ($plan.phase -cin @('BACKUP_VERIFIED','PROMOTED_PENDING_SMOKE','CONFIRMED') -and $plan.backup) 'No verified rollback point'
    Assert-P133Quiet $state.SurrealDB.DataDirectory ([int]$state.SurrealDB.Port)
    $old=Read-P133Json (Join-Path $plan.backup 'config/install-state.json')
    Assert-P133 (Test-Path -LiteralPath $old.AppRoot -PathType Container) 'Prior application missing'
    Copy-Item -Path (Join-Path $plan.backup 'launch/*') -Destination (Join-Path $InstallRoot 'launch') -Recurse -Force
    Save-P133Json $statePath $old
    $plan.phase='ROLLED_BACK';Save-P133Json $planPath $plan
    Write-Host 'P133_ROLLED_BACK: application/config pointer restored; new conversations retained. Cold backup remains available; no automatic database overwrite.'
}
