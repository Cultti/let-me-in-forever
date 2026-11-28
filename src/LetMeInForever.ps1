$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
function Confirm-BanRisk {
    $message = "This app automates World of Warcraft input and is against the game's Terms of Service. Using it may get your account suspended or permanently banned.`n`nThis app was created with AI and may break or perform unintended actions. Use it entirely at your own risk.`n`nDo you understand and accept these risks? Yes opens the app. No exits."
    return ([System.Windows.Forms.MessageBox]::Show(
        $message, 'Let Me In Forever - Accept ban risk',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    ) -eq [System.Windows.Forms.DialogResult]::Yes)
}
if (-not (Confirm-BanRisk)) { return }
$script:appRoot = Split-Path -Parent $PSScriptRoot
Add-Type -Path (Join-Path $PSScriptRoot 'UpdateClient.cs') -ReferencedAssemblies System.Core,System.Web.Extensions,System.IO.Compression,System.IO.Compression.FileSystem
$script:appVersion = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'version.txt')).Trim()
$null = [LmifUpdates]::ParseVersion($script:appVersion)
$script:updatePublicKey = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'update-public-key.xml'))
try { $script:instanceLock = [LmifUpdates]::AcquireInstance($script:appRoot) }
catch {
    [System.Windows.Forms.MessageBox]::Show('Another app instance or update is already running. Close it before opening this copy.','Let Me In Forever') | Out-Null
    return
}
Add-Type -Path (Join-Path $PSScriptRoot 'WowDetection.cs') -ReferencedAssemblies System.Drawing,System.Core
[WowDiagnostics]::AppVersion = $script:appVersion
[WowDetector]::SetProcessDPIAware() | Out-Null
$script:detector = New-Object WowDetector (Join-Path $PSScriptRoot 'assets')
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class EnterHotkey {
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool PostMessage(IntPtr window, uint message, IntPtr key, IntPtr flags);
}
'@

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Let Me In Forever v' + $script:appVersion
$form.ClientSize = New-Object System.Drawing.Size(420, 695)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$description = New-Object System.Windows.Forms.Label
$description.Text = "Creates a character using your ruleset, faction and name.`nRecovers through Ruleset > Customize."
$description.SetBounds(20, 18, 385, 50)
$form.Controls.Add($description)

$status = New-Object System.Windows.Forms.Label
$status.Text = 'Stopped'
$status.SetBounds(20, 82, 385, 30)
$form.Controls.Add($status)

$detection = New-Object System.Windows.Forms.Label
$detection.Text = 'Auto-stop: ready. Keep WoW visible and focused.'
$detection.SetBounds(20, 115, 385, 38)
$form.Controls.Add($detection)

$rulesetLabel = New-Object System.Windows.Forms.Label
$rulesetLabel.Text = 'Ruleset:'
$rulesetLabel.SetBounds(20, 164, 65, 25)
$form.Controls.Add($rulesetLabel)
$rulesetChoice = New-Object System.Windows.Forms.ComboBox
$rulesetChoice.DropDownStyle = 'DropDownList'
$rulesetChoice.Items.AddRange(@('PvP','RP PvP'))
$rulesetChoice.SelectedIndex = 0
$rulesetChoice.SetBounds(90, 160, 130, 28)
$form.Controls.Add($rulesetChoice)
$factionLabel = New-Object System.Windows.Forms.Label
$factionLabel.Text = 'Faction:'
$factionLabel.SetBounds(235, 164, 60, 25)
$form.Controls.Add($factionLabel)
$factionChoice = New-Object System.Windows.Forms.ComboBox
$factionChoice.DropDownStyle = 'DropDownList'
$factionChoice.Items.AddRange(@('Horde','Alliance'))
$factionChoice.SelectedIndex = 0
$factionChoice.SetBounds(300, 160, 100, 28)
$form.Controls.Add($factionChoice)

