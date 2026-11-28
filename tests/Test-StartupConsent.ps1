$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
# Exercise the real startup function and guard with controlled dialog responses.
# No interactive dialog is displayed and no game code is initialized.
Add-Type @'
public static class TestRiskMessageBox {
    public static System.Windows.Forms.DialogResult Choice;
    public static System.Windows.Forms.MessageBoxDefaultButton DefaultButton;
    public static string Message;
    public static System.Windows.Forms.DialogResult Show(string message, string title,
        System.Windows.Forms.MessageBoxButtons buttons,
        System.Windows.Forms.MessageBoxIcon icon,
        System.Windows.Forms.MessageBoxDefaultButton defaultButton) {
        Message = message; DefaultButton = defaultButton; return Choice;
    }
}
'@ -ReferencedAssemblies System.Windows.Forms
$source = Get-Content (Join-Path $PSScriptRoot '../src/LetMeInForever.ps1') -Raw
$guard = 'if (-not (Confirm-BanRisk)) { return }'
$end = $source.IndexOf($guard)
if ($end -lt 0) { throw 'Startup consent guard missing' }
$startup = $source.Substring(0, $end + $guard.Length)
$startup = $startup.Replace('[System.Windows.Forms.MessageBox]::Show','[TestRiskMessageBox]::Show')
$startup += "`n'ApplicationMayStart'"
foreach ($choice in @('No','Cancel','Yes')) {
    [TestRiskMessageBox]::Choice = [System.Windows.Forms.DialogResult]::$choice
    $output = @(& ([scriptblock]::Create($startup)))
    $continued = $output -contains 'ApplicationMayStart'
    if ($continued -ne ($choice -eq 'Yes')) { throw "Incorrect startup behavior for $choice" }
    if ([TestRiskMessageBox]::DefaultButton -ne [System.Windows.Forms.MessageBoxDefaultButton]::Button2) { throw 'Decline must be the default' }
    if ([TestRiskMessageBox]::Message -notmatch 'permanently banned') { throw 'Ban warning missing' }
}
'Startup consent passed: Yes continues; No/Cancel exit; decline is the default. No game input sent.'
