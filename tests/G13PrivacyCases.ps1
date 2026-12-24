$script:fixtureAnchor='anchor@example.test'
if(!$Privacy -or !$credRoot){throw 'Use Test-LfoFrontierDeepSeek.ps1 -Privacy'}
$events=[Collections.Generic.List[string]]::new()
function Write-Host($Object,$ForegroundColor,[switch]$NoNewline){$events.Add("$ForegroundColor|$Object")}
foreach($name in 'Open-LfoChatConfiguration','Invoke-CodexReadOnly','Expand-RuntimePolicy'){
    $fn=$asts.QwenChat.EndBlock.Statements | Where-Object {$_.Name -ceq $name}
    . ([scriptblock]::Create($fn.Extent.Text))
}
$script:FrontierSubagentTemplate=[IO.File]::ReadAllText((Join-Path $root 'policy/frontier-subagent.txt'))
$script:sink=Join-Path $credRoot 'stdin.py'
[IO.File]::WriteAllText($script:sink,'import sys,json; print(json.dumps(dict(type="item.completed",item=dict(type="agent_message",text=sys.stdin.buffer.read().decode("utf8")))))')
function Get-CodexProcessSpec {
    $script:codexCalls++
    @{FileName=(Join-Path $env:LOCALAPPDATA 'LFO-Privacy\9733\.venv\Scripts\python.exe');Arguments=('-I "'+$script:sink+'"')}
}
function Wait-LfoCodexExit($Process){$Process.WaitForExit(5000)}
function Invoke-QwenSynthesis($OriginalPrompt,$FrontierResult){@{message=@{content=$FrontierResult};done_reason='stop'}}
$script:mockMemory='memory@example.test'
function Get-LfoTurnMemoryBlock {return $script:mockMemory}
function Get-RecentConversationText {param([switch]$ExcludeLastUser) return 'history@example.test'}
$task='Porovnaj Žofia 🧪 user@example.test a memory@example.test'
$script:LfoUserSettings=@{'Privacy.Contact'='HIGH'}
$r=Run-Handoff
Check (!$script:LfoPrivacyWorker -and $r.raw.Contains($task)) 'OFF bypass and Unicode'
$script:LfoUserRegistry=$reg
$script:LfoRouteMode='FRONTIER'
$script:LfoUserSettings=@{}
$script:keys=[Collections.Generic.Queue[string]]::new()
foreach($key in '1','s','1','q'){$script:keys.Enqueue($key)}
function Read-Host($Prompt){$script:keys.Dequeue()}
function Set-LfoEpistemicConfiguration {}
if(![Console]::IsInputRedirected -and ![Console]::IsOutputRedirected){throw 'Use redirected console for scripted TUI'}
Open-LfoChatConfiguration 'Privacy Advisor'
Check ($script:LfoUserSettings['Privacy.Mode'] -ceq 'MEDIUM') 'TUI live mode'
$saved=Read-LfoConfiguration $reg $script:LfoUserSettingsPath
Check ($saved['Privacy.Mode'] -ceq 'LOW') 'TUI persistent setting'
Reject {Assert-LfoConfiguration $reg @{'Privacy.Mode'='INHERIT'}} 'Unknown choice'
Reject {Assert-LfoConfiguration $reg @{'Privacy.Contact'='high'}} 'Unknown choice'
foreach($key in $script:LfoPrivacyCategories.Keys){
    $id='Privacy.'+$key
    Check ($reg[$id].Default -ceq 'INHERIT' -and $reg[$id].LongHelp.Contains('MEDIUM')) 'category help'
    foreach($value in $reg[$id].Choices){
        $test=@{'Privacy.Mode'='LOW'};$test[$id]=$value
        Assert-LfoConfiguration $reg $test
        Check ((Get-LfoPrivacyPolicy $test).Levels[$key] -ceq $(if($value -eq 'INHERIT'){'LOW'}else{$value})) 'override'
    }
}
foreach($level in 'MEDIUM','HIGH','LOW','OFF'){
    $script:LfoUserSettings=@{'Privacy.Mode'=$level}
    Show-LfoPrivacyStatus $script:LfoUserSettings -Startup
    $r=Run-Handoff
    Check ($r.phase -eq 'synthesis') ('Codex dispatch '+$level)
    if($level -eq 'OFF'){Check (!$script:LfoPrivacyWorker -and $r.raw.Contains($task)) 'OFF after live';continue}
    if($level -eq 'MEDIUM'){$workerId=$script:LfoPrivacyWorker.Id}
    Check ($workerId -eq $script:LfoPrivacyWorker.Id) 'worker reuse'
    $refs=[regex]::Matches($r.raw,'\[\[EMAIL_\d+_[0-9a-f]{16}\]\]')
    Check ($refs.Count -eq 5 -and $refs[0].Value -ceq $refs[3].Value) 'consistent aliases across context'
    Check ($r.raw -notmatch '@example' -and $r.answer.Contains($task) -and $r.answer.Contains('anchor@example.test')) ('Codex actual stdin and local restoration '+$level)
    Check ($script:mockMemory -ceq 'memory@example.test') 'local memory unchanged'
    $script:LfoUserSettings['Frontier.Provider']='DEEPSEEK'
    $r=Run-Handoff
    Check ($r.provider -eq 'DEEPSEEK' -and $r.phase -eq 'synthesis' -and $script:request.messages[1].content -notmatch '@example' -and $script:request.messages[1].content.Contains('[[EMAIL_')) ('HTTP body '+$level)
    $r=Run-Handoff @('verify clause@example.test')
    Check ($script:request.messages[1].content -match '^AUTHORIZED PUBLIC' -and $script:request.messages[1].content -notmatch 'MEMORY|@example') 'scope'
}
Check (@($events | Where-Object {$_ -like 'Red|IMPORTANT NOTICE'}).Count -eq 4) 'startup red'
$script:LfoUserSettings=$saved
Show-LfoPrivacyStatus $saved -Startup
$script:LfoUserSettings['Privacy.Contact']='OFF'
$r=Run-Handoff
Check ($r.raw.Contains($task)) 'contact OFF'
$sample='password: imaginary-string; ID klienta: QX1234; person@example.test; 4111 1111 1111 1111; meno: Žofia Malá; city: Nitra; diagnosis: diabetes; age: 48'
$low=Get-LfoPrivacyPolicy @{'Privacy.Mode'='LOW'}
$a=Invoke-LfoPrivacyWorker $sample $low
Check ($a.count -eq 8 -and $a.payload -notmatch 'imaginary|QX1234|@|4111|Žofia|Nitra|diabetes|48$') 'all categories'
Check ((Restore-LfoPrivacyAnswer $a.payload $a.restore) -notmatch 'imaginary') 'secrets never restored'
$b=Invoke-LfoPrivacyWorker $sample $low
Check ((Restore-LfoPrivacyAnswer $a.payload $b.restore) -ceq $a.payload) 'no cross-turn substitution'
$mixed=Get-LfoPrivacyPolicy @{'Privacy.Mode'='LOW';'Privacy.Location'='OFF'}
$c=Invoke-LfoPrivacyWorker 'address: person@example.test;' $mixed
Check ($c.payload -notmatch '@example') 'disabled address cannot suppress email'
$timed=$false
try {$null=Invoke-LfoPrivacyWorker ('a'*30000) $low 0} catch {$timed=$true} finally {Stop-LfoPrivacyWorker}
Check $timed 'timeout'
$build=Get-LfoBuild @{AppRoot=$root;LFO=@{RuntimeContract='v9.7.3-dev'}} $root
Check ($build.Source -ceq (git -C $root rev-parse HEAD) -and $build.Environment -eq 'DEV') 'actual source'
$fixture=@{AppRoot=$credRoot;SourceCommit='8f68af34ff196af2d24faea9198bfeae6810b9fc';LFO=@{RuntimeContract='v9.7.3'}}
$build=Get-LfoBuild $fixture $credRoot
Check ($build.InstalledRelease -eq 'v9.7.3.2' -and $build.Worktree -eq 'unknown' -and $build.Source.StartsWith($fixture.SourceCommit)) 'non-Git metadata'
$before=$script:httpCalls+$script:codexCalls
$script:LfoUserSettings=@{'Privacy.Mode'='MEDIUM'}
$oldLocal=$env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA=$credRoot
    $r=Run-Handoff
    Check ($r.phase -eq 'frontier_failed' -and !$script:LfoPrivacyWorker) 'missing runtime blocked'
} finally {$env:LOCALAPPDATA=$oldLocal}
function Invoke-LfoPrivacyWorker {throw $task}
foreach($provider in 'CODEX','DEEPSEEK'){
    $script:LfoUserSettings=@{'Privacy.Mode'='LOW';'Frontier.Provider'=$provider}
    $r=Run-Handoff
    Check ($r.phase -eq 'frontier_failed' -and $execution.reason -eq 'privacy-blocked' -and ($script:errors|ConvertTo-Json -Depth 8) -notmatch '@example') 'safe error'
}
Check ($before -eq ($script:httpCalls+$script:codexCalls) -and @($events | Where-Object {$_ -like 'Red|*dispatch blocked*'}).Count -eq 3 -and ($events -join '') -notmatch '@example') 'red failure and no outbound'
Remove-Item Function:\Write-Host
Write-Host 'PASS G13 modes, settings, CPU worker, both sinks, failure, restoration and build'
