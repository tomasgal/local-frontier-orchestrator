# Windows PowerShell. Synthetic decoy link, no conversation history or private data.
param([switch]$Live,[string]$Model='lfo-qwen3.5-35b-uma16k:latest')
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/LfoProjectContext.ps1')
$record=@{role='SOURCE_EVIDENCE';text='Aristotle. Related term Aristotelian. External links: Wikidata: Aristotle.'
    attribution='KKM kiwix #1 search snippet';provenance=@{provider='kkm';corpus='kkm';locator='Aristotle';source_id='edition-01';revision='3'}}
$messages=@(@{role='system';content='Answer from the current evidence.'},
    @{role='user';content='Return just the source identifier, locator and publication title. Use unknown for missing fields.'})
$evidence=@{Items=@($record);Policy='SCOPED';Status='OK'}
$inputMessages=@(Add-LfoProjectEvidenceMessages $messages $evidence $null)
if($inputMessages[0].content -notmatch 'Never infer a source' -or
   $inputMessages[0].content -notmatch 'unspecified model or variant' -or
   $inputMessages[1].content -notmatch 'Wikidata' -or $inputMessages[1].content -notmatch 'edition-01'){throw 'Grounding boundary lost'}
if($Live){
    $body=@{model=$Model;messages=$inputMessages;think=$false;stream=$false;options=@{temperature=0;num_predict=128}}
    $r=Invoke-RestMethod -Uri 'http://127.0.0.1:11434/api/chat' -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 10 -Compress) -TimeoutSec 300
    $answer=$r.message.content
    if(!$r.done -or $r.model -cne $Model -or $answer -match 'Wikidata' -or $answer -notmatch 'edition-01' -or
        $answer -notmatch 'Aristotle' -or $answer -notmatch 'unknown'){throw 'Source attribution regression'}
    Write-Output 'PASS live source, locator and missing publication title'
}
Write-Output 'PASS quoted link and grounding instruction'
