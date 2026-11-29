param([Parameter(Mandatory)][string]$TestDirectory)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$root = [IO.Path]::GetFullPath($TestDirectory)
if (Test-Path -LiteralPath $root) { throw 'Use a new P143C test directory.' }
[void](New-Item -ItemType Directory -Path $root)
[void](New-Item -ItemType File -Path (Join-Path $root 'p143-isolated.marker'))
$utf8 = [Text.UTF8Encoding]::new($false)
$portFile = Join-Path $root 'port.txt'
$serverFile = Join-Path $root 'fixture.py'
$serverCode = @'
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path


class Fixture(BaseHTTPRequestHandler):
    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        assert self.path == "/api/chat" and request["stream"] is True
        assert "routing_reason" not in request["format"]["properties"]
        prompt = request["messages"][-1]["content"]
        if "North Pier" in prompt:
            answer = ("I cannot confirm the North Pier ferry ticket acceptance without the published operator policy."
                      "\n\nSuperseded streaming marker.")
        else:
            answer = "The local result is 144."
        content = json.dumps({"route": "LOCAL", "answer": answer,
                              "memory_note": "DISCARDED STREAM NOTE", "memory_ops": []})
        split = content.index('", "memory_note"') + 1
        self.send_response(200)
        self.send_header("Content-Type", "application/x-ndjson")
        self.end_headers()
        for chunk in ({"message": {"content": content[:split]}, "done": False},
                      {"message": {"content": content[split:]}, "done": True, "done_reason": "stop",
                       "prompt_eval_count": 7, "eval_count": 8}):
            self.wfile.write((json.dumps(chunk) + "\n").encode())
            self.wfile.flush()
            time.sleep(.25)


with HTTPServer(("127.0.0.1", 0), Fixture) as server:
    Path(sys.argv[1]).write_text(str(server.server_port))
    for _ in range(2):
        server.handle_request()
