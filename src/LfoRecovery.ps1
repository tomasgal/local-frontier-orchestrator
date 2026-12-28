# Windows PowerShell 5.1. Adaptive sampling remains batch-only. Interactive recovery requires explicit authorization.
function Get-LfoFailure($Response,[int]$Status,[string]$Detail,[string]$Network) {
    if(($Status -ge 400 -and $Status -lt 500 -and $Status -notin 408,429) -or $Detail -match 'auth|integrity|digest|invalid|not found|permission|configuration|checksum'){return 'REJECTED'}
    if($Status -in 200,500 -and $Detail -match '^\s*(prediction aborted,\s*)?token repeat limit reached\s*$'){return 'REPEAT'}
    if($Status -in 408,429,502,503,504 -or ($Status -eq 500 -and (!$Detail -or $Detail -match 'busy|temporar|timeout|internal server error|unavailable')) -or
       (!$Status -and $Network -in 'Timeout','ConnectionClosed','ReceiveFailure','ConnectFailure','ConnectionReset')){return 'TRANSIENT'}
    if($Status -ne 200 -or $Detail -or $Response.error){return 'REJECTED'}
    if($Response.done_reason -in 'length','max_tokens' -or $Response.finish_reason -in 'length','max_tokens'){return 'LENGTH_LIMIT'}
    if($Response.done -isnot [bool] -or !$Response.done -or $Response.done_reason -cne 'stop' -or !$Response.message){return 'INCOMPLETE'}
    return 'OK'
}

function Save-LfoIncident($Record,$Partial,[string]$Directory) {
    # Never persist headers, request text, or arbitrary server error strings.
    Add-Type -AssemblyName System.Security
    $null=[IO.Directory]::CreateDirectory($Directory)
    $files=@(Get-ChildItem -LiteralPath $Directory -Filter '*.incident' -File | Sort-Object LastWriteTimeUtc -Descending)
    foreach($file in $files | Select-Object -Skip 99){[IO.File]::Delete($file.FullName)}
    $payload=@{event=$Record;partial=$Partial}|ConvertTo-Json -Compress -Depth 12
    $encrypted=[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($payload),$null,'CurrentUser')
    [IO.File]::WriteAllBytes((Join-Path $Directory ([guid]::NewGuid().ToString('N')+'.incident')),$encrypted)
}

