# Windows PowerShell 5.1. Run in a separate process, never dot-source.
#Requires -RunAsAdministrator
param([Parameter(Mandatory)][string]$TrustedMs1Endpoint)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/src/LfoConfiguration.ps1"
. "$root/src/LfoConfigurationTui.ps1"
function Require-G23($condition,$name){if(!$condition){throw "G23 acceptance failed ($name)"}}
$registry=Get-LfoConfigurationRegistry (Import-PowerShellDataFile "$root/config/QwenChat.config.psd1") $null $root
$origin=ConvertTo-LfoConfigurationValue $registry['Knowledge.Endpoint'] $TrustedMs1Endpoint
Require-G23 ($origin -match '^http://192\.168\.\d{1,3}\.\d{1,3}:8097$') 'expected MS1 LAN origin'
$ip=([uri]$origin).Host
$python=(Get-Command python.exe -CommandType Application | Select-Object -First 1).Source
$base=& $python -I -B -c "import sys; print(sys.base_prefix)"
Require-G23 ($LASTEXITCODE -eq 0 -and (Test-Path "$base/python.exe")) 'CPython required'
$rule='LFO-G23-'+[guid]::NewGuid().ToString('N')
$work=Join-Path "$env:LOCALAPPDATA\LFO-dev" $rule
$exe=Join-Path $work 'python.exe'
$oldPath=$env:Path
$created=$false
try {
    [void](New-Item -ItemType Directory -Path $work)
    Copy-Item -LiteralPath "$base/python.exe" -Destination $exe
    Copy-Item "$base/python3*.dll","$base/vcruntime*.dll" -Destination $work
    [IO.File]::WriteAllLines("$work/python._pth",[string[]]@("$base\Lib","$base\DLLs"),[Text.UTF8Encoding]::new($false))
    $env:Path=$work+';'+$oldPath
    Require-G23 ((Get-Command python.exe -CommandType Application | Select-Object -First 1).Source -eq $exe) 'private bridge path'
    $ranges=@(& $exe -I -B -c "import ipaddress,sys; a=ipaddress.IPv4Address(sys.argv[1]); print('1.0.0.0-'+str(a-1)); print(str(a+1)+'-223.255.255.255');print('2000::/3')" $ip)
    Require-G23 ($LASTEXITCODE -eq 0 -and $ranges.Count -eq 3) 'private interpreter'
    # Only the disposable interpreter is affected. No global firewall, DNS, interface or route changes.
    New-NetFirewallRule -Name $rule -DisplayName $rule -Direction Outbound -Action Block -Profile Any -Program $exe -RemoteAddress $ranges | Out-Null
    $created=$true
    $active=Get-NetFirewallRule -PolicyStore ActiveStore -Name $rule
    Require-G23 ($active.Enabled -eq 'True' -and ($active | Get-NetFirewallApplicationFilter).Program -eq $exe) 'active program filter'
    # Reserved documentation address. Require an OS access denial, never count a timeout as isolation.
    $deny=& $exe -I -B -c "import socket; s=socket.socket(); s.settimeout(2); print(s.connect_ex(('192.0.2.1',443)))"
    Require-G23 ($LASTEXITCODE -eq 0 -and $deny -eq '10013') 'OS egress denial'
    Write-Output 'PASS Windows firewall blocked the isolated bridge (WSAEACCES). Host and KKM WAN remain unchanged.'
    $values=@{'Knowledge.Enabled'=$true;'Knowledge.Endpoint'=$origin;'Session.Route'='LOCAL'}
    $caps=@{}
    Require-G23 (!(New-LfoConfiguredKkmTurn $registry @{})) 'fresh install must not dispatch'
    $closed=[Net.Sockets.Socket]::new('InterNetwork','Stream','Tcp')
    try {
        $closed.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Loopback,0))
        $offline=@{'Knowledge.Endpoint'=('http://127.0.0.1:'+$closed.LocalEndPoint.Port)}
        $status=Test-LfoKkmConnection $registry $offline $caps
        Require-G23 ($status -notlike 'Connected*' -and !$caps.Count) 'unavailable listener'
    } finally { $closed.Dispose() }
    Write-Output 'PASS disabled defaults and simulated unavailable endpoint.'
    Require-G23 ((Test-LfoKkmConnection $registry $values $caps) -like 'HOST_ONLY*' -and !$caps.Count) 'HOST_ONLY refusal'
    $values['Knowledge.Scope']='HOST_LAN_VPN'
    Require-G23 ((Test-LfoKkmConnection $registry $values $caps) -like '*Retrieval blocked*' -and !$caps.Branches.Count) 'untrusted legacy'
    $values['Knowledge.TrustedLegacyEndpoint']=$origin
    $status=Test-LfoKkmConnection $registry $values $caps
    Require-G23 ($status -like '*Deployment trusted*') 'MS1 legacy handshake'
    $rows=@(Get-LfoConfigurationRows $registry $values 'Knowledge Retrieval' $caps)
    foreach($name in 'Wikipedia','Kiwix','Semantic','Calibre','Bibliotheca'){
        $values['Knowledge.'+$name]=$true
        $row=$rows | Where-Object Id -eq ('Knowledge.'+$name)
        Write-Output "$name editable=$($row.Editable)"
        Require-G23 ($row.Editable -and $name -in $caps.Branches) "$name availability"
    }
    foreach($name in $caps.Branches){
        $turn=New-LfoConfiguredKkmTurn $registry $values
        $q=if($name -eq 'bibliotheca'){'ratio'}else{'Aristotle'}
        $result=Invoke-LfoKnowledgeRetrieval $turn @{provider='kkm';corpus='kkm';capability='KKM_SEARCH';arguments=@{branch=$name;query=$q;limit=2}}
        Write-Output "$name $($result.Status) hits=$($result.Items.Count) $($result.Omission)"
        Require-G23 ('REMOTE_API' -in $result.Stores -and 'LEGACY' -in $result.Stores -and $result.Status -in @('OK','PARTIAL')) "$name transport"
        if($name -eq 'semantic' -and $result.Omission -eq 'KKM_NO_FULLTEXT'){
            Require-G23 ($result.Status -eq 'PARTIAL') 'semantic degradation'
            continue
        }
        $first=$result.Items[0]
        Require-G23 ($first.provenance.source_id -and $first.provenance.locator -and $first.provenance.revision) "$name provenance"
        if($name -eq 'calibre'){Require-G23 ($first.attribution -match 'metadata only') 'metadata'}
        if($name -eq 'wikipedia'){Require-G23 ($result.Omission -eq 'KKM_CANDIDATE') 'candidate'}
    }
} finally {
    $env:Path=$oldPath
    if($created){Remove-NetFirewallRule -Name $rule -ErrorAction Stop}
    if(Test-Path -LiteralPath $work){
        foreach($file in Get-ChildItem -LiteralPath $work -File){Remove-Item -LiteralPath $file.FullName}
        [IO.Directory]::Delete($work)
    }
}
Write-Output 'PASS scoped LAN acceptance and cleanup. Record the actual host separately.'
