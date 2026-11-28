param([Parameter(Mandatory = $true)][string]$LoginImage,[Parameter(Mandatory = $true)][string]$DisconnectImage,[string]$CreationImage)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert([bool]$Condition,[string]$Message) { if(-not $Condition) { throw $Message } }
$detector=New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$login=New-Object Drawing.Bitmap $LoginImage
$disconnect=New-Object Drawing.Bitmap $DisconnectImage
try {
    foreach($source in @(@('Reconnect',$login),@('Disconnected',$disconnect))) {
        foreach($size in @(@(2559,1439),@(1920,1080),@(1280,720))) {
            $frame=New-Object Drawing.Bitmap($size[0],$size[1])
            $graphics=[Drawing.Graphics]::FromImage($frame)
            try { $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($source[1],0,0,$size[0],$size[1]) }
            finally { $graphics.Dispose() }
            try {
                $result=$detector.Analyze($frame)
                Assert ($result.Screen -eq $source[0]) ("Expected {0} at {1}x{2}, got {3}: {4}" -f $source[0],$size[0],$size[1],$result.Screen,$result.Details)
                $target=if($source[0] -eq 'Reconnect') { $result.ReconnectButton } else { $result.OkayButton }
                $expectedY=if($source[0] -eq 'Reconnect') { 720/1439.0 } else { 763/1439.0 }
                Assert ([Math]::Abs($target.X-$size[0]/2) -lt 15 -and [Math]::Abs($target.Y-$size[1]*$expectedY) -lt 15) 'Recovery target is not on the requested button'
                "$($source[0]) recognized at $($size[0])x$($size[1]); correct button target."
            } finally { $frame.Dispose() }
        }
    }

    $modal=[Drawing.Bitmap]$disconnect.Clone()
    $graphics=[Drawing.Graphics]::FromImage($modal)
    try { $graphics.FillRectangle([Drawing.Brushes]::Black,899,653,761,133) }
    finally { $graphics.Dispose() }
    try {
        $waiting=$detector.Analyze($modal)
        Assert ($waiting.Screen -eq 'ModalWaiting' -and $waiting.UnknownPng.Length -gt 0) ('Buttonless popup not recognized: '+$waiting.Details)
        if($CreationImage) {
            $creation=New-Object Drawing.Bitmap $CreationImage
            $graphics=[Drawing.Graphics]::FromImage($creation)
            try { $graphics.DrawImage($modal,(New-Object Drawing.Rectangle(876,632,808,176)),(New-Object Drawing.Rectangle(876,632,808,176)),[Drawing.GraphicsUnit]::Pixel) }
            finally { $graphics.Dispose() }
            try { Assert ($detector.Analyze($creation).Screen -eq 'ModalWaiting') 'Creation controls were recognized through a blocking modal' }
            finally { $creation.Dispose() }
        }
    } finally { $modal.Dispose() }
    'Buttonless modal blocks creation controls and retains a diagnostic screenshot.'

    $disconnected=$detector.Analyze($disconnect)
    $reconnect=$detector.Analyze($login)
    $flow=New-Object WowAutomation ('RP PvP','Alliance')
    Assert ($flow.Update($disconnected,0).Action -eq 'Wait') 'Disconnect did not require confirmation'
    $decision=$flow.Update($disconnected,2000)
    Assert ($decision.Action -eq 'DismissDisconnect' -and $decision.Target -eq $disconnected.OkayButton) 'Did not click Okay first'
    $null=$flow.Update($reconnect,4000)
    $decision=$flow.Update($reconnect,6000)
    Assert ($decision.Action -eq 'Reconnect' -and $decision.Target -eq $reconnect.ReconnectButton) 'Did not click Reconnect after Okay'
    $selection=New-Object WowDetectionResult; $selection.Available=$true; $selection.Screen='CharacterSelection'
    $null=$flow.Update($waiting,8000)
    $null=$flow.Update($selection,10000)
    Assert ($flow.Update($selection,12000).Action -eq 'OpenRuleset') 'Reconnect did not return to ruleset selection'

    foreach($state in @('Unknown','CharacterListLoading','ModalWaiting')) {
        $frame=New-Object WowDetectionResult; $frame.Available=$true; $frame.Screen=$state
        $flow=New-Object WowAutomation
        Assert ($flow.Update($frame,0).Action -eq 'Wait') 'Wait state caused input'
        Assert ($flow.Update($frame,30000).Action -eq 'Wait') 'Old 30-second limit is still active'
        Assert ($flow.Update($frame,59999).Action -eq 'Wait') 'Timeout fired before 60 seconds'
        Assert ($flow.Update($frame,60000).Action -eq 'StopTimeout') '60-second timeout did not stop automation'
        Assert ($flow.Update($selection,62000).Action -eq 'StopTimeout') 'Timed-out workflow resumed without Start'
    }
    $flow=New-Object WowAutomation
    $unknown=New-Object WowDetectionResult; $unknown.Available=$true; $unknown.Screen='Unknown'
    $null=$flow.Update($waiting,0)
    $null=$flow.Update($unknown,59000)
    Assert ($flow.Update($waiting,60000).Action -eq 'StopTimeout') 'Changing unknown/loading states restarted the deadline'
    $flow=New-Object WowAutomation
    $null=$flow.Update($waiting,0)
    $null=$flow.Update($selection,10000)
    $null=$flow.Update($selection,12000)
    Assert ($flow.Update($waiting,70000).Action -eq 'Wait') 'A confirmed recognized screen did not reset the deadline'
    $flow=New-Object WowAutomation
    $null=$flow.Update($waiting,0)
    $unavailable=New-Object WowDetectionResult
    $null=$flow.Update($unavailable,25000)
    Assert ($flow.Update($waiting,65000).Action -eq 'Wait') 'Time away from WoW incorrectly caused a timeout'
    Assert ($flow.Update($waiting,124999).Action -eq 'Wait') 'Refocused wait ended before 60 seconds'
    Assert ($flow.Update($waiting,125000).Action -eq 'StopTimeout') 'Waiting did not restart after refocusing'

    # An explicit disconnect after Finish must recover, not trigger the roster completion stop.
    $flow=New-Object WowAutomation ('RP PvP','Alliance')
    $frame=New-Object WowDetectionResult; $frame.Available=$true; $frame.Screen='Ruleset'; $frame.RpPvpSelected=$true; $frame.RulesetConfirmEnabled=$true; $frame.SelectButton=New-Object Drawing.Point(2396,1390)
    $null=$flow.Update($frame,0); $null=$flow.Update($frame,2000)
    $frame.Screen='RaceSelection'; $frame.AllianceSelected=$true
    $null=$flow.Update($frame,4000); $null=$flow.Update($frame,6000)
    $frame.Screen='Creation'; $frame.NamesVisible=$true
    $null=$flow.Update($frame,8000); $null=$flow.Update($frame,10000); $null=$flow.Update($frame,12000)
    $null=$flow.Update($disconnected,14000)
    Assert ($flow.Update($disconnected,16000).Action -eq 'DismissDisconnect') 'Post-Finish disconnect was not dismissed'
    $null=$flow.Update($reconnect,18000); $null=$flow.Update($reconnect,20000)
    $null=$flow.Update($selection,22000)
    Assert ($flow.Update($selection,24000).Action -eq 'OpenRuleset') 'Post-Finish disconnect incorrectly stopped as successful creation'
    'Okay -> Reconnect -> ruleset recovery, 60-second deadlines, progress resets, focus pauses and post-Finish disconnect recovery passed. No game input sent.'
} finally { $login.Dispose(); $disconnect.Dispose() }
