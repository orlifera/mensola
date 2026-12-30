# A window of another program for the live test. helper.ps1 <full|drag> <log file> [<file to drag>]
param($what, $log, $file)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$f = New-Object System.Windows.Forms.Form; $f.StartPosition = 'Manual'; $f.BackColor = [System.Drawing.Color]::FromArgb(30, 144, 255)
if ($what -eq 'full') { $f.FormBorderStyle = 'None'; $f.Bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $f.Text = 'Film' }
else {
  $f.Bounds = New-Object System.Drawing.Rectangle 60, 60, 260, 200; $f.Text = 'Drag'; $f.TopMost = $true; $f.AllowDrop = $true
  $f.Add_MouseDown({ [IO.File]::AppendAllText($log, "held`n"); $d = New-Object System.Windows.Forms.DataObject; $l = New-Object System.Collections.Specialized.StringCollection; $l.Add($file) | Out-Null; $d.SetFileDropList($l); $r = $f.DoDragDrop($d, 'Copy'); [IO.File]::AppendAllText($log, "let go: $r`n") })
  $f.Add_DragEnter({ $_.Effect = 'Copy' }); $f.Add_DragDrop({ [IO.File]::AppendAllText($log, "dropped $($_.Data.GetFileDropList() -join ',')`n") })
}
# The first window of a program that was started hidden is hidden too.
$f.Add_Shown({ $f.Visible = $false; $f.Visible = $true; $f.Activate(); [IO.File]::AppendAllText($log, "shown`n") })
[System.Windows.Forms.Application]::Run($f)
