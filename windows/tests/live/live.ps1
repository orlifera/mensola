. "$PSScriptRoot/kit.ps1"
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class More {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int Left, Top, Right, Bottom; public override string ToString() { return Left + " " + Top + " " + Right + " " + Bottom; } }
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, out R r, uint f);
  public static string Work() { R r; SystemParametersInfo(0x30, 0, out r, 0); return r.ToString(); }
}
'@
function Say($t) { "  ok    probe: $t" }
function Rect($h) { $r = New-Object Win+Rect; [Win]::GetWindowRect($h, [ref]$r) | Out-Null; "$($r.Left) $($r.Top) $($r.Right) $($r.Bottom)" }
function Maximised($h) { [Win]::ShowWindow($h, 9) | Out-Null; Start-Sleep -Milliseconds 300; [Win]::ShowWindow($h, 3) | Out-Null; Start-Sleep -Milliseconds 700; Rect $h }
Set-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize EnableTransparency 1
Say "personalize $(Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize | Select-Object *Theme*, *Transp* | Out-String -Width 300 | ForEach-Object { $_ -replace '\s+', ' ' })"
Snapshot 'glyphs'
$n = OpenNotepad 60 60 420 320; Say "before: $(Maximised $n), work $([More]::Work())"
$app = StartApp 'bar'; Start-Sleep 4; Say "with the bar, not maximised again: $(Rect $n), work $([More]::Work())"; Say "maximised again: $(Maximised $n)"; Get-Content "$($app.Data)/log.txt" | ForEach-Object { Say $_ }
Picture 'bar-on-notepad' | Out-Null; [Win]::ShowWindow($n, 6) | Out-Null; Start-Sleep 1; Picture 'bar-on-desktop' | Out-Null
try {
  Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
  $w = [Windows.Automation.AutomationElement]::RootElement.FindFirst('Children', (New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ProcessIdProperty), $app.Id))
  Say "uia window: $($w.Current.Name)"
  $w.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) | ForEach-Object { Say "uia $($_.Current.ControlType.ProgrammaticName) '$($_.Current.Name)' $($_.Current.BoundingRectangle)" }
} catch { Say "uia failed: $_" }
StopApp $app; Start-Sleep 2; Say "2 s after a kill: work $([More]::Work()), $(Maximised $n)"; Start-Sleep 10; Say "12 s after: work $([More]::Work())"
$q = StartApp 'brief' '{}' @{ MENSOLA_BRIEF = '1' }; $q.WaitForExit(20000) | Out-Null; Start-Sleep 1; Say "after another bar came and went: work $([More]::Work()), $(Maximised $n)"
$png = "$Out/cover.png"; $b = New-Object System.Drawing.Bitmap 300, 300; $g = [System.Drawing.Graphics]::FromImage($b); $g.Clear([System.Drawing.Color]::FromArgb(230, 90, 40)); $b.Save($png)
$dll = "$Root/build/player"; dotnet build "$Root/windows/tests/Player" -c Release -o $dll --nologo -v quiet | Out-Host
$pl = Start-Process "$dll/Player.exe" -ArgumentList "`"$($png -replace '/', '\')`"", "`"$Out/player.txt`"" -PassThru -RedirectStandardError "$Out/player-err.txt"; Start-Sleep 5
Say "player alive $(-not $pl.HasExited), $(Get-Content "$Out/player.txt" -ErrorAction Ignore) $(Get-Content "$Out/player-err.txt" -ErrorAction Ignore | Select-Object -First 4)"
& "$dll/Player.exe" read 2>&1 | ForEach-Object { Say "session $_" }
if (-not $pl.HasExited) { $pl.Kill() }
Finish
