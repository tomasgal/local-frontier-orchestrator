. "$PSScriptRoot/LfoModelControl.ps1"
. "$PSScriptRoot/LfoContextBudget.ps1"
. "$PSScriptRoot/LfoRecovery.ps1"
Add-Type -AssemblyName System.Net.Http

# A checkpoint belongs to a single immutable job, validator revision and model.
function Invoke-LfoBatchJob {
    param([Parameter(Mandatory)][string]$Json,
          [Parameter(Mandatory)][string]$ResultPath,
          [Parameter(Mandatory)][scriptblock]$Validate,
          [Parameter(Mandatory)][ValidatePattern('^[a-f0-9]{64}$')][string]$Digest,
          [ValidateSet('Frozen','Transport','Adaptive')]$Profile='Frozen',
          [ValidateRange(0,65536)][int]$Ceiling=0,
          [ValidateRange(1,600)][int]$Seconds=600,
          [Threading.CancellationToken]$Cancel=[Threading.CancellationToken]::None)
    Set-StrictMode -Off
    $ErrorActionPreference='Stop'
    Assert-LfoModelRequest $Json
    $packet=$Json|ConvertFrom-Json
    $options=$packet.options
    if($options.num_predict -isnot [int] -and $options.num_predict -isnot [long]){throw 'Invalid output limit'}
    if($packet.stream -isnot [bool] -or $packet.stream -or $packet.tools -or $packet.model -match 'cloud|://' -or
       $options.num_predict -lt 1 -or $options.num_predict -gt 65536){throw 'Invalid local batch request'}
    if($Profile -eq 'Adaptive' -and ($null -eq $options.temperature -or $options.temperature -ne 0 -or $options.seed -ne 42)){
        throw 'Adaptive requires temperature 0 and seed 42'
    }
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$key=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$Digest|$Profile|$Ceiling|$Validate|$Json"))).Replace('-','')}
    finally{$sha.Dispose()}
    $path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ResultPath)
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $lock=[IO.File]::Open($path+'.lock','OpenOrCreate','ReadWrite','None')
    $client=$null
    try{
        $Cancel.ThrowIfCancellationRequested()
        if([IO.File]::Exists($path)){
            $saved=[IO.File]::ReadAllText($path)|ConvertFrom-Json
            if($saved.key -cne $key -or $saved.status -cne 'COMPLETE' -or
                (Get-LfoFailure $saved.response 200 '' '') -ne 'OK' -or $saved.response.model -cne $packet.model){throw 'Checkpoint mismatch'}
            $valid=& $Validate $saved.response
            if($valid -isnot [bool] -or !$valid){throw 'Checkpoint validation'}
            return $saved
        }
        $handler=[Net.Http.HttpClientHandler]::new()
        $handler.AllowAutoRedirect=$false
        $handler.UseProxy=$false
        $client=[Net.Http.HttpClient]::new($handler)
        $client.BaseAddress='http://127.0.0.1:11434/api/'
        $client.Timeout=[Threading.Timeout]::InfiniteTimeSpan
        $history=[Collections.ArrayList]::new()
        $send={
            param($payload,$ms,$token)
            Send-LfoBatchRequest $payload $ms $token $client $packet $Digest $Profile $state
        }
        $state=@{context=0}
        $answer=Invoke-LfoRecovery -Json $Json -Phase batch -Send $send -Seconds $Seconds -Profile $Profile -Observed $state -Ceiling $Ceiling -Digest $Digest -JobKey $key -Cancel $Cancel -History $history
        $valid=& $Validate $answer
        if($valid -isnot [bool] -or !$valid){throw 'HOLD VALIDATION'}
        $result=[pscustomobject]@{key=$key;status='COMPLETE';attempts=$history;response=$answer}
        $temp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
        try{
            [IO.File]::WriteAllText($temp,($result|ConvertTo-Json -Depth 24 -Compress))
            $Cancel.ThrowIfCancellationRequested()
            [IO.File]::Move($temp,$path)
        }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
        return $result
    }finally{
        if($client){$client.Dispose()}
        $lock.Dispose()
    }
}

function Send-LfoBatchRequest {
    param($payload,$ms,$token,$client,$packet,$Digest,$Profile,$state)
    $source=[Threading.CancellationTokenSource]::CreateLinkedTokenSource($token,[Threading.CancellationToken]::None)
    $source.CancelAfter($ms)
    $content=$http=$null
    try{
        $tags=$client.GetAsync('tags',$source.Token).GetAwaiter().GetResult()
        try{
            $models=($tags.Content.ReadAsStringAsync().GetAwaiter().GetResult()|ConvertFrom-Json).models
            if(!($models|Where-Object {$_.name -ceq $packet.model -and $_.digest -ceq $Digest -and !$_.remote_host})){throw 'MODEL_IDENTITY'}
        }finally{$tags.Dispose()}
        $content=[Net.Http.StringContent]::new($payload,[Text.Encoding]::UTF8,'application/json')
        $http=$client.PostAsync('chat',$content,$source.Token).GetAwaiter().GetResult()
        $body=$http.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        if([int]$http.StatusCode -ne 200){
            $failure=[Exception]::new('Ollama HTTP failure')
            $failure.Data['http']=[int]$http.StatusCode
            $failure.Data['body']=$body
            throw $failure
        }
        $answer=$body|ConvertFrom-Json
        if(($answer.done_reason -in 'length','max_tokens' -or $answer.finish_reason -in 'length','max_tokens') -and $Profile -eq 'Adaptive'){
            $state.context=0
            try{
            $psReply=$client.GetAsync('ps',$source.Token).GetAwaiter().GetResult()
            try{
                $loaded=($psReply.Content.ReadAsStringAsync().GetAwaiter().GetResult()|ConvertFrom-Json).models
                $state.context=[int]($loaded|Where-Object {$_.name -ceq $packet.model -and $_.digest -ceq $Digest}).context_length
            }finally{$psReply.Dispose()}
            }catch{$token.ThrowIfCancellationRequested();$state.context=0}
        }
        return $answer
    }finally{
        if($http){$http.Dispose()}
        if($content){$content.Dispose()}
        $source.Dispose()
    }
}
