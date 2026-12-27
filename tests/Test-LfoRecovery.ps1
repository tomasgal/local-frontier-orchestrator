param([switch]$Focused)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/src/LfoBatch.ps1"
$work=Join-Path ([IO.Path]::GetTempPath()) ('lfo-recovery-'+[guid]::NewGuid())
$null=[IO.Directory]::CreateDirectory($work)
$oldLocal=$env:LOCALAPPDATA
function Check-Recovery($ok,$label){if(!$ok){throw "Failed $label"}}
function Send-LfoBatchRequest($payload,$ms,$token,$client,$packet,$Digest,$Profile,$state){
    $request=$payload|ConvertFrom-Json
    $sent.Add($request)
    $state.context=$capacity
    $action=$queue.Dequeue()
    $response=[pscustomobject]@{model='fixture';message=@{content='accepted'};done=$true;done_reason='stop';prompt_eval_count=50;eval_count=$request.options.num_predict}
    switch($action){
        'ok'{return $response}
        'bad'{$response.message.content='bad';return $response}
        'identity'{$response.model='other';return $response}
        'incomplete'{$response.done=$false;return $response}
        'length'{$response.done_reason='length';return $response}
        'loop'{$response.done_reason='length';$response.message.content='abc '*20;return $response}
        'cancel'{$cts.Cancel();return $response}
        'timeout'{throw [TimeoutException]::new()}
        'reset'{throw [Net.Sockets.SocketException]::new(10054)}
    }
    $err=[Exception]::new('HTTP')
    $err.Data['http']=500
    $err.Data['body']='{"error":"server busy"}'
    switch($action){
        'repeat'{$err.Data['body']='{"error":"prediction aborted, token repeat limit reached"}'}
        'integrity'{$err.Data['body']='{"error":"digest mismatch"}'}
        'auth'{$err.Data['body']='{"error":"Authorization: synthetic-secret"}'}
        default{$err.Data['http']=[int]$action}
    }
    throw $err
}
function Test-Job($sequence,$expected,$count,$mode='Adaptive',$capacity=4096){
    $queue=[Collections.Generic.Queue[string]]::new()
    foreach($item in $sequence.Split(',')){$queue.Enqueue($item)}
    $sent=[Collections.Generic.List[object]]::new()
    $cts=[Threading.CancellationTokenSource]::new()
    $path=Join-Path $work ([guid]::NewGuid().ToString()+'.json')
    $argsJob=@{Json=$json;Digest=('a'*64);Profile=$mode;ResultPath=$path;Cancel=$cts.Token;Ceiling=128;Validate={param($v) $v.message.content -ceq 'accepted'}}
    try{
        $failure=''
        try{$result=Invoke-LfoBatchJob @argsJob}catch{$failure=$_.Exception.Message}
        Check-Recovery ($sent.Count -eq $count) "$sequence attempts $($sent.Count) $failure"
        if($expected -eq 'OK'){
            Check-Recovery (!$failure -and $result.status -eq 'COMPLETE') "$sequence $failure"
            $hash=(Get-FileHash $path).Hash
            $resume=Invoke-LfoBatchJob @argsJob
            Check-Recovery ($resume.key -eq $result.key -and $hash -eq (Get-FileHash $path).Hash -and $sent.Count -eq $count) 'resume'
            if($sequence -eq 'repeat,repeat,ok'){
                Check-Recovery (($sent.options.seed -join ',') -eq '42,43,44' -and $sent[2].options.temperature -eq 0.4) 'adaptive'
            }
            if($sequence -eq 'length,ok'){
                Check-Recovery ($sent[1].options.num_predict -eq 128 -and $sent[1].options.seed -eq 42 -and $result.attempts[0].decision -eq 'OUTPUT_BUDGET') 'length'
            }
            foreach($req in $sent){Check-Recovery ($req.model -ceq 'fixture' -and $req.messages[0].content -ceq 'prompt') 'immutable request'}
        }else{
            Check-Recovery ($failure -match $expected -and !(Test-Path $path)) "$sequence expected $expected got $failure"
        }
    }finally{$cts.Dispose()}
}
try{
    $env:LOCALAPPDATA=$work
    $json='{"model":"fixture","messages":[{"role":"user","content":"prompt"}],"options":{"num_ctx":4096,"num_predict":64,"temperature":0,"seed":42},"stream":false}'
    foreach($code in 408,429,500,502,503,504,'timeout','reset'){Test-Job "$code,ok" OK 2 Transport}
    foreach($code in 400,401,403,404,'integrity','auth'){Test-Job "$code" REJECTED 1}
    Test-Job 'repeat,repeat,ok' OK 3
    Test-Job 'repeat,repeat,repeat' REPEAT 3
    Test-Job 'repeat' REPEAT 1 Frozen
    Test-Job 'repeat' REPEAT 1 Transport
    Test-Job 'length' LENGTH_LIMIT 1 Frozen
    Test-Job 'length,ok' OK 2
    Test-Job 'length,length' LENGTH_LIMIT 2
    Test-Job 'loop' LENGTH_LIMIT 1
    Test-Job 'length' LENGTH_LIMIT 1 Adaptive 150
    Test-Job 'length' LENGTH_LIMIT 1 Adaptive 0
    Test-Job 'repeat,length,repeat' REPEAT 3
    Test-Job '503,503,503' TRANSIENT 3
    Test-Job 'repeat,bad' VALIDATION 2
    Test-Job 'identity' IDENTITY 1
    Test-Job 'incomplete' INCOMPLETE 1
    Test-Job 'cancel' 'cancel|zrušen' 1
    $events=foreach($file in Get-ChildItem "$work/LFO-Recovery/incidents" -Filter '*.incident'){
        $bytes=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($file.FullName),$null,'CurrentUser')
        [Text.Encoding]::UTF8.GetString($bytes)
    }
    Check-Recovery (($events -match 'token repeat limit').Count -and !($events -match 'synthetic-secret|prompt"') -and ($events -match '"partial":\{').Count) 'private diagnostic'
    1..42|ForEach-Object{
        $file=New-Item -ItemType File -Path (Join-Path $work ('ollama-20260101-0000{0:00}.stderr.log' -f $_))
        $file.LastWriteTimeUtc=[datetime]::UtcNow.AddDays(-2)
    }
    & "$root/launch/Limit-OllamaLogs.ps1" $work
    Check-Recovery (@(Get-ChildItem $work -Filter '*.log').Count -eq 40) 'rotation'
    $normal={ [pscustomobject]@{done=$true;done_reason='stop';message=@{content='ok'}} }
    $base=(Measure-Command {1..100|ForEach-Object{$null=& $normal}}).TotalMilliseconds
    $elapsed=(Measure-Command {1..100|ForEach-Object{$null=Invoke-LfoRecovery $json local_generation $normal}}).TotalMilliseconds
    "PASS recovery. Mean synthetic normal-path delta $([math]::Round(($elapsed-$base)/100,3)) ms"
    if(!$Focused){
        foreach($suite in 'ContextBudget','ModelControl','Configuration','G12Replay','L0StageSources'){
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot/Test-Lfo$suite.ps1" > "$work/$suite.txt"
            if($LASTEXITCODE){throw "Failed $suite in $work"}
            "PASS $suite"
        }
    }
}finally{$env:LOCALAPPDATA=$oldLocal}
