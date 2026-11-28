# Research-only D2: typed, source-bound, role-bearing slots in neural prose.
. (Join-Path $PSScriptRoot 'LfoG2ConstructOutput.ps1')
. (Join-Path $PSScriptRoot 'LfoG2DeterministicWitness.ps1')

function New-LfoG2SlotPlan {
    [CmdletBinding()]
    param([string]$Request,[string]$ScopeId,$Contract,$Case,
        [ValidateSet('UNKNOWN','CONSISTENT','CONFLICT')][string]$EvidenceState='UNKNOWN',
        [switch]$TrustedContract)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='ABSTAIN';mode='D3';reason='NO_CONTRACT';scope_id=$ScopeId;request_sha256=$null;slots=@();witness=$null;ms=0}
    try {
        if($null -eq $Contract){throw 'NO_CONTRACT'}
        if(!$TrustedContract){throw 'UNTRUSTED_CONTRACT'}
        if(!(Test-LfoG2ConstructionFields $Contract @('schema','scope_id','request_sha256','coverage','modality','operation','sources','slots'))){throw 'INVALID_CONTRACT'}
        if($Contract.schema -cne 'g2-slots-v1' -or $Contract.coverage -cne 'MIXED_OUTPUT' -or $Contract.modality -cne 'ASSERTIVE'){throw 'UNSUPPORTED_CONTRACT'}
        if([string]::IsNullOrWhiteSpace($ScopeId) -or [string]::IsNullOrWhiteSpace($Request) -or $Request.Length -gt 65536 -or $Contract.scope_id -cne $ScopeId -or $Contract.request_sha256 -cne (Get-LfoG2ConstructionHash $Request)){throw 'REQUEST_MISMATCH'}
        if($EvidenceState -cne 'CONSISTENT'){throw 'EVIDENCE_UNRESOLVED'}
        if($null -eq $Case.witness -or $Contract.operation -cne $Case.witness.operation){throw 'OPERATION_MISMATCH'}
        if(@($Case.segments).Count -lt 1 -or @($Case.segments).Count -gt 64 -or @($Contract.sources).Count -ne @($Case.segments).Count){throw 'INVALID_SOURCE_SET'}
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach($s in $Case.segments){
            if($s.id -isnot [string] -or !$seen.Add($s.id) -or $s.role -cne 'EVIDENCE' -or $s.text -isnot [string] -or $s.text.Length -gt 4096){throw 'INVALID_SOURCE_SET'}
            $b=@($Contract.sources|Where-Object {$_.id -ceq $s.id})
            if($b.Count -ne 1 -or !(Test-LfoG2ConstructionFields $b[0] @('id','sha256','unit'))){throw 'INVALID_SOURCE_SET'}
            if($s.unit -isnot [string] -or $s.unit -cne $b[0].unit){throw 'UNIT_MISMATCH'}
            if($b[0].sha256 -cne (Get-LfoG2ConstructionHash $s.text)){throw 'SOURCE_CHANGED'}
        }
        foreach($i in $Case.witness.inputs){
            $src=@($Case.segments|Where-Object {$_.id -ceq $i.source_id})
            if($src.Count -ne 1 -or $i.unit -isnot [string] -or $i.unit -cne $src[0].unit){throw 'UNIT_MISMATCH'}
        }
        $w=Invoke-LfoG2DeterministicWitness $Case -TrustedBinding
        if($w.state -cne 'COMPUTED'){throw 'WITNESS_FAILED'}
        if(@($Contract.slots).Count -lt 1 -or @($Contract.slots).Count -gt 24){throw 'INVALID_SLOTS'}
        $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $labels=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $slots=@(foreach($d in $Contract.slots){
            if(!(Test-LfoG2ConstructionFields $d @('id','label','format','decimals')) -or $d.id -isnot [string] -or $d.id -cnotmatch '\A[a-z][a-z0-9_]{0,47}\z' -or !$ids.Add($d.id) -or $d.label -isnot [string] -or $d.label -cnotmatch '\A[\p{L}][\p{L} ()/-]{0,100}\z' -or !$labels.Add($d.label) -or $d.decimals -isnot [int] -or $d.decimals -lt 0 -or $d.decimals -gt 6){throw 'INVALID_SLOT'}
            if($d.id -cnotin @($w.results.Keys)){throw 'UNBOUND_SLOT'}
            $value=$w.results[$d.id]
            if($value -isnot [double] -and $value -isnot [decimal] -and $value -isnot [int] -and $value -isnot [long]){throw 'UNSUPPORTED_SLOT_VALUE'}
            $number=[decimal]$value
            $suffix=switch -CaseSensitive ($d.format){
                'NUMBER' {''}
                'POINTS' {' points'}
                'PERCENT' {$number*=100;'%'}
                'COST_PER_CASE' {' per completion'}
                default {throw 'UNSUPPORTED_SLOT_FORMAT'}
            }
            $number=[decimal]::Round($number,$d.decimals,[MidpointRounding]::AwayFromZero)
            $fmt=if($d.decimals -eq 0){'0'}else{'0.'+('#'*$d.decimals)}
            $rendered=$d.label+': '+$number.ToString($fmt,[Globalization.CultureInfo]::InvariantCulture)+$suffix
            [pscustomobject]@{id=$d.id;marker=('[[G2:'+$d.id+']]');label=$d.label;format=$d.format;decimals=$d.decimals;raw_value=$value;rendered=$rendered}
        })
        $r.slots=$slots
        $r.witness=$w
        $r.request_sha256=$Contract.request_sha256
        $r.state='READY';$r.mode='D2';$r.reason='BOUND_SLOTS'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}

