# P122A: explicitly typed D1 request, independent of all model proposals.
# G2-CALC/1 is an arithmetic request grammar, not factual source authorization.
. (Join-Path $PSScriptRoot 'LfoG2P121Runtime.ps1')

function New-LfoG2P122Construction {
    param([string]$Prompt,[string]$ScopeId,[string]$Mode)
    if($Mode -cne 'INTERVENE' -or [string]::IsNullOrWhiteSpace($ScopeId) -or $Prompt.Length -gt 256){return $null}
    $number='[+-]?[0-9]{1,9}(?:\.[0-9]{1,6})?'
    $count='[0-9]{1,9}'
    $m=[regex]::Match($Prompt,('\AG2-CALC/1 (?<op>SUM|DIFFERENCE) (?<left>'+$number+') (?<right>'+$number+')\z'))
    $roles=@('left','right');$unit='NUMBER'
    if(!$m.Success){
        $m=[regex]::Match($Prompt,('\AG2-CALC/1 (?<op>RATE_CHANGE) (?<after_hits>'+$count+') (?<after_total>'+$count+') (?<before_hits>'+$count+') (?<before_total>'+$count+')\z'))
        $roles=@('after_hits','after_total','before_hits','before_total');$unit='COUNT'
    }
    if(!$m.Success){return $null}
    $hash=Get-LfoG2ConstructionHash $Prompt
    $source=@{id='user';scope_id=$ScopeId;text=$Prompt;unit=$unit}
    $operands=@{}
    foreach($role in $roles){
        $g=$m.Groups[$role]
        $operands[$role]=@{source_id='user';sha256=$hash;start=[int]$g.Index;length=[int]$g.Length}
    }
    $contract=@{schema='g2-construction-v1';scope_id=$ScopeId;request_sha256=$hash;coverage='EXACT_OUTPUT';format='DISPLAY_EQUALITY';operator=$m.Groups['op'].Value;operands=$operands}
    # Trust is assigned by this bounded adapter, never by JSON, a model or evidence text.
    $d=Invoke-LfoG2ConstructOutput -Request $Prompt -ScopeId $ScopeId -Contract $contract -Sources @($source) -EvidenceState CONSISTENT -TrustedContract
    if($d.mode -cne 'D1' -or $d.state -cne 'CONSTRUCTED'){return $null}
    [pscustomobject]@{scope_id=$ScopeId;mode=$Mode;user_sha256=$hash;contract=$contract;decision=$d;authorization='TYPED_USER_ARITHMETIC_V1';semantic_trust='UNVERIFIED';production_enabled=$false}
}

function Complete-LfoG2P122Turn {
    param($Construction,$Row,[string]$SourceFile,[string]$Logs,[string]$StateDir)
    if(!$Construction -or $Construction.production_enabled -or $Construction.mode -cne 'INTERVENE' -or $Row.route -cne 'LOCAL' -or $Row.stage_sources_schema -ne 1 -or $Construction.scope_id -cne ('p122:'+ $Row.epoch+':'+$Row.turn_id)){throw 'P122_UNBOUND_TURN'}
    $check=New-LfoG2P122Construction ([string]$Row.user) $Construction.scope_id 'INTERVENE'
    if(!$check -or $check.user_sha256 -cne $Construction.user_sha256 -or $check.decision.output -cne $Row.assistant -or $Construction.decision.output -cne $Row.assistant){throw 'P122_CONSTRUCTION_RECHECK_FAILED'}
    $store=Register-LfoEpistemicL0Store $Logs
    $stages=@($Row.stage_sources)
    $u=@($stages|Where-Object {$_.actor -ceq 'USER' -and $_.source_field -ceq 'user'})
    $f=@($stages|Where-Object {$_.actor -ceq 'FINAL' -and $_.source_field -ceq 'assistant' -and $_.producer -ceq 'WRAPPER' -and $_.phase -ceq 'g2_p122_d1'})
    $s=@($stages|Where-Object {$_.actor -ceq 'LOCAL' -and $_.phase -ceq 'g2_p122_construct' -and $_.producer -ceq 'WRAPPER'})
    if($u.Count -ne 1 -or $f.Count -ne 1 -or $s.Count -ne 1 -or @($stages|Where-Object {$_.producer -ceq 'LOCAL'}).Count -ne 0){throw 'P122_STAGE_MISMATCH'}
    $hash=Get-LfoG2ConstructionHash ([string]$Row.assistant)
    $user=Get-LfoG2P120Source $Row $SourceFile $store $Logs $u[0].stage_id $Construction.user_sha256
    $final=Get-LfoG2P120Source $Row $SourceFile $store $Logs $f[0].stage_id $hash
    $constructed=Get-LfoG2P120Source $Row $SourceFile $store $Logs $s[0].stage_id $hash
    $post=Invoke-LfoG2PostReview -Text ([string]$Row.assistant) -ScopeId $Construction.scope_id -TrustedEnvelope
    if($post.source_sha256 -cne $hash -or $post.output_changed -or @($post.findings|Where-Object state -ceq 'CONTRADICTED').Count -gt 0){throw 'P122_POST_BINDING_FAILED'}
    $id=Get-LfoG2ConstructionHash ('p122|'+$store+'|'+$SourceFile+'|'+$Row.epoch+'|'+$Row.turn_id)
    $record=[pscustomobject][ordered]@{schema='g2-processing-live-v1';id=$id;scope_id=$Construction.scope_id;purpose='PROCESSING';status='UNVERIFIED';production_enabled=$false;active_prompt=$false;mode='INTERVENE';handoff=$null;user=$user.locator;proposal=$null;final=$final.locator;construction_source=$constructed.locator;authorization=$Construction.authorization;contract=$check.contract;construction=$Construction.decision;planned_route='D1';effective_g2_route='D1';delivered_route='LOCAL';semantic_trust='UNVERIFIED';post=$post;observation_ids=@();npu=@{state='NOT_CONFIGURED';calls=0}}
    $db=Open-LfoG2ProcessingStore (Join-Path $StateDir 'g2-processing.db')
    try{
        $h=Save-LfoG2P121Record $db $record @()
        $read=Read-LfoG2ProcessingRecord $db $id $Construction.scope_id
        if($read.sha256 -cne $h){throw 'P122_SQLITE_READBACK_MISMATCH'}
        [pscustomobject]@{id=$id;sha256=$h;status='STORED'}
    }finally{Close-LfoSqliteDatabase $db}
}