$mainNameLabel = New-Object System.Windows.Forms.Label
$mainNameLabel.Text = 'Main name:'
$mainNameLabel.SetBounds(20, 204, 125, 25)
$form.Controls.Add($mainNameLabel)
$mainName = New-Object System.Windows.Forms.TextBox
$mainName.SetBounds(150, 200, 250, 28)
$form.Controls.Add($mainName)

$secondaryNameLabel = New-Object System.Windows.Forms.Label
$secondaryNameLabel.Text = 'Secondary name:'
$secondaryNameLabel.SetBounds(20, 244, 125, 25)
$form.Controls.Add($secondaryNameLabel)
$secondaryName = New-Object System.Windows.Forms.TextBox
$secondaryName.SetBounds(150, 240, 250, 28)
$form.Controls.Add($secondaryName)

$waitLabel = New-Object System.Windows.Forms.Label
$waitLabel.Text = 'Wait (seconds):'
$waitLabel.SetBounds(20, 284, 110, 25)
$form.Controls.Add($waitLabel)

$minLabel = New-Object System.Windows.Forms.Label
$minLabel.Text = 'Min'
$minLabel.SetBounds(135, 284, 32, 25)
$form.Controls.Add($minLabel)

$minWait = New-Object System.Windows.Forms.NumericUpDown
$minWait.Minimum = [decimal]0.1
$minWait.Maximum = 3600
$minWait.DecimalPlaces = 1
$minWait.Increment = [decimal]0.1
$minWait.Value = 5
$minWait.SetBounds(170, 280, 75, 28)
$form.Controls.Add($minWait)

$maxLabel = New-Object System.Windows.Forms.Label
$maxLabel.Text = 'Max'
$maxLabel.SetBounds(260, 284, 35, 25)
$form.Controls.Add($maxLabel)

$maxWait = New-Object System.Windows.Forms.NumericUpDown
$maxWait.Minimum = [decimal]0.1
$maxWait.Maximum = 3600
$maxWait.DecimalPlaces = 1
$maxWait.Increment = [decimal]0.1
$maxWait.Value = 15
$maxWait.SetBounds(300, 280, 100, 28)
$form.Controls.Add($maxWait)

$start = New-Object System.Windows.Forms.Button
$start.Text = 'Start'
$start.SetBounds(20, 335, 180, 42)
$form.Controls.Add($start)

$stop = New-Object System.Windows.Forms.Button
$stop.Text = 'Stop'
$stop.Enabled = $false
$stop.SetBounds(220, 335, 180, 42)
$form.Controls.Add($stop)

$hint = New-Object System.Windows.Forms.Label
$hint.Text = 'F8 stops from any window. First press also waits.'
$hint.SetBounds(20, 395, 385, 35)
$form.Controls.Add($hint)

$note = New-Object System.Windows.Forms.Label
$note.Text = "Keep WoW visible and focused.`nLoading/unknown screens stop after 60 seconds.`nFaction errors retry here at your wait interval."
$note.SetBounds(20, 435, 385, 60)
$form.Controls.Add($note)

$openDiagnostics = New-Object System.Windows.Forms.Button
$openDiagnostics.Text = 'Open diagnostics'
$openDiagnostics.SetBounds(20, 505, 180, 35)
$form.Controls.Add($openDiagnostics)
$exportDiagnostics = New-Object System.Windows.Forms.Button
$exportDiagnostics.Text = 'Export ZIP'
$exportDiagnostics.Enabled = $false
$exportDiagnostics.SetBounds(220, 505, 180, 35)
$form.Controls.Add($exportDiagnostics)
$diagnosticStatus = New-Object System.Windows.Forms.Label
$diagnosticStatus.Text = 'Debug ZIPs include client screenshots. Review before sharing.'
$diagnosticStatus.SetBounds(20, 550, 385, 50)
$form.Controls.Add($diagnosticStatus)

