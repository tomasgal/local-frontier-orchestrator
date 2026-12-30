# DOS-inspired two-panel terminal UI. Nerd Font glyphs are optional; no font files.
function Get-LfoConfigurationViewport([int]$Columns,[int]$Lines){
    if($Columns -lt 65 -or $Lines -lt 18){throw 'Terminal too small for full-screen UI.'}
    # Leave the final cell to EL; never trigger terminal auto-wrap.
    $width=$Columns-1
    $left=[Math]::Min(26,[Math]::Max(22,[int][Math]::Floor($width/5)))
    [pscustomobject]@{Width=$width;Height=$Lines;Left=$left;Right=$width-$left-3;Rows=$Lines-9}
}
# Keep persisted route IDs and frozen contracts unchanged; present the policy explicitly.
function Format-LfoConfigurationDisplayValue($Entry,$Value){
    if($Entry.Id -ceq 'Session.Route' -and $Value -ceq 'LOCAL'){return 'LOCAL ONLY'}
    if($Value -is [bool]){if($Value){return 'ON'}else{return 'OFF'}}
    return [string]$Value
}
function Get-LfoConfigurationCheckStatus($Registry,[hashtable]$Values,[string]$Path){
    try{Assert-LfoConfiguration $Registry $Values}catch{return ('Invalid: '+$_.Exception.Message)}
    if(!$Registry.Contains('Frontier.Provider') -or (Get-LfoConfigurationValue $Registry $Values 'Frontier.Provider') -cne 'DEEPSEEK'){
        return 'Configuration valid (static checks only; DeepSeek not selected).'
    }
    $keyStatus='UNREADABLE'
    try{$keyStatus=Get-LfoDeepSeekCredentialStatus (Get-LfoDeepSeekCredentialPath $Path)}catch{}
    if($keyStatus -ceq 'READABLE'){return 'Configuration valid; DeepSeek key READABLE (API not tested).'}
    if((Get-LfoConfigurationValue $Registry $Values 'Session.Route') -ceq 'LOCAL'){
        return ('DeepSeek key '+$keyStatus+'; F6/k to set. LOCAL ONLY available.')
    }
    return ('Check failed: DeepSeek key '+$keyStatus+'; F6/k to set.')
}
function Get-LfoConfigurationHint($Entry,[bool]$Session,[int]$Focus=1){
    if($null -eq $Entry){return [pscustomobject]@{Meaning='No settings in this section.';Action='Tab: switch panels.';Impact='';LongHelp=''}}
    $action=if(-not $Entry.Editable){'Read-only; cannot be changed here.'}elseif($Focus -eq 0){'Tab or Right: select the parameter panel.'}else{
        switch($Entry.Kind){
            'enum' {'Left/Right or Enter: cycle '+(@($Entry.Choices | ForEach-Object {Format-LfoConfigurationDisplayValue $Entry $_}) -join ' / ')}
            'model' {'Left/Right or Enter: cycle available models. Unavailable catalog rows are read-only.'}
            'bool' {'Space, Left/Right or Enter: toggle ON/OFF.'}
            'auto-int' {'Left/Right: presets; Enter: AUTO or whole number '+$Entry.Minimum+'..'+$Entry.Maximum+'.'}
            'int' {'Enter: type a whole number; blank cancels.'}
            'number' {if([string]$Entry.Default -eq 'AUTO'){'Enter: AUTO or a decimal number (use a decimal point).'}else{'Enter: type a decimal number (use a decimal point).'}}
            default{'Enter: edit value.'}
        }
    }
    $impact=if(-not $Entry.Editable){'Managed by bootstrap or repository; displayed for information.'}elseif($Session -and $Entry.Apply -eq 'Live'){'F10 applies to this session; F2 also saves the persistent default.'}elseif($Entry.Apply -eq 'Live'){'F2 saves the default for subsequent LFO launches.'}else{'F2 saves; relaunch LFO to apply. Current session is unchanged.'}
    [pscustomobject]@{Meaning=$Entry.Description;Action=$action;Impact=$impact;LongHelp=$Entry.LongHelp}
}
function Split-LfoConfigurationHelpText([string]$Text,[int]$Width){
    if($Width -lt 1){throw 'Invalid help width.'}
    $remaining=$Text.Trim()
    while($remaining.Length -gt $Width){
        $cut=$remaining.LastIndexOf(' ',$Width)
        if($cut -le 0){$cut=$Width}
        $remaining.Substring(0,$cut).TrimEnd()
        $remaining=$remaining.Substring($cut).TrimStart()
    }
    if($remaining){$remaining}
}
function Get-LfoConfigurationIdentity($Registry) {
    $release=$Registry['Services.InstalledRelease'].Default
    $contract=$Registry['Runtime.Version'].Default
    if (!$release) { $release='unknown' }
    if (!$contract) { $contract='unknown' }
    "Release $release | Contract $contract"
}
function Get-LfoConfigurationRows($Registry,$Values,$Section,$Capabilities) {
    foreach($key in 'Knowledge.Endpoint','Knowledge.Scope','Knowledge.TrustedLegacyEndpoint'){
        if($Capabilities.Count -and $Capabilities[$key] -cne (Get-LfoConfigurationValue $Registry $Values $key)){
            $Capabilities.Clear()
            break
        }
    }
    foreach($entry in $Registry.Values){
        if($entry.Section -ne $Section){continue}
        if($entry.Id -match '^Chat\.(LocalGeneration|SynthesisGeneration)\.(Temperature|PresencePenalty)$'){
            $key=if($Matches[2] -eq 'Temperature'){'temperature'}else{'presence_penalty'}
            if(!$Values.ContainsKey($entry.Id) -or $Values.ContainsKey("Sampling.$key")){continue}
            $entry=$entry.PSObject.Copy()
            $entry.DisplayLabel+=' (legacy override)'
        }
        if($entry.Id -match '^Knowledge\.(Wikipedia|Kiwix|Semantic|Calibre|Bibliotheca)$' -and
            $Matches[1] -notin $Capabilities.Branches){
            # Only the view is locked. Saved settings remain valid and unchanged.
            $entry=$entry.PSObject.Copy()
            $entry.Editable=$false
            $entry.Apply=if ($Capabilities.Count) {'Unavailable'} else {'Untested'}
            $entry | Add-Member NoteProperty Dimmed $true -Force
        }
        $entry
    }
}
function Move-LfoConfigurationRow($Items,[int]$Index,[int]$Direction){
    for($i=$Index+$Direction;$i -ge 0 -and $i -lt $Items.Count;$i+=$Direction){
        if($Items[$i].Apply -notin @('Unavailable','Untested')){return $i}
    }
    return $Index
}
function Show-LfoConfigurationTui {
    param($Registry,[hashtable]$Values,[string]$Path,[string]$Section='Epistemic',[switch]$Session,[switch]$Ascii)
    $work=@{};foreach($id in $Values.Keys){$work[$id]=$Values[$id]}
    $capabilities=@{}
    $probeState=@{Active=$false}
    function Update-KnowledgeSection {
        $active=$sections[$si] -eq 'Knowledge Retrieval' -and
            (Get-LfoConfigurationValue $Registry $work 'Knowledge.Enabled') -and
            (Get-LfoConfigurationValue $Registry $work 'Knowledge.Endpoint')
        $entering=$active -and !$probeState.Active
        $probeState.Active=$active
        if ($entering) { return Test-LfoKkmConnection $Registry $work $capabilities }
        return $status
    }
    $sections=@('Models','Inference','Generation','Routing','Epistemic','Memory','EFCM','ARL','Hardware','Interface','Research','Services','Privacy Advisor','Knowledge Retrieval')
    $icons=@(0xf1b2,0xf0eb,0xf017,0xf074,0xf05b,0xf1c0,0xf0c9,0xf021,0xf2db,0xf108,0xf0c3,0xf085,0xf132,0xf02d)
    $si=[array]::IndexOf($sections,$Section);if($si -lt 0){$si=0}
    $ri=0;$offset=0;$focus=0;$status='Tab: panels | Enter: edit | arrows: navigate/change'
    $esc=[string][char]27
    $useAnsi=(-not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected)
    function Fit([string]$s,[int]$w){$s=[regex]::Replace($s,'[\x00-\x1f\x7f]','?');if($s.Length -gt $w){$s=$s.Substring(0,$w)};return $s.PadRight($w)}
    function UpdateValue($entry,[int]$direction){
        if(-not $entry.Editable){return 'Managed setting; read-only.'}
        $old=Get-LfoConfigurationValue $Registry $work $entry.Id
        if($entry.Kind -eq 'bool'){$work[$entry.Id]=-not $old;return 'Changed (not saved).'}
        if($entry.Kind -eq 'auto-int'){
            $i=[array]::IndexOf($entry.Choices,$old)
            $next=if($i -lt 0){0}else{($i+$direction+$entry.Choices.Count)%$entry.Choices.Count}
            $work[$entry.Id]=$entry.Choices[$next]
            return 'Changed (not saved).'
        }
        if($entry.Kind -in @('enum','model')){
            $i=[array]::IndexOf($entry.Choices,$old)
            $work[$entry.Id]=$entry.Choices[($i+$direction+$entry.Choices.Count)%$entry.Choices.Count]
            return 'Changed (not saved).'
        }
        return 'Press Enter to edit this value.'
    }
    function EditValue($entry){
        if(-not $entry.Editable){return 'Managed setting; read-only.'}
        if($entry.Kind -in @('enum','model','bool')){return (UpdateValue $entry 1)}
        $old=Get-LfoConfigurationValue $Registry $work $entry.Id
        $inputValue=Read-Host ('New value (current '+$old+'; blank cancels)')
        if($inputValue -eq ''){return 'Cancelled.'}
        if($entry.Kind -eq 'endpoint' -and $inputValue -eq '-'){$inputValue=''}
        try{$work[$entry.Id]=ConvertTo-LfoConfigurationValue $entry $inputValue;return 'Changed (not saved).'}catch{return $_.Exception.Message}
    }
    function ShowContextHelp($entry){
        if($null -eq $entry){return}
        $h=Get-LfoConfigurationHint $entry ([bool]$Session) 1
        $lines=@(
            $entry.DisplayLabel
            ('Parameter ID: '+$entry.Id)
            ''
            $h.Meaning
            ''
            $h.LongHelp
            ''
            ('Default: '+(Format-LfoConfigurationDisplayValue $entry $entry.Default))
            ('Current: '+(Format-LfoConfigurationDisplayValue $entry (Get-LfoConfigurationValue $Registry $work $entry.Id)))
            $h.Action
            $h.Impact
            ''
            'Tab: switch panels. F2 saves persistent settings. F5 manages profiles.'
            'F10 exits (applies live changes in chat). Esc discards unsaved edits.'
            'F4 toggles Nerd Font / ASCII. F6 manages the account-bound DeepSeek API key. F9 checks local configuration and DPAPI readability; no API call.'
        )
        $page=0
        while($true){
            $w=[Math]::Max(20,[Console]::WindowWidth-3)
            $hgt=[Math]::Max(5,[Console]::WindowHeight-3)
            $wrapped=@(foreach($line in $lines){if($line -eq ''){''}else{Split-LfoConfigurationHelpText $line $w}})
            $maxPage=[Math]::Max(0,[Math]::Ceiling($wrapped.Count/$hgt)-1)
            $page=[Math]::Min($page,$maxPage)
            [Console]::Write($esc+'[37;44m'+$esc+'[2J'+$esc+'[H')
            [Console]::WriteLine($esc+'[30;46m'+(Fit ' LFO-CONFIG | CONTEXT HELP' $w)+$esc+'[37;44m')
            for($j=0;$j -lt $hgt;$j++){
                $idx=$page*$hgt+$j
                $line=if($idx -lt $wrapped.Count){$wrapped[$idx]}else{''}
                [Console]::WriteLine((Fit $line $w))
            }
            [Console]::Write($esc+'[34;47m'+(Fit (' Up/Down: page | Esc/Enter/F1: back | '+($page+1)+'/'+($maxPage+1)) $w)+$esc+'[0m')
            $key=[Console]::ReadKey($true).Key
            if($key -in @('Escape','Enter','F1','F10')){break}
            if($key -in @('DownArrow','PageDown')){$page=[Math]::Min($maxPage,$page+1)}
            if($key -in @('UpArrow','PageUp')){$page=[Math]::Max(0,$page-1)}
        }
        [Console]::Write($esc+'[37;44m'+$esc+'[2J'+$esc+'[H')
    }
    function DoSave {
        try{Save-LfoConfiguration $Registry $work $Path;return 'Saved persistent settings.'}catch{return ('Save failed: '+$_.Exception.Message)}
    }
    function DoValidate {
        return (Get-LfoConfigurationCheckStatus $Registry $work $Path)
    }
    function ProfileAction {
        $action=Read-Host 'Profile: save or load (s/l; blank cancels)'
        if($action -notin @('s','l')){return 'Cancelled.'}
        $name=Read-Host 'Profile name (letters, digits, hyphen, underscore)'
        if($name -cnotmatch '^[A-Za-z0-9_-]{1,60}$'){return 'Invalid profile name.'}
        $profilePath=Join-Path (Join-Path (Split-Path -Parent $Path) 'profiles') ($name+'.json')
        try{
            if($action -eq 's'){
                if((Test-Path -LiteralPath $profilePath) -and (Read-Host 'Overwrite profile? y/N') -ne 'y'){return 'Cancelled.'}
                Save-LfoConfiguration $Registry $work $profilePath
                return ('Saved profile '+$name)
            }
            if(-not (Test-Path -LiteralPath $profilePath -PathType Leaf)){return 'Profile not found.'}
            $new=Read-LfoConfiguration $Registry $profilePath
            Assert-LfoConfiguration $Registry $new
            $work.Clear();foreach($id in $new.Keys){$work[$id]=$new[$id]}
            return ('Loaded '+$name+' (F2 saves as default).')
        }catch{return $_.Exception.Message}
    }
    if($useAnsi){
        $oldEncoding=$null
        try{
            $oldEncoding=[Console]::OutputEncoding
            [Console]::OutputEncoding=New-Object Text.UTF8Encoding($false)
            [Console]::Write($esc+'[?1049h'+$esc+'[?25l')
            $lastWidth=0;$lastHeight=0;$canPoll=$true
            while($true){
                $view=Get-LfoConfigurationViewport ([Console]::WindowWidth) ([Console]::WindowHeight)
                $width=$view.Width;$height=$view.Height
                $status=Update-KnowledgeSection
                $items=@(Get-LfoConfigurationRows $Registry $work $sections[$si] $capabilities)
                if($ri -ge $items.Count){$ri=[Math]::Max(0,$items.Count-1)}
                if($items.Count -and $items[$ri].Apply -in @('Unavailable','Untested')){$ri=0}
                $rows=$view.Rows
                if($ri -lt $offset){$offset=$ri};if($ri -ge $offset+$rows){$offset=$ri-$rows+1}
                $left=$view.Left;$right=$view.Right
                $blue=$esc+'[37;44m';$cyan=$esc+'[30;46m';$yellow=$esc+'[93;44m';$grey=$esc+'[34;47m'
                $rule=if($Ascii){'-'}else{[string][char]0x2500}
                $sb=New-Object Text.StringBuilder
                if($width -ne $lastWidth -or $height -ne $lastHeight){
                    [void]$sb.Append($blue+$esc+'[2J')
                    $lastWidth=$width;$lastHeight=$height
                }
                $runtimeLabel = Get-LfoConfigurationIdentity $Registry
                [void]$sb.Append($esc+'[H'+$blue+(Fit (' LFO-CONFIG  |  '+$runtimeLabel) $width)+$esc+'[K')
                [void]$sb.Append([Environment]::NewLine+$cyan+(Fit (' '+$sections[$si]+'  |  '+$(if($Session){'session + persistent'}else{'persistent settings'})) $width)+$esc+'[K'+$blue)
                [void]$sb.Append([Environment]::NewLine+(Fit ($rule*$width) $width)+$esc+'[K')
                for($i=0;$i -lt $rows;$i++){
                    $leftText=''
                    $sectionIndex=$i+[Math]::Max(0,$si-$rows+1)
                    if($sectionIndex -lt $sections.Count){$glyph=if($Ascii){'>'}else{[string][char]$icons[$sectionIndex]};$leftText=' '+$glyph+' '+$sections[$sectionIndex]}
                    $lc=if($sectionIndex -eq $si){$cyan}else{$blue}
                    [void]$sb.Append([Environment]::NewLine+$lc+(Fit $leftText $left)+$blue+' | ')
                    $index=$i+$offset
                    if($index -lt $items.Count){
                        $item=$items[$index];$v=Format-LfoConfigurationDisplayValue $item (Get-LfoConfigurationValue $Registry $work $item.Id)
                        $key=$item.DisplayLabel
                        $suffix=if($item.Editable -or $item.Dimmed){' ['+$item.Apply+']'}else{' [RO]'}
                        $rowText=Fit ($key+' = '+$v+$suffix) $right
                        $rc=if($item.Dimmed){if($focus -eq 1 -and $index -eq $ri){$esc+'[90;46m'}else{$esc+'[90;44m'}}elseif($focus -eq 1 -and $index -eq $ri){$cyan}else{$blue}
                        [void]$sb.Append($rc+$rowText+$blue)
                    }else{[void]$sb.Append(' '*$right)}
                    [void]$sb.Append($esc+'[K')
                }
                $entry=if($items.Count){$items[$ri]}else{$null}
                $hint=Get-LfoConfigurationHint $entry ([bool]$Session) $focus
                $mark=if($Ascii){'i'}else{[string][char]0xf05a}
                [void]$sb.Append([Environment]::NewLine+$blue+(Fit ($rule*$width) $width)+$esc+'[K')
                [void]$sb.Append([Environment]::NewLine+$yellow+(Fit (' '+$mark+' '+$hint.Meaning) $width)+$esc+'[K')
                [void]$sb.Append([Environment]::NewLine+$blue+(Fit (' Action: '+$hint.Action) $width)+$esc+'[K')
                [void]$sb.Append([Environment]::NewLine+$blue+(Fit (' Effect: '+$hint.Impact) $width)+$esc+'[K')
                [void]$sb.Append([Environment]::NewLine+$blue+(Fit (' '+$status) $width)+$esc+'[K')
                $footer=if($sections[$si] -eq 'Knowledge Retrieval'){' F1 Help F2 Save F8 Test Connection F9 Check F10 Exit'}else{' F1 Help F2 Save F4 Font F5 Profiles F6 Key F9 Check F10 Exit'}
                [void]$sb.Append([Environment]::NewLine+$grey+(Fit $footer $width)+$esc+'[K'+$esc+'[0m')
                [Console]::Write($sb.ToString())
                # Resize while idle when the console exposes nonblocking key polling.
                if($canPoll){
                    $resized=$false
                    try{
                        while(-not [Console]::KeyAvailable){
                            if([Console]::WindowWidth -ne ($width+1) -or [Console]::WindowHeight -ne $height){$resized=$true;break}
                            Start-Sleep -Milliseconds 100
                        }
                    }catch{$canPoll=$false}
                    if($resized){continue}
                }
                $k=[Console]::ReadKey($true).Key
                switch($k){
                    'Tab' {$focus=1-$focus}
                    'UpArrow' {if($focus -eq 0){$si=($si+$sections.Count-1)%$sections.Count;$ri=0;$offset=0}else{$ri=Move-LfoConfigurationRow $items $ri -1}}
                    'DownArrow' {if($focus -eq 0){$si=($si+1)%$sections.Count;$ri=0;$offset=0}else{$ri=Move-LfoConfigurationRow $items $ri 1}}
                    'LeftArrow' {if($focus -eq 1 -and $items.Count){$status=UpdateValue $items[$ri] -1}}
                    'RightArrow' {if($focus -eq 1 -and $items.Count){$status=UpdateValue $items[$ri] 1}else{$focus=1}}
                    'Spacebar' {if($focus -eq 1 -and $items.Count){$status=UpdateValue $items[$ri] 1}}
                    'Enter' {if($focus -eq 0){$focus=1}else{if($items.Count){[Console]::Write($esc+'[?25h'+$esc+'[0m'+$esc+'[2J'+$esc+'[H');$status=EditValue $items[$ri];[Console]::Write($esc+'[?25l')}}}
                    'F1' {if($items.Count){ShowContextHelp $items[$ri]}}
                    'F2' {$status=DoSave}
                    'F4' {$Ascii=-not $Ascii;$status=if($Ascii){'ASCII symbols'}else{'Nerd Font symbols (requires client font)'}}
                    'F5' {[Console]::Write($esc+'[?25h'+$esc+'[0m'+$esc+'[2J'+$esc+'[H');$status=ProfileAction;[Console]::Write($esc+'[?25l')}
                    'F6' {
                        # Read-Host (especially AsSecureString) belongs on the normal console,
                        # not inside the alternate-screen ReadKey loop.
                        [Console]::Write($esc+'[0m'+$esc+'[?25h'+$esc+'[?1049l')
                        try {
                            $status=Show-LfoDeepSeekCredentialMenu -SettingsPath $Path
                            Write-Host $status
                            $null=Read-Host 'Press Enter to return to Configuration Manager'
                        } finally {
                            [Console]::Write($esc+'[?1049h'+$esc+'[?25l')
                            $lastWidth=0;$lastHeight=0
                        }
                    }
                    'F8' {if($sections[$si] -eq 'Knowledge Retrieval'){$status=Test-LfoKkmConnection $Registry $work $capabilities}}
                    'F9' {$status=DoValidate}
                    'Escape' {return $null}
                    'F10' {if($Session){try{Assert-LfoConfiguration $Registry $work;return $work}catch{$status=$_.Exception.Message}}else{return $null}}
                }
            }
        }catch{Write-Host 'Full-screen console unavailable; switching to line mode.'}
        finally{
            try{[Console]::Write($esc+'[0m'+$esc+'[?25h'+$esc+'[?1049l')}finally{
                if($null -ne $oldEncoding){[Console]::OutputEncoding=$oldEncoding}
            }
        }
    }
    while($true){
        $status=Update-KnowledgeSection
        $runtimeLabel = Get-LfoConfigurationIdentity $Registry
        Write-Host ('LFO-CONFIG | '+$runtimeLabel+' | '+$sections[$si]+' | '+$status)
        $items=@(Get-LfoConfigurationRows $Registry $work $sections[$si] $capabilities)
        for($i=0;$i -lt $items.Count;$i++){Write-Host ('{0,2} {1} = {2} [{3}]' -f ($i+1),$items[$i].DisplayLabel,(Format-LfoConfigurationDisplayValue $items[$i] (Get-LfoConfigurationValue $Registry $work $items[$i].Id)),$items[$i].Apply) -ForegroundColor $(if($items[$i].Dimmed){'DarkGray'}else{'Gray'})}
        Write-Host 'n/p section | number edit | h<number> help | s save | f profiles | k DeepSeek key | v validate | q exit | x cancel'
        if($sections[$si] -eq 'Knowledge Retrieval'){Write-Host 't Test Connection'}
        $choice=Read-Host 'Select'
        if($null -eq $choice -or $choice -eq 'x'){return $null}
        if($choice -eq 'q'){if($Session){try{Assert-LfoConfiguration $Registry $work;return $work}catch{$status=$_.Exception.Message;continue}};return $null}
        switch($choice){
            'n'{$si=($si+1)%$sections.Count}
            'p'{$si=($si+$sections.Count-1)%$sections.Count}
            's'{$status=DoSave}
            'f'{$status=ProfileAction}
            'k'{$status=Show-LfoDeepSeekCredentialMenu $Path}
            't'{if($sections[$si] -eq 'Knowledge Retrieval'){$status=Test-LfoKkmConnection $Registry $work $capabilities}}
            'v'{$status=DoValidate}
            default{
                if($choice -match '^h([0-9]+)$'){
                    $idx=[int]$Matches[1]
                    if($idx -ge 1 -and $idx -le $items.Count){
                        $h=Get-LfoConfigurationHint $items[$idx-1] ([bool]$Session) 1
                        Write-Host $h.Meaning;Write-Host $h.LongHelp;Write-Host $h.Action;Write-Host $h.Impact
                        $null=Read-Host 'Enter to return'
                    }
                }else{$idx=0;if([int]::TryParse($choice,[ref]$idx) -and $idx -ge 1 -and $idx -le $items.Count -and $items[$idx-1].Editable){$status=EditValue $items[$idx-1]}}
            }
        }
    }
}