function Invoke-LfoRecovery {
    param([string]$Json,[string]$Phase,[scriptblock]$Send,[int]$Seconds=600,
          [ValidateSet('Frozen','Transport','Adaptive')]$Profile='Frozen',
          $Observed=@{context=0},[int]$Ceiling=0,[string]$Digest,[string]$JobKey,
          [Threading.CancellationToken]$Cancel=[Threading.CancellationToken]::None,
          $History=[Collections.ArrayList]::new(),
          $Directory=(Join-Path $env:LOCALAPPDATA 'LFO-Recovery\incidents'),$ThinkingRecovery=$null,[switch]$PlannerRetry,[ValidateRange(0,90)][int]$StartupSeconds=0)
    Set-StrictMode -Off
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $req=ConvertFrom-Json -InputObject $Json -ErrorAction Stop
    $opt=$req.options
    $step=0
    $grown=$false
    $batch=$Phase -ceq 'batch'
    $resilient=$ThinkingRecovery -and !$batch -and $Phase -cin 'local_generation','frontier_synthesis' -and $req.think -eq $true
    $adaptive=$batch -and $Profile -eq 'Adaptive'
    $planner=$PlannerRetry -and $Phase -ceq 'knowledge_planning' -and $Seconds -ge 4
    $id=[guid]::NewGuid().ToString('N')
    for($i=1;$i -le 3;$i++){
        $Cancel.ThrowIfCancellationRequested()
        $remaining=$Seconds*1000-[int]$timer.ElapsedMilliseconds
        if($remaining -le 0){throw 'HOLD DEADLINE'}
        $entry=[ordered]@{operation=$id;job=$JobKey;phase=$Phase;attempt=$i;utc=[datetime]::UtcNow.ToString('o')
            model=$req.model;digest=$Digest;temperature=$opt.temperature;seed=$opt.seed;num_predict=$opt.num_predict}
        $original=$raw=$detail=$network=$r=$null
        $status=0
        try{
            if ($resilient -or $planner) {
                $entry.thinking=$req.think
                $loadMs=if ($planner) { [Math]::Min($remaining,$StartupSeconds*1000) } else { 0 }
                $attemptMs=if ($i -eq 1) { $loadMs+[int][Math]::Floor(($remaining-$loadMs)*0.75) } else { $remaining }
                if ($attemptMs -lt 1000) { throw [TimeoutException]::new('Attempt deadline') }
                $r=& $Send $Json $attemptMs $Cancel
            } else { $r=& $Send $Json $remaining $Cancel }
            $status=200
            $detail=[string]$r.error
        }catch{
            $original=$_
            $ex=$_.Exception.GetBaseException()
            if (($resilient -or $planner) -and $ex -is [OperationCanceledException]) { throw }
            $Cancel.ThrowIfCancellationRequested()
            if($ex -is [Net.WebException]){
                $network=[string]$ex.Status
                if($ex.Response){
                    $status=[int]$ex.Response.StatusCode
                    try{
                        $reader=[IO.StreamReader]::new($ex.Response.GetResponseStream())
                        try{$raw=$reader.ReadToEnd()}finally{$reader.Dispose()}
                    }finally{$ex.Response.Dispose()}
                }
            }elseif($ex -is [Net.Sockets.SocketException]){$network=[string]$ex.SocketErrorCode}
            elseif($ex -is [TimeoutException] -or $ex -is [OperationCanceledException]){$network='Timeout'}
            elseif($_.Exception.Data.Contains('http')){
                $status=[int]$_.Exception.Data['http']
                $raw=$_.Exception.Data['body']
            }else{throw}
            if(!$raw){$raw=$_.ErrorDetails.Message}
            $detail=$raw
            if($raw){try{$parsed=$raw|ConvertFrom-Json -ErrorAction Stop;if($parsed.error){$detail=$parsed.error}}catch{}}
        }
        $kind=Get-LfoFailure $r $status $detail $network
        if ($resilient -and $r.model -and $r.model -cne $req.model) { $kind='IDENTITY' }
        if ($resilient -and $kind -eq 'OK') {
            if ($timer.ElapsedMilliseconds -ge $Seconds*1000) { $kind='DEADLINE' }
            elseif ($ThinkingRecovery.Validate -and !(& $ThinkingRecovery.Validate $r)) { $kind='INCOMPLETE' }
        }
        if($batch -and $r -and (!$r.error -or $r.model) -and $r.model -cne $req.model){$kind='IDENTITY'}
        $entry.status=$status
        $entry.network=$network
        $entry.finish=$r.done_reason
        $entry.actualModel=$r.model
        $entry.evalCount=$r.eval_count
        if (!$batch -and $kind -ceq 'LENGTH_LIMIT') {
            $entry.prompt_eval_count=$r.prompt_eval_count
            $entry.eval_count=$r.eval_count
            $entry.prompt_eval_duration=$r.prompt_eval_duration
            $entry.eval_duration=$r.eval_duration
        }
        $entry.elapsedMs=$timer.ElapsedMilliseconds
        if($batch -and $timer.ElapsedMilliseconds -ge $Seconds*1000){$kind='DEADLINE'}
        $entry.failure=$kind
        $entry.decision='HOLD'
        if($raw -cmatch '^\s*\{\s*"error"\s*:\s*"(prediction aborted, token repeat limit reached|internal server error|server busy)"\s*\}\s*$'){$entry.body=$raw}
        $null=$History.Add($entry)
        $Cancel.ThrowIfCancellationRequested()
        if($kind -eq 'OK'){$entry.decision='VALIDATE';return $r}
        if ($resilient -and $i -eq 1 -and !$ThinkingRecovery.Used -and
            $kind -in 'TRANSIENT','INCOMPLETE','LENGTH_LIMIT','REPEAT' -and
            $ThinkingRecovery.Reserve -gt 0 -and $timer.ElapsedMilliseconds+1000 -lt $Seconds*1000) {
            $ThinkingRecovery.Used=$true
            $entry.decision='THINKING_OFF'
            $req.think=$false
            $opt.num_predict=[int]$ThinkingRecovery.Reserve
            Write-Host "[Thinking Recovery: $kind; retry Thinking OFF; effective=$($opt.num_predict)]" -ForegroundColor Yellow
        }
        if ($planner -and $i -eq 1 -and $kind -eq 'TRANSIENT' -and $Seconds*1000-$timer.ElapsedMilliseconds -ge 1250) {
            $entry.decision='BACKOFF'
        }
        if($i -lt 3 -and $batch -and $Profile -ne 'Frozen'){
            if($kind -eq 'TRANSIENT'){$entry.decision='BACKOFF'}
            if($adaptive -and $kind -eq 'REPEAT'){
                $step++
                $opt.temperature=0.2*$step
                $opt.seed=42+$step
                $entry.decision='SAMPLING'
            }
            if($adaptive -and $kind -eq 'LENGTH_LIMIT' -and !$grown -and $Observed.context -gt 0){
                $next=[Math]::Min([int]$Ceiling,2*[int]$opt.num_predict)
                $cap=New-LfoContextCapacity $opt.num_ctx $Observed.context
                $budget=Measure-LfoContextBudget $req.messages $req.format ($next+128) $cap
                $tail=([string]$r.message.thinking+[string]$r.message.content).Trim()
                if($tail.Length -gt 1024){$tail=$tail.Substring($tail.Length-1024)}
                if($next -gt $opt.num_predict -and $budget.Fits -and $r.prompt_eval_count -gt 0 -and
                    ($r.prompt_eval_count+$next+128) -le $cap.Tokens -and $r.eval_count -eq $opt.num_predict -and
                    $tail -and $tail -notmatch '(?s)(.{1,128})\1{4,}\s*$'){
                    $opt.num_predict=$next
                    $grown=$true
                    $entry.decision='OUTPUT_BUDGET'
                }
            }
        }
        $partial=if($kind -eq 'LENGTH_LIMIT'){$r.message}else{$null}
        Save-LfoIncident $entry $partial $Directory
        if(!$batch -and $original -and !$status -and $entry.decision -eq 'HOLD'){throw $original}
        if($entry.decision -eq 'HOLD'){throw "HOLD $kind"}
        if($entry.decision -eq 'BACKOFF'){
            $delay=[Math]::Min(250*$i,[int][Math]::Max(0,($Seconds*1000-$timer.ElapsedMilliseconds)))
            if($Cancel.WaitHandle.WaitOne($delay)){$Cancel.ThrowIfCancellationRequested()}
        }else{$Json=$req|ConvertTo-Json -Depth 20 -Compress}
    }
}