'@
[IO.File]::WriteAllText($serverFile,$serverCode,$utf8)
$serverArgs = @{
    FilePath=(Get-Command python.exe -ErrorAction Stop).Source
    ArgumentList=@('"' + $serverFile + '"','"' + $portFile + '"')
    WindowStyle='Hidden'; PassThru=$true
    RedirectStandardOutput=(Join-Path $root 'server.out')
    RedirectStandardError=(Join-Path $root 'server.err')
}
$server = Start-Process @serverArgs
$old = $null
$registryBase = $null
$script:checks = 0
function Assert-C([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
    $script:checks++
}
try {
    for ($attempt=0; $attempt -lt 40 -and !(Test-Path -LiteralPath $portFile) -and !$server.HasExited; $attempt++) {
        Start-Sleep -Milliseconds 100
    }
    $port = [int](Get-Content -LiteralPath $portFile -Raw)
    $env:LFO_RUNTIME_BATCH=$null
    $env:LFO_INSTALL_ROOT=$null
    $env:LFO_L4_ENABLED='0'
    $env:LFO_RUNTIME_DEVICE='GPU'
    $env:LFO_EPISTEMIC_PROFILE=$null
    $env:LFO_G2_RUNTIME_OBSERVE=$null
    $config = Get-Content -LiteralPath (Join-Path $repo 'config/QwenChat.config.psd1') -Raw -Encoding UTF8
    $config = $config.Replace('http://127.0.0.1:11434',"http://127.0.0.1:$port")
    $config = $config.Replace('%LOCALAPPDATA%\LocalFrontierOrchestrator',$root.Replace("'","''"))
    $config = $config.Replace('L4 = @{ Enabled = $true;','L4 = @{ Enabled = $false;')
    $configPath = Join-Path $root 'chat.psd1'
    [IO.File]::WriteAllText($configPath,$config,[Text.UTF8Encoding]::new($true))

    . (Join-Path $repo 'src/LfoMemoryStore.ps1')
    . (Join-Path $repo 'src/LfoP143Routing.ps1')
    . (Join-Path $repo 'src/LfoP143BRouting.ps1')
    $old = Initialize-LfoP143Registry (Join-Path $root 'old.db') $repo
    $registryBase = Initialize-LfoP143Registry (Join-Path $root 'candidate.db') $repo
    $baseline = Initialize-LfoP143BRegistry $old $repo
    $candidate = Initialize-LfoP143BRegistry $registryBase $repo (Join-Path $repo 'config/p143c-routing-patterns.json')
    $session = [pscustomobject]@{
        id='p143c-stream'; root=$root; registry=$old; case_id='positive-stream'
        blocked_provider_entries=0; blocked_handoff_entries=0; last_turn=$null; gpu_context=8192; gpu_layers=99
        p143b=[pscustomobject]@{registry=$baseline; seed=14302; variant='ORIGINAL'; counterfactual=$false}
        p143c=[pscustomobject]@{registry=$candidate; mode='ACTIVE'}
    }
    . (Join-Path $repo 'src/QwenChat.ps1') -Model 'qwen3.5:4b' -ConfigPath $configPath -ContextLengthHint 8192 -P143Session $session
    $script:LfoStreamEnabled=$true
    $script:LfoRouteMode='AUTO'
    $shown = @(Invoke-Qwen 'Is the North Pier ferry still accepting combined rail tickets?' 6>&1) -join [Environment]::NewLine
    $turn = $session.last_turn
    Assert-C ($turn.p143c.post_applied -ceq 'PROMOTE_FRONTIER' -and $turn.dispatch.suppressed) 'Streamed LOCAL answer did not reach the active POST guard.'
    Assert-C ($turn.local_calls[0].response.lfo_streamed -and $null -eq $turn.local_calls[0].response.lfo_first_visible_seconds) 'Buffered stream lost metadata or exposed a preview.'
    Assert-C ($shown -notmatch 'Superseded streaming marker' -and !$turn.l0_binding -and !$turn.delivered_answer) 'Superseded streamed answer escaped.'
    Assert-C (!(Test-Path -LiteralPath (Get-MonthlyLogPath 'conversation'))) 'Suppressed stream mutated conversation memory.'

    $session.case_id='local-stream'
    $shown = @(Invoke-Qwen 'Calculate 12 times 12.' 6>&1) -join [Environment]::NewLine
    $turn = $session.last_turn
    Assert-C ($turn.local_calls[0].response.lfo_streamed -and $turn.l0_binding -and $turn.delivered_answer -ceq 'The local result is 144.') 'Retained stream did not commit the LOCAL answer.'
    Assert-C (([regex]::Matches($shown,'The local result is 144\.')).Count -eq 1) 'Streamed LOCAL answer was lost or displayed more than once.'

    $session.case_id='positive-pre'
    Invoke-Qwen 'Cite official documentation for the borough tax office address.'
    $turn = $session.last_turn
    Assert-C ($turn.p143c.pre_applied -ceq 'PROMOTE_FRONTIER' -and $turn.dispatch.suppressed -and !$turn.local_calls.Count) 'Direct PRE promotion did not bypass inference.'
    Assert-C (!$session.blocked_handoff_entries -and !$session.blocked_provider_entries) 'Experiment entered a blocked FRONTIER boundary.'

    $mixed = 'Summarize this sentence: "The logs disagree." Then resolve the discrepancy in my private notes.'
    $pre = Resolve-LfoPreRouting $mixed 'AUTO' 'AUTO'
    $scope = Get-LfoP143CPre $candidate $mixed $pre $script:Config.HardGates 'AUTO' $false
    Assert-C ($scope.clauses.Count -eq 2 -and $scope.clauses[0].state -ceq 'LOCAL_SUFFICIENT' -and
        $scope.clauses[1].state -ceq 'UNRESOLVED_REFERENCE' -and $scope.external_need -ceq 'B') 'A new task after quoted data inherited local sufficiency.'

    $finished = $server.WaitForExit(5000)
    $requests = @(Select-String -LiteralPath (Join-Path $root 'server.err') -Pattern '"POST /api/chat HTTP/1.1" 200')
    Assert-C ($finished -and $requests.Count -eq 2) 'Fixture did not handle exactly two streaming requests.'
    Write-Host "P143C_PASS: $script:checks checks."
} finally {
    if (!$server.HasExited) { Stop-Process -Id $server.Id -Force }
    if ($old) { Close-LfoSqliteDatabase $old.db }
    if ($registryBase) { Close-LfoSqliteDatabase $registryBase.db }
}
