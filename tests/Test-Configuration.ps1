$ErrorActionPreference = 'Stop'
$testRoot = Join-Path $PSScriptRoot ('.test-configuration-' + [Guid]::NewGuid().ToString('N'))
$childPath = Join-Path $PSScriptRoot ('../src/.configuration-check-' + [Guid]::NewGuid().ToString('N') + '.ps1')
$checks = @'
function Assert([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
if ($CheckReload) {
    Assert ($rulesetChoice.SelectedItem -eq 'RP PvP' -and $factionChoice.SelectedItem -eq 'Alliance') 'Profile did not reload'
    Assert ($mainName.Text -eq 'Changedmain' -and $secondaryName.Text -eq 'Examplesecond') 'Names did not reload'
    Assert ($minWait.Value -eq [decimal]1.2 -and $maxWait.Value -eq [decimal]3.4) 'Wait range did not reload'
    'Saved settings reloaded correctly.'
} else {
    $null = $form.Handle
    Assert ($form.Text -match 'v\d+(\.\d+)*$') 'App version is missing from the window title'
    $tick = [System.Windows.Forms.Timer].GetMethod('OnTick',[Reflection.BindingFlags]'Instance,NonPublic')
    $candidate = New-Object LmifUpdate
    $candidate.Manifest = New-Object LmifManifest
    $candidate.Manifest.Version = '21.0.0'
    $completed = New-Object 'System.Threading.Tasks.TaskCompletionSource[LmifUpdate]'
    $completed.SetResult($candidate)
    $script:updateTask = $completed.Task
    $tick.Invoke($updateTimer,@([EventArgs]::Empty)) | Out-Null
    Assert ($updateButton.Enabled -and $updateButton.Text -eq 'Update to 21.0.0 and restart') 'New version was not offered'
    $completed = New-Object 'System.Threading.Tasks.TaskCompletionSource[LmifUpdate]'
    $completed.SetResult($null)
    $script:updateTask = $completed.Task
    $tick.Invoke($updateTimer,@([EventArgs]::Empty)) | Out-Null
    Assert ($null -eq $script:availableUpdate -and $updateButton.Text -eq 'Check for updates') 'Latest version state incorrect'
    $failed = New-Object 'System.Threading.Tasks.TaskCompletionSource[LmifUpdate]'
    $failed.SetException((New-Object Exception('PRIVATE_NETWORK_ERROR_SENTINEL')))
    $script:updateTask = $failed.Task
    $tick.Invoke($updateTimer,@([EventArgs]::Empty)) | Out-Null
    Assert ($updateButton.Enabled -and $updateStatus.Text -eq 'Could not check or verify updates. Try again later.') 'Update check failure was not handled safely'
    $failedDownload = New-Object 'System.Threading.Tasks.TaskCompletionSource[string]'
    $failedDownload.SetException((New-Object Exception('PRIVATE_DOWNLOAD_ERROR_SENTINEL')))
    $script:prepareUpdateTask = $failedDownload.Task
    $script:updating = $true
    $tick.Invoke($updateTimer,@([EventArgs]::Empty)) | Out-Null
    Assert (-not $script:updating -and $start.Enabled -and $updateButton.Enabled) 'Failed download did not restore controls'
    foreach ($control in $form.Controls) {
        Assert ($control.Left -ge 0 -and $control.Top -ge 0 -and $control.Right -le $form.ClientSize.Width -and $control.Bottom -le $form.ClientSize.Height) 'A control exceeds the window bounds'
    }
    foreach ($selectedRuleset in @('PvP','RP PvP')) {
        foreach ($selectedFaction in @('Horde','Alliance')) {
            $flow = New-Object WowAutomation ($selectedRuleset,$selectedFaction)
            $frame = New-Object WowDetectionResult
            $frame.Available = $true
            $frame.Screen = 'Ruleset'
            $frame.PvpCard = New-Object Drawing.Point(111,222)
            $frame.RpPvpCard = New-Object Drawing.Point(333,444)
            $frame.PvpSelected = $selectedRuleset -ne 'PvP'
            $frame.RpPvpSelected = $selectedRuleset -ne 'RP PvP'
            $frame.RulesetConfirmEnabled = $true
            $frame.SelectButton = New-Object Drawing.Point(500,600)
            $null = $flow.Update($frame,0)
            $decision = $flow.Update($frame,2000)
            $expected = if ($selectedRuleset -eq 'PvP') { $frame.PvpCard } else { $frame.RpPvpCard }
            Assert ($decision.Action -eq 'ChooseRuleset' -and $decision.Target -eq $expected) 'Wrong ruleset card chosen'
            $frame.PvpSelected = $selectedRuleset -eq 'PvP'
            $frame.RpPvpSelected = $selectedRuleset -eq 'RP PvP'
            Assert ($flow.Update($frame,4000).Action -eq 'ConfirmRuleset') 'Selected ruleset was not confirmed'
            $frame.Screen = 'RaceSelection'
            $frame.HordeSelected = $selectedFaction -ne 'Horde'
            $frame.AllianceSelected = $selectedFaction -ne 'Alliance'
            $frame.HordeRace = New-Object Drawing.Point(101,201)
            $frame.AllianceRace = New-Object Drawing.Point(301,401)
            $null = $flow.Update($frame,6000)
            $decision = $flow.Update($frame,8000)
            $expected = if ($selectedFaction -eq 'Horde') { $frame.HordeRace } else { $frame.AllianceRace }
            Assert ($decision.Action -eq 'ChooseFaction' -and $decision.Target -eq $expected) 'Wrong faction portrait chosen'
            $frame.HordeSelected = $selectedFaction -eq 'Horde'
            $frame.AllianceSelected = $selectedFaction -eq 'Alliance'
            Assert ($flow.Update($frame,10000).Action -eq 'Customize') 'Selected faction was not accepted'
            $frame.Screen = 'Creation'
            $null = $flow.Update($frame,12000)
            Assert ($flow.Update($frame,14000).Action -eq 'FillNames') 'Names were not filled after applying profile'
            $frame.NamesVisible = $true
            Assert ($flow.Update($frame,16000).Action -eq 'Finish') 'Finish was not chosen'
            Assert ($flow.Update($frame,18000).Action -eq 'AllowEnter') 'Configured profile did not reach timed Enter'
            "Profile flow passed: $selectedRuleset / $selectedFaction"
        }
    }
    $flow = New-Object WowAutomation ('RP PvP','Alliance')
    $frame = New-Object WowDetectionResult
    $frame.Available = $true; $frame.Screen = 'Creation'
    $null = $flow.Update($frame,0)
    Assert ($flow.Update($frame,2000).Action -eq 'BackToRace') 'Starting mid-creation bypassed profile selection'
    $frame.Screen = 'RaceSelection'
    $null = $flow.Update($frame,4000)
    Assert ($flow.Update($frame,6000).Action -eq 'BackToSelection') 'Starting at race selection bypassed ruleset selection'

    $rulesetChoice.SelectedItem='RP PvP'; $factionChoice.SelectedItem='Alliance'
    $mainName.Text='Examplemain'; $secondaryName.Text='Examplesecond'
    $minWait.Value=[decimal]1.2; $maxWait.Value=[decimal]3.4
    $script:settingsPath=Join-Path $TestRoot 'settings.json'
    $settings=Save-AppSettings
    $mainName.Text='Changedmain'
    $settings=Save-AppSettings
    $saved=Get-Content -LiteralPath $script:settingsPath -Raw | ConvertFrom-Json
    Assert ($saved.MainName -eq 'Changedmain' -and $saved.Ruleset -eq 'RP PvP' -and $saved.Faction -eq 'Alliance') 'Atomic settings save failed'

    $script:diagnosticsRoot=Join-Path $TestRoot 'diagnostics'
    $script:diagnostics=New-Object WowDiagnostics ($script:diagnosticsRoot,($settings | ConvertTo-Json))
    $script:diagnostics.Log('Test','history-before-unknown')
    $blank=New-Object Drawing.Bitmap(640,360)
    try { $unknown=$script:detector.Analyze($blank) } finally { $blank.Dispose() }
    Assert ($unknown.Screen -eq 'Unknown' -and $unknown.UnknownPng.Length -gt 0) 'Unknown frame was not retained'
    $metadata=@{Settings=$settings;Details=$unknown.Details;CapturedUtc=$unknown.CapturedUtc.ToString('o')} | ConvertTo-Json -Depth 4
    # Deliberately include private-looking values to prove caller metadata is discarded.
    $metadata=@{Settings=$settings;Account='PRIVATE_ACCOUNT_SENTINEL';Path='C:\Users\PRIVATE_USER_SENTINEL\secret';ProcessId=987654;CapturedUtc='PRIVATE_TIME_SENTINEL'} | ConvertTo-Json -Depth 4
    $incident=$script:diagnostics.SaveUnknown($unknown,$metadata)
    Assert (Test-Path -LiteralPath (Join-Path $incident 'screen.png')) 'Unknown screenshot missing'
    Assert ([Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $incident 'screen.png'))) -eq [Convert]::ToBase64String($unknown.UnknownPng)) 'Unknown screenshot differs from captured client frame'
    $details=Get-Content -LiteralPath (Join-Path $incident 'details.json') -Raw | ConvertFrom-Json
    Assert ($details.FrameWidth -eq 640 -and $details.FrameHeight -eq 360) 'Debug frame dimensions missing'
    Assert ($null -eq $details.Settings) 'Private settings leaked into diagnostics'
    Assert ((Get-Content -LiteralPath (Join-Path $incident 'events-until-capture.log') -Raw).Contains('history-before-unknown')) 'History missing from incident'
    Assert ($null -eq $script:diagnostics.SaveUnknown($unknown,$metadata)) 'Duplicate screen generated repeated incidents'
    $script:diagnostics.ObserveKnown()
    $second=$script:diagnostics.SaveUnknown($unknown,$metadata)
    Assert ($second -ne $incident -and (Test-Path -LiteralPath $second)) 'A new encounter was not saved'
    $script:diagnostics.Log('Test','history-after-unknown')
    $unknown.Screen='ModalWaiting'
    $timeout=$script:diagnostics.SaveTimeout($unknown,'{"Reason":"60-second loading timeout"}')
    Assert ((Split-Path -Leaf $timeout).StartsWith('timeout-') -and (Test-Path -LiteralPath (Join-Path $timeout 'screen.png'))) 'Timeout screenshot report was not saved'
    $timeoutDetails=Get-Content -LiteralPath (Join-Path $timeout 'details.json') -Raw | ConvertFrom-Json
    Assert ($timeoutDetails.Reason -eq '60-second loading timeout') 'Timeout reason missing from report'
    $zip=Export-DiagnosticsBundle
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive=[IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($entry in $archive.Entries) {
            Assert ($entry.Name -ne 'settings.json') 'Export includes private settings'
            if ($entry.Name -eq 'screen.png') {
                $stream=$entry.Open(); $buffer=New-Object IO.MemoryStream
                try {
                    $stream.CopyTo($buffer)
                    Assert ([Convert]::ToBase64String($buffer.ToArray()) -eq [Convert]::ToBase64String($unknown.UnknownPng)) 'Export screenshot differs from captured client frame'
                } finally { $stream.Dispose(); $buffer.Dispose() }
                continue
            }
            if ($entry.Length -eq 0) { continue }
            $entryReader=New-Object IO.StreamReader($entry.Open())
            try {
                $text=$entryReader.ReadToEnd()
                foreach ($secret in @('Changedmain','Examplesecond','PRIVATE_ACCOUNT_SENTINEL','PRIVATE_USER_SENTINEL','PRIVATE_TIME_SENTINEL','ProcessId','MainName','SecondaryName',$PSScriptRoot)) {
                    Assert (-not $text.Contains($secret)) 'Private value leaked into export'
                }
            } finally { $entryReader.Dispose() }
        }
        $screens=@($archive.Entries | Where-Object { $_.FullName.EndsWith('/screen.png') -or $_.FullName.EndsWith('\screen.png') })
        Assert ($screens.Count -eq 3) 'Export is missing unknown/timeout screenshots'
        $log=@($archive.Entries | Where-Object { $_.Name -eq 'session.log' })[0]
        $reader=New-Object IO.StreamReader($log.Open())
        try { $contents=$reader.ReadToEnd(); Assert ($contents.Contains('history-before-unknown') -and $contents.Contains('history-after-unknown')) 'Export is missing session history' } finally { $reader.Dispose() }
    } finally { $archive.Dispose() }
    'Settings persistence, exact client screenshots, text-log privacy, deduplication and ZIP export passed.'
    $rulesetChoice.Enabled=$false; $factionChoice.Enabled=$false
    Stop-Pressing
    Assert ($rulesetChoice.Enabled -and $factionChoice.Enabled -and $exportDiagnostics.Enabled) 'Stop did not restore configuration/export controls'
}
$timer.Stop(); $timer.Dispose(); $updateTimer.Stop(); $updateTimer.Dispose(); $script:watch.Stop()
'Startup and configuration checks passed. No game input sent.'
'@
try {
    [IO.Directory]::CreateDirectory($testRoot) | Out-Null
    $source=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '../src/LetMeInForever.ps1'))
    $source=$source.Replace('$script:appRoot = Split-Path -Parent $PSScriptRoot','$script:appRoot = $TestRoot')
    $source=$source.Replace('if (-not (Confirm-BanRisk)) { return }','')
    $source=$source.Replace('[System.Windows.Forms.Application]::Run($form)',$checks)
    $source='param([string]$TestRoot,[switch]$CheckReload)' + "`r`n" + $source
    [IO.File]::WriteAllText($childPath,$source,[Text.Encoding]::ASCII)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $childPath -TestRoot $testRoot
    if ($LASTEXITCODE -ne 0) { throw 'Configuration/diagnostic checks failed' }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $childPath -TestRoot $testRoot -CheckReload
    if ($LASTEXITCODE -ne 0) { throw 'Settings reload check failed' }
} finally {
    Remove-Item -LiteralPath $childPath -ErrorAction SilentlyContinue
    $workspace=[IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\') + '\'
    $absolute=[IO.Path]::GetFullPath($testRoot)
    if (-not $absolute.StartsWith($workspace,[StringComparison]::OrdinalIgnoreCase)) { throw 'Test cleanup target is outside the workspace' }
    Remove-Item -LiteralPath $absolute -Recurse -Force -ErrorAction SilentlyContinue
}