$updateStatus = New-Object System.Windows.Forms.Label
$updateStatus.Text = 'Checking for updates after startup...'
$updateStatus.SetBounds(20, 605, 385, 32)
$form.Controls.Add($updateStatus)
$updateButton = New-Object System.Windows.Forms.Button
$updateButton.Text = 'Check for updates'
$updateButton.SetBounds(20, 642, 385, 35)
$form.Controls.Add($updateButton)
$script:updateTask = $null
$script:prepareUpdateTask = $null
$script:availableUpdate = $null
$script:updating = $false
$updateTimer = New-Object System.Windows.Forms.Timer
$updateTimer.Interval = 200

function Start-UpdateCheck {
    if ($null -ne $script:updateTask -or $script:updating) { return }
    $script:availableUpdate = $null
    $updateButton.Enabled = $false
    $updateStatus.Text = 'Checking GitHub for a newer version...'
    $script:updateTask = [LmifUpdates]::CheckAsync($script:appVersion,$script:updatePublicKey)
    $updateTimer.Start()
}
$updateButton.Add_Click({
    if ($null -eq $script:availableUpdate) { Start-UpdateCheck; return }
    Stop-Pressing
    $script:updating = $true
    $start.Enabled = $false
    $updateButton.Enabled = $false
    $updateStatus.Text = 'Downloading and verifying the update...'
    $script:prepareUpdateTask = [LmifUpdates]::PrepareAsync($script:availableUpdate,$script:appVersion,$script:updatePublicKey,$script:appRoot)
    $updateTimer.Start()
})
$updateTimer.Add_Tick({
    if ($null -ne $script:updateTask -and $script:updateTask.IsCompleted) {
        try {
            $script:availableUpdate = $script:updateTask.GetAwaiter().GetResult()
            if ($null -eq $script:availableUpdate) {
                $updateStatus.Text = 'You have the latest version.'
                $updateButton.Text = 'Check for updates'
            } else {
                $version = $script:availableUpdate.Manifest.Version
                $updateStatus.Text = "Version $version is available."
                $updateButton.Text = "Update to $version and restart"
            }
        } catch {
            $script:availableUpdate = $null
            $updateStatus.Text = 'Could not check or verify updates. Try again later.'
            $updateButton.Text = 'Check for updates'
        } finally {
            $script:updateTask = $null
            $updateButton.Enabled = $true
            $updateTimer.Stop()
        }
    }
    if ($null -ne $script:prepareUpdateTask -and $script:prepareUpdateTask.IsCompleted) {
        try {
            $stage = $script:prepareUpdateTask.GetAwaiter().GetResult()
            $worker = Join-Path $stage 'UpdateWorker.ps1'
            $parentStart = (Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks
            $arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File ' + [LmifUpdates]::QuoteArgument($worker) + ' -AppRoot ' + [LmifUpdates]::QuoteArgument($script:appRoot) + ' -Stage ' + [LmifUpdates]::QuoteArgument($stage) + ' -ParentId ' + $PID + ' -ParentStartTicks ' + $parentStart + ' -CurrentVersion ' + [LmifUpdates]::QuoteArgument($script:appVersion)
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WindowStyle Hidden -ErrorAction Stop | Out-Null
            $form.Close()
        } catch {
            $script:updating = $false
            $start.Enabled = $true
            $updateButton.Enabled = $true
            $updateStatus.Text = 'Update failed. App files were not changed. Try again.'
        } finally { $script:prepareUpdateTask = $null; $updateTimer.Stop() }
    }
})
$form.Add_Shown({ Start-UpdateCheck })

$script:running = $false
$script:pressCount = 0
$script:retryCount = 0
$script:readyAction = 'AllowEnter'
$script:random = New-Object System.Random
$script:minWaitMs = 5000
$script:maxWaitMs = 15000
$script:watch = [System.Diagnostics.Stopwatch]::StartNew()
$script:nextAt = 0L
$script:pendingDetection = $null
$script:nextCheck = 0L
$script:lastCheck = 0L
$script:automation = New-Object WowAutomation
$script:checkStartedAt = 0L
$script:canSend = $false
$script:settingsPath = Join-Path $script:appRoot 'settings.json'
$script:diagnosticsRoot = Join-Path $script:appRoot 'diagnostics'
$script:diagnostics = $null
$script:activeSettings = $null
$script:lastAction = 'Start'

function Write-RunLog([string]$Kind, [string]$Message) {
    if ($null -eq $script:diagnostics) { return }
    try { $script:diagnostics.Log($Kind, $Message) }
    catch { $diagnosticStatus.Text = 'Could not write diagnostic log: ' + $_.Exception.Message }
}

function Get-AppSettings {
    return [ordered]@{
        Ruleset = [string]$rulesetChoice.SelectedItem
        Faction = [string]$factionChoice.SelectedItem
        MainName = $mainName.Text.Trim()
        SecondaryName = $secondaryName.Text.Trim()
        MinWaitSeconds = [double]$minWait.Value
        MaxWaitSeconds = [double]$maxWait.Value
    }
}

function Save-AppSettings {
    $settings = Get-AppSettings
    [WowDiagnostics]::SaveSettings($script:settingsPath, ($settings | ConvertTo-Json))
    return $settings
}

if (Test-Path -LiteralPath $script:settingsPath) {
    try {
        $saved = Get-Content -LiteralPath $script:settingsPath -Raw | ConvertFrom-Json
        if ($saved.Ruleset -notin @('PvP','RP PvP') -or $saved.Faction -notin @('Horde','Alliance') -or
            $null -eq $saved.MinWaitSeconds -or $null -eq $saved.MaxWaitSeconds -or
            [decimal]$saved.MinWaitSeconds -lt 0.1 -or [decimal]$saved.MaxWaitSeconds -gt 3600 -or
            [decimal]$saved.MinWaitSeconds -gt [decimal]$saved.MaxWaitSeconds) { throw 'Invalid saved settings.' }
        $rulesetChoice.SelectedItem = $saved.Ruleset
        $factionChoice.SelectedItem = $saved.Faction
        $mainName.Text = [string]$saved.MainName
        $secondaryName.Text = [string]$saved.SecondaryName
        $minWait.Value = [decimal]$saved.MinWaitSeconds
        $maxWait.Value = [decimal]$saved.MaxWaitSeconds
    } catch { $diagnosticStatus.Text = 'Could not load settings. Check options before Start.' }
}

function Export-DiagnosticsBundle {
    if ($null -eq $script:diagnostics) { throw 'No diagnostic session to export yet.' }
    Write-RunLog 'Export' 'Exporting complete diagnostic session.'
    $zip = Join-Path $script:diagnosticsRoot ((Split-Path -Leaf $script:diagnostics.SessionDirectory) + '.zip')
    Compress-Archive -LiteralPath $script:diagnostics.SessionDirectory -DestinationPath $zip -Force -ErrorAction Stop
    return $zip
}

function Get-DiagnosticMetadata([WowDetectionResult]$Frame, [string]$Reason, [long]$Age) {
    return '{}' # The diagnostics writer builds an allowlisted report from numeric frame data.
}

$openDiagnostics.Add_Click({
    try {
        $folder = $script:diagnosticsRoot
        if ($null -ne $script:diagnostics) { $folder = $script:diagnostics.SessionDirectory }
        [IO.Directory]::CreateDirectory($folder) | Out-Null
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $folder + '"')
    } catch { $diagnosticStatus.Text = 'Could not open diagnostics: ' + $_.Exception.Message }
})
$exportDiagnostics.Add_Click({
    try {
        $zip = Export-DiagnosticsBundle
        $diagnosticStatus.Text = 'ZIP saved: ' + (Split-Path -Leaf $zip)
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $zip + '"')
    } catch { $diagnosticStatus.Text = 'Could not export diagnostics: ' + $_.Exception.Message }
})

