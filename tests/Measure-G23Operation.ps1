# Synthetic renderer ablation only. No live retrieval, memory or external model.
param([Parameter(Mandatory)][string]$Model,[Parameter(Mandatory)][string]$OutFile,
    [ValidateRange(1,5)][int]$Repeats=2,[switch]$Thinking,[switch]$Cpu)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../src/LfoProjectContext.ps1"
$api='http://127.0.0.1:11434/api'
if ($Model -cnotin (Invoke-RestMethod "$api/tags" -TimeoutSec 5).models.name){'HOLD model absent';exit 2}
if (Test-Path -LiteralPath $OutFile){'HOLD choose a new results file';exit 2}
function Ref($name,$field,$id){
    New-LfoEvidenceRecord SOURCE_EVIDENCE $field fixture "book$id" ($name+'#p'+$id+':0') 1 -Origin 2 -Provider kkm -Corpus kkm -Scope kkm/wikipedia -Modality REPORTED
}
$first=Ref Alpha 'Height: 200 m' 1
$second=Ref Alpha 'Height: 300 m' 2
$third=Ref Beta 'Height: 1 km' 3
$question='What is the height of Alpha?'
$cases=[ordered]@{
    FACT=@{q=$question;r=@($first)}
    CONFLICT=@{q=$question;r=@($first,$second)}
    MISSING=@{q='What is the mass of Alpha?';r=@($first)}
    MULTI=@{q='Absolute difference in height of Alpha and Beta?';r=@($first,$third)}
    AMBIGUOUS=@{q='How high is it?';r=@($first,$third)}
}
$rows=@()
foreach ($seed in 1..$Repeats){
    foreach ($case in $cases.Keys){
        $c=$cases[$case]
        $base=@(@{role='system';content='Answer directly. Respect uncertainty and scope. No live verification.'},@{role='user';content=$c.q})
        $arms=if ($seed%2){'REFERENCE','SELECTIVE'}else{'SELECTIVE','REFERENCE'}
        $last=$null
        foreach ($arm in $arms){
            $ev=@{Items=$c.r;Status='OK';CompactRead=$true;Query=$(if($arm -eq 'SELECTIVE'){$c.q})}
            $messages=@(Add-LfoProjectEvidenceMessages $base $ev $null)
            $prompt=ConvertTo-Json $messages -Depth 6 -Compress
            if ($prompt -ceq $last){continue}
            $last=$prompt
            $options=@{seed=$seed;num_ctx=4096;num_predict=1024;temperature=0.2}
            if($Cpu){$options.num_gpu=0}
            $body=@{model=$Model;stream=$false;think=[bool]$Thinking;messages=$messages;options=$options
                format=@{type='object';properties=@{answer=@{type='string'}};required=@('answer');additionalProperties=$false}}|ConvertTo-Json -Depth 10 -Compress
            $clock=[Diagnostics.Stopwatch]::StartNew()
            $response=Invoke-RestMethod "$api/chat" -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json' -TimeoutSec 180
            $clock.Stop()
            $answer=$null
            if ($response.done_reason -ceq 'stop'){try{$answer=($response.message.content|ConvertFrom-Json).answer}catch{}}
            $resident=(Invoke-RestMethod "$api/ps" -TimeoutSec 5).models|Where-Object name -eq $Model
            $rows+=[ordered]@{task=$case;seed=$seed;arm=$arm;thinking=[bool]$Thinking;model=$Model;finish=$response.done_reason
                context=$resident.context_length;vram_bytes=$resident.size_vram;input=$response.prompt_eval_count;output=$response.eval_count
                prefill_ns=$response.prompt_eval_duration;decode_ns=$response.eval_duration;seconds=$clock.Elapsed.TotalSeconds;answer=$answer}
            ConvertTo-Json -InputObject $rows -Depth 4|Set-Content -LiteralPath $OutFile -Encoding UTF8
            if ($resident.context_length -ne 4096 -or ($Cpu -and $resident.size_vram -ne 0)){'HOLD backend placement mismatch';exit 2}
        }
    }
}
'Review synthetic answers. Identical arms were run once per seed.'
