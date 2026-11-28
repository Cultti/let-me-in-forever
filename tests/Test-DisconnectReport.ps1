param([Parameter(Mandatory=$true)][string]$ReportZip,[Parameter(Mandatory=$true)][string]$LoginImage)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert([bool]$Condition,[string]$Message) { if(-not $Condition) { throw $Message } }
$detector=New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$buffer=New-Object IO.MemoryStream
$archive=[IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ReportZip).Path)
try {
    $entry=@($archive.Entries | Where-Object { $_.Name -eq 'screen.png' })[0]
    Assert ($null -ne $entry) 'Report screenshot missing'
    $stream=$entry.Open(); try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
} finally { $archive.Dispose() }
$buffer.Position=0
$original=New-Object Drawing.Bitmap $buffer
$loginBitmap=New-Object Drawing.Bitmap $LoginImage
try {
    $login=$detector.Analyze($loginBitmap)
    Assert ($login.Screen -eq 'Reconnect') 'Plain login was not recognized'
    foreach($size in @(@(2560,1440),@(1920,1080),@(1280,720))) {
        $image=New-Object Drawing.Bitmap($size[0],$size[1])
        $graphics=[Drawing.Graphics]::FromImage($image)
        try { $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($original,0,0,$size[0],$size[1]) }
        finally { $graphics.Dispose() }
        try {
            $screen=$detector.Analyze($image)
            Assert ($screen.Screen -eq 'Disconnected') ('Two-button disconnect was missed: '+$screen.Details)
            Assert ($screen.OkayButton.X -gt $size[0]*1290/2560.0 -and $screen.OkayButton.X -lt $size[0]*1580/2560.0 -and
                $screen.OkayButton.Y -gt $size[1]*722/1440.0 -and $screen.OkayButton.Y -lt $size[1]*770/1440.0) 'Target is not on right-hand Okay'
            Assert $screen.ReconnectButton.IsEmpty 'Reconnect behind the popup was exposed as an action'
            $flow=New-Object WowAutomation ('RP PvP','Horde')
            $null=$flow.Update($screen,0)
            $decision=$flow.Update($screen,2000)
            Assert ($decision.Action -eq 'DismissDisconnect' -and $decision.Target -eq $screen.OkayButton) 'Did not acknowledge Okay'
            $null=$flow.Update($login,4000)
            Assert ($flow.Update($login,6000).Action -eq 'Reconnect') 'Okay did not lead to normal reconnect'
            "Two-button disconnect recognized at $($size[0])x$($size[1]); targets Okay, then Reconnect."
        } finally { $image.Dispose() }
    }
    $disconnect=$detector.Analyze($original)
    $flow=New-Object WowAutomation ('RP PvP','Horde')
    $null=$flow.Update($login,0); $null=$flow.Update($login,2000)
    $loading=New-Object WowDetectionResult; $loading.Available=$true; $loading.Screen='ModalWaiting'
    $null=$flow.Update($loading,4000); $null=$flow.Update($loading,24000)
    $null=$flow.Update($disconnect,26000)
    Assert ($flow.Update($disconnect,28000).Action -eq 'DismissDisconnect') 'Disconnect near loading deadline was timed out'
    $null=$flow.Update($login,30000)
    Assert ($flow.Update($login,32000).Action -eq 'Reconnect') 'Did not retry after interrupted reconnect'
    $selection=New-Object WowDetectionResult; $selection.Available=$true; $selection.Screen='CharacterSelection'
    $null=$flow.Update($selection,34000)
    Assert ($flow.Update($selection,36000).Action -eq 'OpenRuleset') 'Reconnect did not resume configured ruleset recovery'
    'Disconnect during reconnect loading cancels the loading deadline and follows the normal recovery path.'

    # Keep Help visible but remove the Okay letters. It must not click Help or a blank button.
    $missingOkay=[Drawing.Bitmap]$original.Clone()
    $graphics=[Drawing.Graphics]::FromImage($missingOkay)
    $brush=New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(100,0,0))
    try { $graphics.FillRectangle($brush,1390,730,95,29) }
    finally { $graphics.Dispose(); $brush.Dispose() }
    try { Assert ($detector.Analyze($missingOkay).Screen -eq 'ModalWaiting') 'Help/blank button was mistaken for Okay' }
    finally { $missingOkay.Dispose() }
    $other=[Drawing.Bitmap]$original.Clone()
    $graphics=[Drawing.Graphics]::FromImage($other)
    try { $graphics.FillRectangle([Drawing.Brushes]::Black,944,670,436,39) }
    finally { $graphics.Dispose() }
    try { Assert ($detector.Analyze($other).Screen -eq 'ModalWaiting') 'An unrecognized message was auto-acknowledged as a disconnect' }
    finally { $other.Dispose() }
    'Help-button and unknown-message rejection passed. No game input sent.'
} finally { $original.Dispose(); $loginBitmap.Dispose(); $buffer.Dispose() }