function Complete-LfoG2Slots {
    [CmdletBinding()]
    param([string]$Request,[string]$ScopeId,$Plan,[string]$Draft,[bool]$Complete)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='REJECTED';reason='NO_PLAN';output=$null;slot_count=0;ms=0}
    try{
        if($null -eq $Plan -or $Plan.state -cne 'READY' -or $Plan.mode -cne 'D2'){throw 'NO_PLAN'}
        if($ScopeId -cne $Plan.scope_id -or (Get-LfoG2ConstructionHash $Request) -cne $Plan.request_sha256){throw 'REQUEST_MISMATCH'}
        if(!$Complete -or [string]::IsNullOrWhiteSpace($Draft) -or $Draft.Length -gt 32768){throw 'INCOMPLETE_DRAFT'}
        # Exact markers on separate lines: neither interpolation into model-authored
        # labels nor general search-and-replace. Reject all uncontrolled marker syntax.
        $rx=[regex]::new('(?m)^[ \t]*\[\[G2:([a-z][a-z0-9_]{0,47})\]\][ \t]*(?=\r?$)')
        $matches=$rx.Matches($Draft)
        $prose=$rx.Replace($Draft,'')
        if($prose -match '\[\[|\]\]|G2:'){throw 'MALFORMED_MARKER'}
        # Deliberately restrictive research protocol; does not detect spelled-out numbers.
        if($prose -match '\p{N}'){throw 'UNBOUND_NUMERIC_LITERAL'}
        if([string]::IsNullOrWhiteSpace($prose)){throw 'MISSING_PROSE'}
        $dict=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        foreach($s in $Plan.slots){$dict.Add($s.id,$s.rendered)}
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $builder=[Text.StringBuilder]::new()
        $offset=0
        foreach($m in $matches){
            $id=$m.Groups[1].Value
            if(!$dict.ContainsKey($id)){throw 'UNKNOWN_SLOT'}
            if(!$seen.Add($id)){throw 'DUPLICATE_SLOT'}
            $null=$builder.Append($Draft.Substring($offset,$m.Index-$offset))
            $null=$builder.Append($dict[$id])
            $offset=$m.Index+$m.Length
        }
        if($seen.Count -ne $dict.Count){throw 'MISSING_SLOT'}
        $null=$builder.Append($Draft.Substring($offset))
        $out=$builder.ToString()
        # Verify exact role-bearing rendered lines after substitution.
        $lines=@($out -split '\r?\n')
        foreach($s in $Plan.slots){if(@($lines|Where-Object {$_ -ceq $s.rendered}).Count -ne 1){throw 'RENDER_VERIFICATION_FAILED'}}
        $r.output=$out;$r.slot_count=$seen.Count;$r.state='COMPOSED';$r.reason='EXACT_SLOT_SUBSTITUTION'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
