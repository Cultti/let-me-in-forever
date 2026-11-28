param([Parameter(Mandatory = $true)][string]$ReportZip)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -Path (Join-Path $PSScriptRoot '../src/WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
function Assert([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
$detector = New-Object WowDetector (Join-Path $PSScriptRoot '../src/assets')
$buffer = New-Object IO.MemoryStream
$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ReportZip).Path)
try {
    $entry = @($archive.Entries | Where-Object { $_.Name -eq 'screen.png' })[0]
    Assert ($null -ne $entry) 'Report has no screenshot'
    $stream = $entry.Open()
    try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
} finally { $archive.Dispose() }
$buffer.Position = 0
$original = New-Object Drawing.Bitmap $buffer
try {
    foreach ($size in @(@(2560,1440), @(1920,1080), @(1280,720))) {
        $frame = New-Object Drawing.Bitmap($size[0],$size[1])
        $graphics = [Drawing.Graphics]::FromImage($frame)
        try { $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear; $graphics.DrawImage($original,0,0,$size[0],$size[1]) }
        finally { $graphics.Dispose() }
        try {
            $result = $detector.Analyze($frame)
            Assert ($result.Screen -eq 'CharacterListLoading') ('Reported loading overlay was not recognized: ' + $result.Details)
            $flow = New-Object WowAutomation ('RP PvP','Alliance')
            Assert ($flow.Update($result,0).Action -eq 'Wait' -and $flow.Update($result,2000).Action -eq 'Wait') 'Loading overlay caused input'
            "Reported retrieving-character-list frame recognized at $($size[0])x$($size[1]); no input allowed."
        } finally { $frame.Dispose() }
    }
    $loading = $detector.Analyze($original)
    $flow = New-Object WowAutomation ('RP PvP','Alliance')
    function Screen([string]$Name) { $frame = New-Object WowDetectionResult; $frame.Available=$true; $frame.Screen=$Name; return $frame }
    $ruleset = Screen 'Ruleset'
    $ruleset.RpPvpSelected=$true; $ruleset.RulesetConfirmEnabled=$true
    $ruleset.SelectButton=New-Object Drawing.Point(2396,1390)
    $selection=Screen 'CharacterSelection'
    $selection.RulesetButton=New-Object Drawing.Point(1438,38)
    $selection.CreateCharacterButton=New-Object Drawing.Point(2250,1308)
    $race=Screen 'RaceSelection'; $race.AllianceSelected=$true
    $appearance=Screen 'Creation'; $appearance.NamesVisible=$true

    $null=$flow.Update($ruleset,0)
    Assert ($flow.Update($ruleset,2000).Action -eq 'ConfirmRuleset') 'Ruleset was not confirmed'
    Assert ($flow.Update($selection,4000).Action -eq 'Wait') 'Character selection did not require confirmation'
    $decision=$flow.Update($selection,6000)
    Assert ($decision.Action -eq 'CreateCharacter' -and $decision.Target -eq $selection.CreateCharacterButton) 'Did not click Create Character after choosing ruleset'
    Assert ($flow.Update($loading,8000).Action -eq 'Wait') 'Loading caused a click'
    $null=$flow.Update($race,10000)
    Assert ($flow.Update($race,12000).Action -eq 'Customize') 'Creation did not resume after loading'
    $null=$flow.Update($appearance,14000)
    Assert ($flow.Update($appearance,16000).Action -eq 'FillNames') 'Names were not filled'
    Assert ($flow.Update($appearance,18000).Action -eq 'Finish') 'Finish was not clicked'
    Assert ($flow.Update($loading,20000).Action -eq 'Wait') 'Post-Finish loading caused input'
    Assert ($flow.Update($selection,22000).Action -eq 'Wait') 'A single roster frame was accepted as terminal'
    Assert ($flow.Update($selection,24000).Action -eq 'Wait') 'Two roster frames were accepted as terminal'
    Assert ($flow.Update($selection,26000).Action -eq 'StopAfterCreation') 'Post-Finish roster did not stop the workflow'
    Assert ($flow.Update($selection,28000).Action -eq 'StopAfterCreation') 'Post-Finish roster restarted creation'
    'Confirm ruleset -> Create Character -> Customize -> names -> Finish -> loading -> roster -> stop passed.'

    # Losing the creation screen before Finish must still recover rather than report completion.
    $flow=New-Object WowAutomation ('RP PvP','Alliance')
    $null=$flow.Update($ruleset,0); $null=$flow.Update($ruleset,2000)
    $null=$flow.Update($race,4000); $null=$flow.Update($race,6000)
    $null=$flow.Update($appearance,8000); $null=$flow.Update($appearance,10000)
    $unknown=Screen 'Unknown'
    $null=$flow.Update($unknown,12000)
    $null=$flow.Update($selection,14000)
    Assert ($flow.Update($selection,16000).Action -eq 'OpenRuleset') 'Pre-Finish interruption was incorrectly treated as completion'
    $flow=New-Object WowAutomation ('RP PvP','Alliance')
    $null=$flow.Update($selection,0)
    Assert ($flow.Update($selection,2000).Action -eq 'OpenRuleset') 'A roster on startup was incorrectly treated as completion'
    'Startup and pre-Finish interruption still recover; no game input sent.'
} finally { $original.Dispose(); $buffer.Dispose() }
