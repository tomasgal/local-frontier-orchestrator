# P92 D2b: trusted wrapper owns data; model owns prose.
. (Join-Path $PSScriptRoot 'LfoG2Slots.ps1')
function Complete-LfoG2SplitOutput {
    [CmdletBinding()]
    param([string]$Request,[string]$ScopeId,$Plan,[string]$Draft,[bool]$Complete)
    $sw=[Diagnostics.Stopwatch]::StartNew()
    $r=[ordered]@{state='REJECTED';reason='NO_PLAN';data=$null;data_sha256=$null;interpretation=$null;output=$null;slot_count=0;semantic_status='NOT_EVALUATED';ms=0}
    try {
        # Plan is trusted in-process output of New-LfoG2SlotPlan, not model output.
        if($null -eq $Plan -or $Plan.state -cne 'READY' -or $Plan.mode -cne 'D2'){throw 'NO_PLAN'}
        if($ScopeId -cne $Plan.scope_id -or (Get-LfoG2ConstructionHash $Request) -cne $Plan.request_sha256){throw 'REQUEST_MISMATCH'}
        if(@($Plan.slots).Count -lt 1 -or @($Plan.slots).Count -gt 24){throw 'INVALID_PLAN'}
        if(!$Complete -or [string]::IsNullOrWhiteSpace($Draft) -or $Draft.Length -gt 32768){throw 'INCOMPLETE_DRAFT'}
        if($Draft -match '[\x00-\x08\x0B\x0C\x0E-\x1F]'){throw 'INVALID_DRAFT_CONTROL'}
        $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $lines=@(foreach($slot in $Plan.slots){
            if($slot.id -isnot [string] -or !$ids.Add($slot.id) -or $slot.rendered -isnot [string] -or [string]::IsNullOrWhiteSpace($slot.rendered) -or $slot.rendered -match '[\r\n]'){throw 'INVALID_PLAN'}
            $slot.rendered
        })
        $nl=[string][char]10
        $data=$lines -join $nl
        # Separate fields are authoritative; combined text is presentation only.
        $output='Computed results (conditional on supplied records):'+$nl+$data+$nl+$nl+'Interpretation:'+$nl+$Draft
        $r.data=$data;$r.data_sha256=Get-LfoG2ConstructionHash $data
        $r.interpretation=$Draft;$r.output=$output;$r.slot_count=$lines.Count
        $r.state='COMPOSED';$r.reason='SEPARATE_CPU_BLOCK';$r.semantic_status='REVIEW_REQUIRED'
    }catch{$r.reason=$_.Exception.Message}finally{$sw.Stop();$r.ms=$sw.Elapsed.TotalMilliseconds}
    [pscustomobject]$r
}