function Get-WaitMilliseconds {
    return $script:random.Next($script:minWaitMs, $script:maxWaitMs + 1)
}

function Stop-Pressing {
    $script:running = $false
    $script:canSend = $false
    $start.Enabled = $true
    $stop.Enabled = $false
    $minWait.Enabled = $true
    $maxWait.Enabled = $true
    $mainName.Enabled = $true
    $secondaryName.Enabled = $true
    $rulesetChoice.Enabled = $true
    $factionChoice.Enabled = $true
    $exportDiagnostics.Enabled = $null -ne $script:diagnostics
    Write-RunLog 'Stop' ("Stopped; Enter messages: $script:pressCount; Finish retries: $script:retryCount")
    $status.Text = "Stopped | Enter: $script:pressCount | Retries: $script:retryCount"
}

$start.Add_Click({
    if ($script:updating) { return }
    # Commit any value currently being typed before validating the range.
    $form.ValidateChildren() | Out-Null
    if ($minWait.Value -gt $maxWait.Value) {
        $status.Text = 'Minimum wait must be <= maximum wait.'
        return
    }
    if ([string]::IsNullOrWhiteSpace($mainName.Text) -or [string]::IsNullOrWhiteSpace($secondaryName.Text)) {
        $status.Text = 'Enter both parts of the character name first.'
        return
    }
    $targets = @(Get-Process -Name 'Wow' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })
    if ($targets.Count -ne 1) {
        $status.Text = 'Open exactly one Wow.exe window, then start.'
        return
    }
    try {
        $script:activeSettings = Save-AppSettings
        $script:diagnostics = New-Object WowDiagnostics ($script:diagnosticsRoot, ($script:activeSettings | ConvertTo-Json))
        $script:targetProcess = $targets[0]
        Write-RunLog 'Target' 'Game window selected.'
        $script:minWaitMs = [int]($minWait.Value * 1000)
        $script:maxWaitMs = [int]($maxWait.Value * 1000)
        # Discard any check from a previous run without using its result.
        $script:pendingDetection = $null
        $script:nextCheck = 0L
        $script:lastCheck = 0L
        $script:automation = New-Object WowAutomation ($script:activeSettings.Ruleset, $script:activeSettings.Faction)
        $script:lastAction = 'Start'
        $script:canSend = $false
        $detection.Text = 'Auto-stop: waiting for a visible WoW window.'
        $script:pressCount = 0
        $script:retryCount = 0
        $script:readyAction = 'AllowEnter'
        $script:nextAt = $script:watch.ElapsedMilliseconds + (Get-WaitMilliseconds)
        $script:running = $true
        $start.Enabled = $false
        $stop.Enabled = $true
        $minWait.Enabled = $false
        $maxWait.Enabled = $false
        $mainName.Enabled = $false
        $secondaryName.Enabled = $false
        $rulesetChoice.Enabled = $false
        $factionChoice.Enabled = $false
        $exportDiagnostics.Enabled = $false
        $diagnosticStatus.Text = 'Logs: ' + (Split-Path -Leaf $script:diagnostics.SessionDirectory)
    } catch {
        Write-RunLog 'Error' 'Operation failed; exception details omitted for privacy.'
        Stop-Pressing
        $status.Text = 'Could not start. Check diagnostics and settings.'
        $diagnosticStatus.Text = $_.Exception.Message
    }
})
$stop.Add_Click({ Stop-Pressing })

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 50
$timer.Add_Tick({
    if (-not $script:running) { return }
    if (([EnterHotkey]::GetAsyncKeyState(0x77) -band 0x8000) -ne 0) {
        Stop-Pressing
        return
    }
    # Checks run off the UI thread so Stop/F8 stay responsive.
    try {
        if ($null -ne $script:pendingDetection -and $script:pendingDetection.IsCompleted) {
            $result = $script:pendingDetection.GetAwaiter().GetResult()
            $script:pendingDetection = $null
            $now = $script:watch.ElapsedMilliseconds
            $script:lastCheck = $now
            $script:nextCheck = $now + 500
            $age = $now - $script:checkStartedAt
            Write-RunLog 'Screen' ("$($result.Screen); available=$($result.Available); $($result.FrameWidth)x$($result.FrameHeight); checkMs=$age; PvP=$($result.PvpSelected); RP-PvP=$($result.RpPvpSelected); SelectEnabled=$($result.RulesetConfirmEnabled); Horde=$($result.HordeSelected); Alliance=$($result.AllianceSelected); FactionAmbiguous=$($result.FactionSelectionAmbiguous); $($result.Details)")
            if ($result.Available -and $result.Screen -eq 'Unknown') {
                $incident = $script:diagnostics.SaveUnknown($result, (Get-DiagnosticMetadata $result 'Unrecognized screen' $age))
                if ($null -ne $incident) { $diagnosticStatus.Text = 'Debug report saved: ' + (Split-Path -Leaf $incident) }
            } elseif ($result.Available) { $script:diagnostics.ObserveKnown() }
            $now = $script:watch.ElapsedMilliseconds
            # Slow screenshot encoding may delay waiting-only results; they can never authorize input.
            $result = [WowDetector]::ValidateObservation($result,
                [WowDetector]::CanInspect($script:targetProcess.MainWindowHandle), ($now - $script:checkStartedAt))
            if ($result.UnavailableReason) {
                Write-RunLog 'ObservationRejected' ("$($result.UnavailableReason); checkMs=$($now - $script:checkStartedAt)")
            }
            $decision = $script:automation.Update($result, $now)
            Write-RunLog 'Decision' ("$($decision.Action): $($decision.Message); target=$($decision.Target)")
            $detection.Text = $decision.Message
            if ($decision.Action -in @('StopOnline','StopAfterCreation','StopTimeout')) {
                if ($decision.Action -eq 'StopTimeout') {
                    Write-RunLog 'Timeout' $decision.Message
                    $incident = $script:diagnostics.SaveTimeout($result, (Get-DiagnosticMetadata $result 'No recognized screen within 60 seconds' $age))
                    if ($null -eq $incident) { throw 'Loading timeout screenshot was not available for the report.' }
                    $diagnosticStatus.Text = 'Timeout report saved: ' + (Split-Path -Leaf $incident)
                }
                Stop-Pressing
                $status.Text = switch ($decision.Action) {
                    'StopOnline' { 'Stopped: in-game UI detected.' }
                    'StopAfterCreation' { 'Stopped after Finish: check the character list.' }
                    'StopTimeout' { 'Stopped: loading timed out. Diagnostics saved.' }
                }
                [System.Media.SystemSounds]::Asterisk.Play()
                return
            }
            if ($decision.Action -in @('AllowEnter','AllowRetryFinish')) {
                if (-not $script:canSend) {
                    $script:nextAt = $now + (Get-WaitMilliseconds)
                }
                $script:canSend = $true
                $script:readyAction = $decision.Action
                if ($now -ge $script:nextAt) {
                    # Every Enter requires a new creation-screen capture begun after its wait expires.
                    if ($script:checkStartedAt -ge $script:nextAt) {
                        $window = $script:targetProcess.MainWindowHandle
                        if ($result.Screen -ne 'Creation' -or -not [WowDetector]::CanInspect($window)) { throw 'Creation screen or WoW focus changed before retry.' }
                        if ($decision.Action -eq 'AllowRetryFinish') {
                            if (-not [WowDetector]::ClickTarget($window, $result.FinishButton, $result.FrameWidth, $result.FrameHeight)) { throw 'Finish retry failed or the window changed.' }
                            $script:retryCount++
                            $script:lastAction = 'RetryFinish'
                            Write-RunLog 'Input' ("Retry Finish at $($result.FinishButton); count=$script:retryCount")
                        } else {
                            if (-not [EnterHotkey]::PostMessage($window, 0x100, [IntPtr]13, [IntPtr]0x001C0001)) { throw 'Could not send key down.' }
                            if (-not [EnterHotkey]::PostMessage($window, 0x101, [IntPtr]13, [IntPtr](-1071906815))) { throw 'Could not send key up.' }
                            $script:pressCount++
                            $script:lastAction = 'Enter'
                            Write-RunLog 'Input' ("Enter sent; count=$script:pressCount")
                        }
                        $script:nextAt = $script:watch.ElapsedMilliseconds + (Get-WaitMilliseconds)
                    } else { $script:nextCheck = 0L }
                }
            } else {
                $script:canSend = $false
                if ($decision.Action -eq 'FillNames') {
                    $script:lastAction = $decision.Action
                    Write-RunLog 'Input' 'Filling configured main and secondary name fields.'
                    $window = $script:targetProcess.MainWindowHandle
                    if (-not [WowDetector]::EnterName($window, $result.MainNameField, $result.FrameWidth, $result.FrameHeight, $mainName.Text.Trim()) -or
                        -not [WowDetector]::EnterName($window, $result.SecondaryNameField, $result.FrameWidth, $result.FrameHeight, $secondaryName.Text.Trim())) {
                        throw 'Name entry failed or WoW lost focus.'
                    }
                } elseif ($decision.Action -ne 'Wait') {
                    $script:lastAction = $decision.Action
                    Write-RunLog 'Input' ("Click $($decision.Action) at $($decision.Target)")
                    if (-not [WowDetector]::ClickTarget($script:targetProcess.MainWindowHandle, $decision.Target, $result.FrameWidth, $result.FrameHeight)) {
                        throw 'Click failed, WoW lost focus, or the window was resized.'
                    }
                }
            }
        }
        if ($null -eq $script:pendingDetection -and $script:watch.ElapsedMilliseconds -ge $script:nextCheck) {
            $script:targetProcess.Refresh()
            if ($script:targetProcess.HasExited -or $script:targetProcess.MainWindowHandle -eq [IntPtr]::Zero) {
                throw 'WoW window closed.'
            }
            $script:checkStartedAt = $script:watch.ElapsedMilliseconds
            $script:pendingDetection = $script:detector.CheckAsync($script:targetProcess.MainWindowHandle)
        }
    } catch {
        Write-RunLog 'Error' 'Operation failed; exception details omitted for privacy.'
        Stop-Pressing
        $status.Text = 'Stopped: window or screen check failed.'
        $detection.Text = $_.Exception.Message
        return
    }
    if (-not [WowDetector]::CanInspect($script:targetProcess.MainWindowHandle)) {
        $script:canSend = $false
        $script:automation.ForgetObservation()
        $detection.Text = 'Auto-stop: paused. Focus WoW to continue.'
    }
    if (-not $script:canSend -or ($script:watch.ElapsedMilliseconds - $script:lastCheck) -gt 1500) {
        $status.Text = "Enter paused | $script:pressCount sent"
        return
    }
    if ($script:watch.ElapsedMilliseconds -ge $script:nextAt) { $script:nextCheck = 0L }
    $seconds = [Math]::Max(0, ($script:nextAt - $script:watch.ElapsedMilliseconds) / 1000)
    $status.Text = if ($script:readyAction -eq 'AllowRetryFinish') {
        'Finish retry in {0:N1}s | {1} retries' -f $seconds, $script:retryCount
    } else { 'WoW: next Enter in {0:N1}s | {1} sent' -f $seconds, $script:pressCount }
})
$form.Add_FormClosing({
    try {
        if ($minWait.Value -le $maxWait.Value) { Save-AppSettings | Out-Null }
    } catch { Write-RunLog 'Error' 'Saving settings failed; details omitted for privacy.' }
    Stop-Pressing
    Write-RunLog 'Close' 'App closed.'
})
$form.Add_FormClosed({ $timer.Stop(); $timer.Dispose(); $updateTimer.Stop(); $updateTimer.Dispose(); $script:watch.Stop() })
$timer.Start()
[System.Windows.Forms.Application]::Run($form)
$form.Dispose()
$script:instanceLock.ReleaseMutex()
$script:instanceLock.Dispose()
