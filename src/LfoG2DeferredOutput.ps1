# P105: deferred commitment of an unverified D2B candidate. Research only.
. (Join-Path $PSScriptRoot 'LfoG2Stability.ps1')
function New-LfoG2DeferredPacket {
    param([string]$Request,[string[]]$Evidence,$Decision)
    if($Decision.candidate -cne 'D2B' -or $Decision.semantic_trust -cne 'UNVERIFIED' -or $Decision.allowed_route -cne 'D3' -or $Decision.production_enabled){throw 'NOT_OBSERVE_D2B'}
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $records=@(for($i=0;$i -lt $Evidence.Count;$i++){[ordered]@{id=('e'+$i);text=$Evidence[$i]}})
    $bindings=@(foreach($b in ($Decision.bindings|Sort-Object role)){
        if($b.source_index -lt 0 -or $b.source_index -ge $Evidence.Count -or $b.source_sha256 -cne (Get-LfoG2ConstructionHash $Evidence[$b.source_index]) -or $Evidence[$b.source_index].Substring($b.start,$b.length) -cne $b.literal){throw 'SOURCE_MISMATCH'}
        [ordered]@{role=$b.role;record=('e'+$b.source_index);start=$b.start;length=$b.length;literal=$b.literal}
    })
    $outcome=Get-LfoG2DcvOutcome $Evidence $Decision
    $lines=@(foreach($key in $outcome.Keys){
        $v=$outcome[$key]
        $str=if($v -is [double]){$v.ToString('G17',[Globalization.CultureInfo]::InvariantCulture)}elseif($v -is [bool]){([string]$v).ToLowerInvariant()}else{[string]$v}
        $key+': '+$str
    })
    $data=$lines -join ([string][char]10)
    if([string]::IsNullOrWhiteSpace($data)){throw 'EMPTY_WITNESS'}
    $payload=[ordered]@{request=$Request;records=$records;candidate=[ordered]@{operation=$Decision.operation;bindings=$bindings;computed=$outcome;note='Conditional arithmetic only. Rate/mass/bound values are proportions, not percentages. Labels and applicability are unverified.'}}
    $sw.Stop()
    [pscustomobject]@{request=$Request;records=$records;payload=$payload;data=$data;data_sha256=(Get-LfoG2ConstructionHash $data);semantic_trust='UNVERIFIED';ms=$sw.Elapsed.TotalMilliseconds}
}
function Test-LfoG2DeferredDraft([string]$Draft,[bool]$Complete){
    return ($Complete -and ![string]::IsNullOrWhiteSpace($Draft) -and $Draft.Length -le 32768 -and $Draft -cnotmatch '[\x00-\x08\x0B\x0C\x0E-\x1F]')
}
function Complete-LfoG2DeferredOutput {
    param($Packet,[string]$Raw,[bool]$Complete,[ValidateSet('BASELINE','DEFERRED')][string]$Arm)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='INVALID';reason='INVALID_DRAFT';release=$false;status=$null;source=$null;quote=$null;objection=$null;reference_valid=$false;data=$null;data_sha256=$null;interpretation=$null;output=$null;semantic_trust='UNVERIFIED';production_enabled=$false;allowed_route='D3';ms=0}
    try{
        if($null -eq $Packet -or $Packet.semantic_trust -cne 'UNVERIFIED' -or $Packet.data_sha256 -cne (Get-LfoG2ConstructionHash $Packet.data)){throw 'PACKET_MISMATCH'}
        if(!(Test-LfoG2DeferredDraft $Raw $Complete)){throw 'INCOMPLETE_OR_INVALID_DRAFT'}
        $draft=$Raw
        if($Arm -ceq 'DEFERRED'){
            $p=ConvertFrom-Json -InputObject $Raw -ErrorAction Stop
            $names=@('status','source','quote','reason','interpretation')
            if($null -eq $p -or $p -isnot [pscustomobject] -or @($p.PSObject.Properties).Count -ne $names.Count){throw 'INVALID_SCHEMA'}
            foreach($k in $names){
                if($k -cnotin @($p.PSObject.Properties.Name) -or $p.PSObject.Properties[$k].Value -isnot [string]){throw 'INVALID_SCHEMA'}
            }
            if($p.status -cnotin @('ACCEPT','CHALLENGE','UNCERTAIN') -or !(Test-LfoG2DeferredDraft $p.interpretation $true) -or [string]::IsNullOrWhiteSpace($p.reason) -or $p.reason.Length -gt 1024){throw 'INVALID_REVIEW'}
            $r.status=$p.status;$r.source=$p.source;$r.quote=$p.quote;$r.objection=$p.reason
            $draft=$p.interpretation
            if($p.status -cne 'ACCEPT'){
                $src=$null
                if($p.source -ceq 'request'){$src=$Packet.request}
                else{
                    $hits=@($Packet.records|Where-Object id -ceq $p.source)
                    if($hits.Count -eq 1){$src=$hits[0].text}
                }
                if($null -eq $src -or $p.quote.Length -lt 4 -or $p.quote.Length -gt 512 -or [string]::IsNullOrWhiteSpace($p.quote) -or $src.IndexOf($p.quote,[StringComparison]::Ordinal) -lt 0){throw 'UNANCHORED_OBJECTION'}
                $r.reference_valid=$true;$r.state='INHIBITED';$r.reason='ANCHORED_MODEL_OBJECTION'
                $r.interpretation=$draft;$r.output=$draft
            }elseif($p.source -cne '' -or $p.quote -cne ''){throw 'ACCEPT_WITH_OBJECTION_FIELDS'}
        }
        if($r.state -cne 'INHIBITED'){
            $r.state='COMPOSED';$r.reason='CONDITIONAL_CPU_BLOCK';$r.release=$true
            $r.data=$Packet.data;$r.data_sha256=$Packet.data_sha256;$r.interpretation=$draft
            $nl=[string][char]10
            $r.output='Computed results (conditional on supplied records):'+$nl+$Packet.data+$nl+$nl+'Interpretation:'+$nl+$draft
        }
    }catch{
        $r.state='INVALID';$r.reason=$_.Exception.Message;$r.release=$false
        $r.data=$null;$r.data_sha256=$null;$r.interpretation=$null;$r.output=$null
    }finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
