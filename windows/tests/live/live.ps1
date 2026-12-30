. "$PSScriptRoot/kit.ps1"
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class More {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int Left, Top, Right, Bottom; public override string ToString() { return Left + " " + Top + " " + Right + " " + Bottom; } }
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, out R r, uint f);
  public static string Work() { R r; SystemParametersInfo(0x30, 0, out r, 0); return r.ToString(); }
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
  static void Wait(int ms) { System.Threading.Thread.Sleep(ms); }
  /// Drags with the left button held, in small steps as a hand does.
  public static void Drag(int x, int y, int x2, int y2) {
    SetCursorPos(x, y); Wait(150); mouse_event(2, 0, 0, 0, UIntPtr.Zero); Wait(150);
    for (int i = 1; i <= 25; i++) { SetCursorPos(x + (x2 - x) * i / 25, y + (y2 - y) * i / 25); mouse_event(1, 0, 0, 0, UIntPtr.Zero); Wait(20); }
    Wait(300); mouse_event(4, 0, 0, 0, UIntPtr.Zero); Wait(400);
  }
  public static void RightClick(int x, int y) { SetCursorPos(x, y); Wait(100); mouse_event(8, 0, 0, 0, UIntPtr.Zero); mouse_event(16, 0, 0, 0, UIntPtr.Zero); }
}
'@
$pwsh = (Get-Process -Id $PID).Path; $win = "$env:SystemRoot"
function Part($name, [scriptblock]$do) { "$name"; try { . $do } catch { Check "$name" $false "$_ $($_.ScriptStackTrace)"; Picture "failed-$($name -replace '\W+', '-')" | Out-Null; if ($app -and -not $app.HasExited) { Stop $app } } }
# Windows takes a second or two to see that a killed bar is gone.
function Stop($p) { StopApp $p; Until 12 { [More]::Work() -eq '0 0 1024 720' } | Out-Null }
function Rect($h) { $r = New-Object Win+Rect; [Win]::GetWindowRect($h, [ref]$r) | Out-Null; return $r }
function Text($r) { "$($r.Left) $($r.Top) $($r.Right) $($r.Bottom)" }
function Maximised($h) { [Win]::ShowWindow($h, 9) | Out-Null; Start-Sleep -Milliseconds 300; [Win]::ShowWindow($h, 3) | Out-Null; Start-Sleep -Milliseconds 700; Text (Rect $h) }
function WindowOf($p, $title) { [Win]::Of($p.Id) | Where-Object { [Win]::Title($_) -eq $title } | Select-Object -First 1 }
# The bar, once it is in its place.
function BarOf($p) { $script:bar = $null; Until 25 { $script:bar = WindowOf $p 'Mensola'; $script:bar -and [Win]::OnScreen($script:bar, 60) } | Out-Null; Start-Sleep -Milliseconds 900; if (-not $script:bar) { throw 'no bar' }; return $script:bar }
# What a screen reader finds in the windows of the app: the first thing by that name. A name can end with *.
function Look($p, $name) {
  $A = [Windows.Automation.AutomationElement]; $mine = New-Object Windows.Automation.PropertyCondition $A::ProcessIdProperty, $p.Id
  foreach ($w in $A::RootElement.FindAll('Children', $mine)) {
    if ($name -notlike '*`**') { $e = $w.FindFirst('Subtree', (New-Object Windows.Automation.PropertyCondition $A::NameProperty, $name)); if ($e) { return $e }; continue }
    foreach ($e in $w.FindAll('Subtree', [Windows.Automation.Condition]::TrueCondition)) { try { if ($e.Current.Name -like $name) { return $e } } catch { } }
  }
}
function Find($p, $name) { $script:hit = $null; Until 8 { $script:hit = Look $p $name; $script:hit } | Out-Null; if (-not $script:hit) { throw "'$name' is not there" }; return $script:hit }
function Middle($e) { $r = $e.Current.BoundingRectangle; return @([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)) }
function ClickOn($p, $name) { $m = Middle (Find $p $name); [Win]::Click($m[0], $m[1]); Start-Sleep -Milliseconds 700 }
function Menu($p, $tile, $item) { $m = Middle (Find $p $tile); [More]::RightClick($m[0], $m[1]); Start-Sleep -Milliseconds 700; if ($item) { ClickOn $p $item } }
function Name($p, $name) { return (Find $p $name).Current.Name }
function Raw($p) { foreach ($i in 1..10) { try { return [IO.File]::ReadAllText("$($p.Data)/state.json") } catch { Start-Sleep -Milliseconds 50 } } }
function State($p) { return Raw $p | ConvertFrom-Json }
function Press($s) { [System.Windows.Forms.SendKeys]::SendWait($s); Start-Sleep -Milliseconds 600 }
function Now { [DateTimeOffset]::Now.ToUnixTimeMilliseconds() }
# The settings of a bar with these widgets.
function With($widgets, $more = '', $data = '{}') { $i = 0; $w = ($widgets | ForEach-Object { $i++; if ($_ -like '{*') { $_ } else { "{`"id`":`"w$i`",`"type`":`"$_`"}" } }) -join ','; return "{$more`"active`":`"p`",`"profiles`":[{`"id`":`"p`",`"name`":`"Everyday`",`"widgets`":[$w]}],`"data`":$data}" }
Get-Process notepad -ErrorAction Ignore | ForEach-Object { [Win]::ShowWindow($_.MainWindowHandle, 6) | Out-Null }
Set-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize EnableTransparency 1

# Pixels of the heading of a card that are not its background.
function Heading($p, $title) { $c = WindowOf $p $title; if (-not $c) { return -1 }; $r = Rect $c; $b = New-Object System.Drawing.Bitmap 150, 30; $g = [System.Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($r.Left + 10, $r.Top + 6, 0, 0, $b.Size); $g.Dispose(); $back = $b.GetPixel(149, 0).ToArgb(); $n = 0; for ($x = 0; $x -lt 150; $x++) { for ($y = 0; $y -lt 30; $y++) { if ($b.GetPixel($x, $y).ToArgb() -ne $back) { $n++ } } }; $b.Dispose(); return $n }
Part 'Cards are drawn whole' {
  $app = StartApp 'whole' (With @('calc', 'color', 'clipboard', 'todos')); BarOf $app | Out-Null; $all = foreach ($i in 1..5) { foreach ($t in 'Calculator', 'Colour picker', 'Clipboard', 'To-do') { ClickOn $app "$t, *"; Heading $app $t } }
  Check 'every card has its heading, 20 times' (@($all | Where-Object { $_ -lt 150 -or $_ -gt 3000 }).Count -eq 0) "$all"; "        $all"; Picture 'whole' | Out-Null; Stop $app
}

$env:MENSOLA_ONCE = '1'
Part 'Before: cards are drawn whole' {
  $app = StartApp 'whole-once' (With @('calc', 'color', 'clipboard', 'todos')); BarOf $app | Out-Null; $all = foreach ($i in 1..5) { foreach ($t in 'Calculator', 'Colour picker', 'Clipboard', 'To-do') { ClickOn $app "$t, *"; Heading $app $t } }
  Check 'every card has its heading, 20 times' (@($all | Where-Object { $_ -lt 150 -or $_ -gt 3000 }).Count -eq 0) "$all"; "        $all"; Picture 'whole-once' | Out-Null; Stop $app
}

Finish
