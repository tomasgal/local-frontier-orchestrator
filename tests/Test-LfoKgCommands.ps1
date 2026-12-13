# No live services, model or private inputs required.
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/LfoProjectContext.ps1')
$registry=New-LfoKnowledgeRegistry
$never={throw 'KG command must not execute a provider callback.'}
$ops=@{FIND_RELATIONS=@{ValidateArguments={param($a) $true};Execute=$never;EvidenceRole='MODEL_CLAIM';PlanDescription='fixture claim'}
    GET_EVIDENCE=@{ValidateArguments={param($a) $true};Execute=$never;EvidenceRole='SOURCE_EVIDENCE';PlanDescription='fixture source'}}
Register-LfoKnowledgeProvider $registry 'first' @{alpha=@('shishuo');beta=@('shishuo')} $never $ops
Register-LfoKnowledgeProvider $registry 'ikhwan-provider' @{alpha=@('ikhwan');beta=@('restricted')} $never $ops
Register-LfoKnowledgeProvider $registry 'second' @{alpha=@('other')} $never $ops
$project=[pscustomobject]@{Id='alpha';Policy='EVIDENCE_ONLY';Provider=$null;Corpus=$null}
function Check-Kg([bool]$ok,[string]$label){if(!$ok){throw $label}}
$r=Invoke-LfoKgCommand $registry $null '/kg use shishuo'
Check-Kg ($r.Status -ceq 'PROJECT_REQUIRED') 'Unbound session can activate.'
$r=Invoke-LfoKgCommand $registry $project '/kg list'
Check-Kg ($r.Status -ceq 'LIST' -and $r.Entries.Count -eq 3 -and @($r.Entries | Where-Object {$_.Corpus -ceq 'restricted'}).Count -eq 0) 'Catalog leaks foreign project.'
$r=Invoke-LfoKgCommand $registry $project '/kg use shishuo'
Check-Kg ($r.Status -ceq 'ACTIVE' -and $project.Provider -ceq 'first' -and $project.Corpus -ceq 'shishuo' -and ($r.Entries[0].Operations -join ',') -ceq 'GET_EVIDENCE') 'Activation or policy filter failed.'
$r=Invoke-LfoKgCommand $registry $project '/kg use ikhwan'
Check-Kg ($r.Status -ceq 'ACTIVE' -and $project.Provider -ceq 'ikhwan-provider' -and $project.Corpus -ceq 'ikhwan' -and $project.Id -ceq 'alpha') 'Cross-provider selection failed.'
$r=Invoke-LfoKgCommand $registry $project '/kg use restricted'
Check-Kg ($r.Status -ceq 'NOT_REGISTERED' -and $project.Corpus -ceq 'ikhwan') 'Unauthorized activation changed state.'
$r=Invoke-LfoKgCommand $registry $project '/kg use shishuo'
Check-Kg ($r.Status -ceq 'ACTIVE' -and $project.Corpus -ceq 'shishuo') 'Switch back failed.'
$r=Invoke-LfoKgCommand $registry $project '/kg status'
Check-Kg ($r.Status -ceq 'ACTIVE' -and $r.Entries[0].Corpus -ceq 'shishuo') 'Status mismatch.'
$r=Invoke-LfoKgCommand $registry $project '/kg off'
Check-Kg ($r.Status -ceq 'OFF' -and !$project.Provider -and !$project.Corpus -and $project.Id -ceq 'alpha' -and $project.Policy -ceq 'EVIDENCE_ONLY') 'Off changed project scope.'
$r=Invoke-LfoKgCommand $registry $project '/kg status'
Check-Kg ($r.Status -ceq 'OFF') 'Off status mismatch.'
$r=Invoke-LfoKgCommand $registry $project '/kg use other'
Check-Kg ($r.Status -ceq 'ACTIVE' -and $project.Provider -ceq 'second') 'Other provider not selectable.'
Register-LfoKnowledgeProvider $registry 'third' @{alpha=@('shishuo')} $never $ops
$r=Invoke-LfoKgCommand $registry $project '/kg use shishuo'
Check-Kg ($r.Status -ceq 'AMBIGUOUS' -and $project.Provider -ceq 'second') 'Ambiguous binding selected.'
$r=Invoke-LfoKgCommand $registry $project '/kg use ../alpha'
Check-Kg ($r.Status -ceq 'INVALID_COMMAND' -and $project.Corpus -ceq 'other') 'Malformed command mutated binding.'
Write-Host 'PASS: KG catalog, activation, policy, off, ambiguity and project isolation'
