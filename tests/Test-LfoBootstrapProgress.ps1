# PS5.1 loopback fixture: execute only the existing download helper and its dependencies.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'install/Install-LFO.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Installer parser error'}
foreach($name in 'Info','Warn','Get-Sha256','Write-LfoDownloadProgress','Download-Verified'){
    $nodes=@($ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$true))
    if($nodes.Count -ne 1){throw "Missing helper $name"}
    . ([scriptblock]::Create($nodes[0].Extent.Text))
}
$dir=Join-Path ([IO.Path]::GetTempPath()) ('lfo-download-fixture-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir
$expected=Join-Path $dir 'expected.bin'
[IO.File]::WriteAllBytes($expected,(New-Object byte[] (1MB)))
$hash=Get-Sha256 $expected
try{
    foreach($mode in 'known','unknown','wrong-hash'){
        $ready=Join-Path $dir ($mode+'.port');$dest=Join-Path $dir ($mode+'.bin')
        if($mode -ceq 'wrong-hash'){[IO.File]::WriteAllText($dest,'previous')}
        $job=Start-Job -ArgumentList $ready,($mode -cne 'unknown'),($mode -ne 'wrong-hash') -ScriptBlock {
            param($Ready,$Known,$Slow)
            $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
            $listener.Start()
            try{
                [IO.File]::WriteAllText($Ready,[string]$listener.LocalEndpoint.Port)
                $client=$listener.AcceptTcpClient()
                try{
                    $stream=$client.GetStream();$stream.ReadTimeout=10000;$stream.WriteTimeout=10000
                    $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::ASCII,$false,1024,$true)
                    try{do{$line=$reader.ReadLine();if($null -eq $line){throw 'Incomplete request'}}while($line -ne '')}finally{$reader.Dispose()}
                    $header="HTTP/1.1 200 OK`r`nConnection: close`r`nContent-Type: application/octet-stream`r`n"
                    if($Known){$header+="Content-Length: 1048576`r`n"}
                    $header+="`r`n";$bytes=[Text.Encoding]::ASCII.GetBytes($header)
                    $stream.Write($bytes,0,$bytes.Length)
                    $chunk=New-Object byte[] (512KB)
                    $stream.Write($chunk,0,$chunk.Length);$stream.Flush()
                    if($Slow){Start-Sleep -Milliseconds 2400}
                    $stream.Write($chunk,0,$chunk.Length);$stream.Flush()
                }finally{$client.Dispose()}
            }finally{$listener.Stop()}
        }
        try{
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $port=0
            do{if(Test-Path -LiteralPath $ready){$null=[int]::TryParse([IO.File]::ReadAllText($ready),[ref]$port)};if(!$port){Start-Sleep -Milliseconds 100}}while(!$port -and $sw.Elapsed.TotalSeconds -lt 20)
            if(!$port){throw 'Loopback fixture not ready'}
            $pin=if($mode -ceq 'wrong-hash'){'0'*64}else{$hash}
            $result=@(& {try{Download-Verified "http://127.0.0.1:$port/fixture.bin" $dest $pin;'RETURNED'}catch{'REJECTED: '+$_.Exception.Message}} 6>&1)
            $lines=@($result | ForEach-Object {$_.ToString()})
            $updates=@($lines | Where-Object {$_ -match 'Downloading fixture\.bin:'})
            if($mode -ceq 'wrong-hash'){
                if(!($lines -match 'REJECTED: SHA256 mismatch') -or !($lines -match 'Download failed: fixture.bin') -or [IO.File]::ReadAllText($dest) -cne 'previous'){throw 'Hash failure or preservation regression'}
            }else{
                if($lines -cnotcontains 'RETURNED' -or (Get-Sha256 $dest) -cne $hash -or $updates.Count -lt 2){throw 'Download or progress regression'}
                if($mode -ceq 'known' -and !($updates -match '100%')){throw 'Missing known-length completion'}
                if($mode -ceq 'unknown' -and @($updates | Where-Object {$_ -notmatch 'total unknown' -or $_ -match '%'}).Count){throw 'Incorrect unknown-length display'}
                if(!($lines -match 'Download complete: fixture.bin')){throw 'Missing completion status'}
            }
            if(@(Get-ChildItem -LiteralPath $dir -Filter ($mode+'.bin.download-*')).Count){throw 'Temporary download leaked'}
            $lines | Write-Host
            Write-Host "PASS: $mode loopback download"
        }finally{if($job){Stop-Job -Job $job -ErrorAction SilentlyContinue;Remove-Job -Job $job -Force -ErrorAction SilentlyContinue}}
    }
}finally{Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue}
'PASS: download progress known/unknown length, hash rejection, previous file preserved; no external traffic'
