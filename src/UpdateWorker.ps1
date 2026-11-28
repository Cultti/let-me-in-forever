param(
    [Parameter(Mandatory=$true)][string]$AppRoot,
    [Parameter(Mandatory=$true)][string]$Stage,
    [Parameter(Mandatory=$true)][int]$ParentId,
    [Parameter(Mandatory=$true)][long]$ParentStartTicks,
    [Parameter(Mandatory=$true)][string]$CurrentVersion
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$instance = $null
$restart = $false
try {
    Add-Type -Path (Join-Path $PSScriptRoot 'UpdateClient.cs') -ReferencedAssemblies System.Core,System.Web.Extensions,System.IO.Compression,System.IO.Compression.FileSystem
    $fullStage = [LmifUpdates]::ValidateStage($AppRoot,$Stage)
    if ([IO.Path]::GetFullPath($PSScriptRoot) -ne $fullStage) { throw 'Invalid worker location.' }
    $parent = Get-Process -Id $ParentId -ErrorAction SilentlyContinue
    if ($null -ne $parent -and $parent.StartTime.ToUniversalTime().Ticks -eq $ParentStartTicks) {
        if (-not $parent.WaitForExit(60000)) { throw 'App did not close in time.' }
    }
    $instance = [LmifUpdates]::AcquireInstance($AppRoot)
    $key = [IO.File]::ReadAllText((Join-Path $Stage 'trusted-key.xml'))
    $result = [LmifUpdates]::Install($AppRoot,$Stage,$key,$CurrentVersion)
    $restart = $result.Success -or $result.RolledBack
    if (-not $result.Success) {
        $message = if ($result.RolledBack) { 'Update failed. The previous version was restored and will reopen.' } else { 'Update failed and could not fully restore the previous version. Keep the .updates folder for recovery and download a fresh app ZIP from GitHub.' }
        [System.Windows.Forms.MessageBox]::Show($message,'Let Me In Forever update') | Out-Null
    }
} catch {
    [System.Windows.Forms.MessageBox]::Show('Update failed verification or could not start. No unverified code was executed. Reopen the app or download the latest ZIP from GitHub.','Let Me In Forever update') | Out-Null
} finally {
    if ($null -ne $instance) { $instance.ReleaseMutex(); $instance.Dispose() }
}
if ($restart) {
    $entry = Join-Path $AppRoot 'src/LetMeInForever.ps1'
    Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -File ' + [LmifUpdates]::QuoteArgument($entry)) -WindowStyle Hidden
}
