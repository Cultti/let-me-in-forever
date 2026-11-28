param([Parameter(Mandatory=$true)][string]$PopupImage)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert([bool]$Condition,[string]$Message) { if(-not $Condition) { throw $Message } }
$detector=New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$original=New-Object Drawing.Bitmap $PopupImage
try {
    foreach($size in @(@(2559,1439),@(2560,1440),@(1920,1080),@(1280,720))) {
        $image=New-Object Drawing.Bitmap($size[0],$size[1])
        $graphics=[Drawing.Graphics]::FromImage($image)
        try { $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($original,0,0,$size[0],$size[1]) }
        finally { $graphics.Dispose() }
        try {
            $result=$detector.Analyze($image)
            Assert ($result.Screen -eq 'FactionUnavailable' -and $result.ReconnectButton.IsEmpty) ('Faction denial was not distinguished from Reconnect: '+$result.Details)
            Assert ([Math]::Abs($result.OkayButton.X-$size[0]/2) -lt 15 -and [Math]::Abs($result.OkayButton.Y-$size[1]*763/1439.0) -lt 15) 'Wrong Okay target'
            "Faction denial recognized at $($size[0])x$($size[1]); never classified as Reconnect."
        } finally { $image.Dispose() }
    }
    $popup=$detector.Analyze($original)
    $clear=[Drawing.Bitmap]$original.Clone()
    $graphics=[Drawing.Graphics]::FromImage($clear)
    try { $graphics.FillRectangle([Drawing.Brushes]::DarkSlateGray,876,632,808,176) }
    finally { $graphics.Dispose() }
    try {
        $creation=$detector.Analyze($clear)
        Assert ($creation.Screen -eq 'Creation' -and $creation.NamesVisible) ('Dismissed popup did not stay on creation: '+$creation.Details)
    } finally { $clear.Dispose() }
    $flow=New-Object WowAutomation ('RP PvP','Horde')
    $rules=New-Object WowDetectionResult
    $rules.Available=$true; $rules.Screen='Ruleset'; $rules.RpPvpSelected=$true; $rules.RulesetConfirmEnabled=$true; $rules.SelectButton=New-Object Drawing.Point(100,100)
    $null=$flow.Update($rules,0); $null=$flow.Update($rules,2000)
    $race=New-Object WowDetectionResult; $race.Available=$true; $race.Screen='RaceSelection'; $race.HordeSelected=$true
    $null=$flow.Update($race,4000); $null=$flow.Update($race,6000)
    $null=$flow.Update($creation,8000)
    Assert ($flow.Update($creation,10000).Action -eq 'FillNames') 'Initial name preparation failed'
    Assert ($flow.Update($creation,12000).Action -eq 'Finish') 'Initial Finish failed'
    $now=14000L
    for($cycle=0;$cycle -lt 10;$cycle++) {
        Assert ($flow.Update($popup,$now).Action -eq 'Wait') 'Popup should require confirmation'
        $decision=$flow.Update($popup,($now+2000))
        Assert ($decision.Action -eq 'DismissFactionUnavailable' -and $decision.Target -eq $popup.OkayButton) 'Faction error did not dismiss locally'
        Assert ($flow.Update($creation,($now+4000)).Action -eq 'Wait') 'Creation return should require confirmation'
        Assert ($flow.Update($creation,($now+6000)).Action -eq 'AllowRetryFinish') 'Retry navigated away, refilled names, or hit a global attempt limit'
        $now+=8000
    }
    'Ten denial/dismiss/retry cycles preserve the creation context without backtracking or refilling names.'
    $unavailable=New-Object WowDetectionResult
    $null=$flow.Update($unavailable,$now)
    $null=$flow.Update($creation,($now+2000))
    Assert ($flow.Update($creation,($now+4000)).Action -eq 'AllowRetryFinish') 'Losing focus discarded the local retry context'
    $selection=New-Object WowDetectionResult; $selection.Available=$true; $selection.Screen='CharacterSelection'
    $null=$flow.Update($selection,($now+6000)); $null=$flow.Update($selection,($now+8000))
    Assert ($flow.Update($selection,($now+10000)).Action -eq 'StopAfterCreation') 'Successful return to roster restarted the full path'

    # A fresh app started on the known denial adopts that creation context and prepares configured names.
    $flow=New-Object WowAutomation ('RP PvP','Horde')
    $null=$flow.Update($popup,0)
    Assert ($flow.Update($popup,2000).Action -eq 'DismissFactionUnavailable') 'Could not resume from an already-open denial'
    $null=$flow.Update($creation,4000)
    Assert ($flow.Update($creation,6000).Action -eq 'FillNames') 'Starting on a denial navigated back instead of preparing names locally'
    Assert ($flow.Update($creation,8000).Action -eq 'Finish') 'Locally resumed creation did not reach Finish'
    $disconnected=New-Object WowDetectionResult; $disconnected.Available=$true; $disconnected.Screen='Disconnected'; $disconnected.OkayButton=New-Object Drawing.Point(100,100)
    $null=$flow.Update($disconnected,10000)
    Assert ($flow.Update($disconnected,12000).Action -eq 'DismissDisconnect') 'A real disconnect was confused with the faction error'
    $reconnect=New-Object WowDetectionResult; $reconnect.Available=$true; $reconnect.Screen='Reconnect'; $reconnect.ReconnectButton=New-Object Drawing.Point(100,100)
    $null=$flow.Update($reconnect,14000); $null=$flow.Update($reconnect,16000)
    $null=$flow.Update($selection,18000)
    Assert ($flow.Update($selection,20000).Action -eq 'OpenRuleset') 'A real disconnect incorrectly retained the local faction-retry context'

    # Remove the distinctive denial sentence: a different popup must never be auto-dismissed as this one.
    $other=[Drawing.Bitmap]$original.Clone()
    $graphics=[Drawing.Graphics]::FromImage($other)
    try { $graphics.FillRectangle([Drawing.Brushes]::Black,950,652,670,80) }
    finally { $graphics.Dispose() }
    try {
        $result=$detector.Analyze($other)
        Assert ($result.Screen -ne 'FactionUnavailable' -and $result.Screen -ne 'Reconnect') 'Unrecognized creation popup was treated as a known denial or login'
    } finally { $other.Dispose() }
    'Faction retry and lookalike rejection passed. No game input sent.'
} finally { $original.Dispose() }
