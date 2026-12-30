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

# Pictures, with invented data
$apps = "[{`"kind`":`"path`",`"target`":`"$($win -replace '\\', '\\')\\explorer.exe`",`"name`":`"File Explorer`"},{`"kind`":`"path`",`"target`":`"$($win -replace '\\', '\\')\\notepad.exe`",`"name`":`"Notepad`"},{`"kind`":`"url`",`"target`":`"https://example.com/`",`"name`":`"example.com`"}]"
$data = "{`"todos`":[{`"id`":`"1`",`"text`":`"Book the harbour tour`"},{`"id`":`"2`",`"text`":`"Send the tide tables to Sam`"},{`"id`":`"3`",`"text`":`"Water the plants`",`"done`":true}],`"note`":`"Boat leaves at 9:40\nBring the blue bag`",`"files`":[`"$($win -replace '\\', '\\')\\win.ini`",`"C:\\Gone\\plan.pdf`"],`"colors`":[`"#1E90FF`",`"#FFB020`",`"#30C760`",`"#FF5A4F`"],`"focus`":{`"minutes`":25,`"left`":900,`"done`":2,`"day`":`"2026-5-13`"},`"water`":{`"goal`":8,`"glasses`":5,`"day`":`"2026-5-13`"},`"usage`":{`"2026-5-13`":{`"$($win -replace '\\', '\\')\\explorer.exe`":7500,`"$($win -replace '\\', '\\')\\notepad.exe`":2400,`"$($win -replace '\\', '\\')\\System32\\mspaint.exe`":900}}}"
$city = '{"id":"we","type":"weather","cfg":{"city":"Lisbon","lat":38.7,"lon":-9.1}}'; $launch = "{`"id`":`"la`",`"type`":`"launcher`",`"cfg`":{`"items`":$apps}}"; $cal = '{"id":"ca","type":"calendar","cfg":{"url":"https://example.com/a.ics"}}'
$one = @('{"id":"cl","type":"clock","cfg":{"zones":["Asia/Tokyo","America/New_York"]}}', $city, $launch, 'divider', 'todos', 'focus', 'water', 'media', 'system'); $two = @('notes', 'files', 'controls', 'clipboard', 'calc', $cal, '{"id":"gh","type":"github","cfg":{"repo":"acme/tides"}}', '{"id":"nu","type":"number","cfg":{"url":"https://example.com/n","label":"Visitors today"}}', 'ghinbox', '{"id":"su","type":"supabase","cfg":{"tables":[{"table":"orders","time":"created_at"},{"table":"customers"}]}}', '{"id":"co","type":"countdown","cfg":{"date":"2026-06-20","label":"the regatta"}}', 'color', 'topapps'); $three = @('{"id":"sh","type":"shop"}') + $two[9..12]
$code = (Get-Content "$Root/windows/tests/Core.Tests/fixtures/shop.txt" -Raw).Trim()
Part 'Pictures' {
  foreach ($l in 'light', 'dark') { Snapshot "bar-1-$l" (With $one '' $data) @{ MENSOLA_LOOK = $l }; Snapshot "bar-2-$l" (With $two '' $data) @{ MENSOLA_LOOK = $l }; Snapshot "bar-3-$l" (With $three '' $data) @{ MENSOLA_LOOK = $l; MENSOLA_CODE = $code } }
  Snapshot 'bar-3-vivid' (With $three '"theme":"vivid",' $data) @{ MENSOLA_LOOK = 'dark'; MENSOLA_CODE = $code }; Snapshot 'bar-side-2' (With $two[0..5] '"edge":"left",' $data) @{ MENSOLA_LOOK = 'light' }; Snapshot 'bar-side-3' (With ($two[6..8] + $three) '"edge":"left",' $data) @{ MENSOLA_LOOK = 'dark'; MENSOLA_CODE = $code }; Snapshot 'bar-end' (With $one[6..8] '' $data) @{ MENSOLA_LOOK = 'light' }
  Snapshot 'card-shop' (With $three '' $data) @{ MENSOLA_LOOK = 'dark'; MENSOLA_SHOW = 'card shop'; MENSOLA_CODE = $code }
  Snapshot 'bar-vivid' (With $one '"theme":"vivid",' $data) @{ MENSOLA_LOOK = 'dark' }; Snapshot 'bar-vivid-2' (With $two '"theme":"vivid","size":1.4,' $data) @{ MENSOLA_LOOK = 'dark' }
  Snapshot 'bar-side' (With ($one + $two) '"edge":"left",' $data) @{ MENSOLA_LOOK = 'light' }; Snapshot 'bar-first' '{}' @{ MENSOLA_LOOK = 'light' }
  Snapshot 'bar-compact' (With (($one + $two | ForEach-Object { if ($_ -like '{*') { $_ -replace '^\{', '{"size":"compact",' } else { "{`"id`":`"$_`",`"type`":`"$_`",`"size`":`"compact`"}" } })) '' $data) @{ MENSOLA_LOOK = 'dark' }
  $n = 0; foreach ($c in 'clock', 'weather', 'todos', 'focus', 'water', 'media', 'system', 'notes', 'files', 'controls', 'clipboard', 'calc', 'calendar', 'github', 'number', 'ghinbox', 'supabase', 'countdown', 'color', 'topapps') { $n++; Snapshot "card-$c" (With ($one + $two) '' $data) @{ MENSOLA_LOOK = @('light', 'dark')[$n % 2]; MENSOLA_SHOW = "card $c" } }
  foreach ($c in 'Widgets', 'Launcher', 'Look', 'Position', 'GitHub', 'Supabase', 'About', 'GitHub out', 'Supabase out', 'Widgets+2', 'Widgets+3') { $n++; Snapshot "page-$($c -replace ' ', '-')" (With ($one + $two) '' $data) @{ MENSOLA_LOOK = @('light', 'dark')[$n % 2]; MENSOLA_SHOW = "page $c" } }
}

# The seconds of processor time that a program uses in so many seconds.
function Work-Of($p, $seconds) { $p.Refresh(); $a = $p.TotalProcessorTime.TotalSeconds; Start-Sleep $seconds; $p.Refresh(); return $p.TotalProcessorTime.TotalSeconds - $a }
Part 'Room for the bar' {
  $script:n = OpenNotepad 60 60 420 320; $before = Maximised $n; $free = [More]::Work(); $app = StartApp 'room'; $b = BarOf $app; $r = Rect $b; $w = [More]::Work().Split(' ')
  Check 'the bar is 78 high, 8 above the taskbar, in the middle' ($r.Bottom - $r.Top -eq 78 -and $r.Bottom -eq 712 -and [math]::Abs($r.Left + $r.Right - 1024) -le 1) (Text $r)
  Check 'Windows keeps 94 for it' ("$w" -eq '0 0 1024 626') "$w"; Check 'a maximised Notepad has made room' ((Rect $n).Bottom -eq 634) (Text (Rect $n)); $now = Maximised $n; Check 'and does when it is maximised again' ($now -eq '-8 -8 1032 634') $now
  Picture 'room-for-the-bar' | Out-Null; Start-Sleep 40; $c = Work-Of $app 20; Check 'it rests: under 0.3 s of work in 20 s, once it is warm' ($c -ge 0 -and $c -lt 0.3) $c; "        $c s"
  Menu $app 'Clock, *' $null; Picture 'menu' | Out-Null; ClickOn $app 'Quit Mensola'; Check 'Quit in the menu quits' ($app.WaitForExit(8000)); Start-Sleep 1
  Check 'the space is given back' ([More]::Work() -eq $free) ([More]::Work()); Check 'and Notepad has it' ((Text (Rect $n)) -eq $before) (Text (Rect $n))
  $app = StartApp 'room-killed'; BarOf $app | Out-Null; Check 'reserved again' ([More]::Work() -eq '0 0 1024 626') ([More]::Work()); StopApp $app; $app = StartApp 'room-after'; BarOf $app | Out-Null; Check 'right after a crash it finds its own place' (Until 12 { [More]::Work() -eq '0 0 1024 626' -and (Rect (WindowOf $app 'Mensola')).Bottom -eq 712 }) "$([More]::Work()), $(Text (Rect (WindowOf $app 'Mensola')))"; StopApp $app; Check 'also given back after a crash' (Until 10 { [More]::Work() -eq $free }) ([More]::Work())
  foreach ($e in @('top', '0 94 1024 720'), @('left', '128 0 1024 720'), @('right', '0 0 896 720')) { $app = StartApp "edge-$($e[0])" "{`"edge`":`"$($e[0])`"}"; BarOf $app | Out-Null; Check "room at the $($e[0])" ([More]::Work() -eq $e[1]) ([More]::Work()); Picture "edge-$($e[0])" | Out-Null; Stop $app; Start-Sleep 2 }
  $app = StartApp 'no-room' '{"reserve":false}'; BarOf $app | Out-Null; Check 'no room when it is switched off' ([More]::Work() -eq $free) ([More]::Work()); Stop $app; [Win]::ShowWindow($n, 6) | Out-Null
}

Part 'The clock' {
  $app = StartApp 'clock' (With @('clock', 'countdown')); BarOf $app | Out-Null; while ((Get-Date).Second -gt 50 -or (Get-Date).Second -lt 5) { Start-Sleep 1 }
  $a = Name $app 'Clock, *'; $t = Get-Date; Check 'the tile has the time' ($a -eq "Clock, $($t.ToString('HH:mm')), $($t.ToString('ddd d MMM', [cultureinfo]'en-GB'))") $a
  while ((Get-Date).Second -lt 58) { Start-Sleep -Milliseconds 200 }; $b = Name $app 'Clock, *'; Check 'still the same just before the minute' ($a -eq $b) $b
  while ((Get-Date).Second -gt 30) { Start-Sleep -Milliseconds 100 }; Start-Sleep -Milliseconds 900; $c = Name $app 'Clock, *'; Check 'and the next minute a second after' ($c -like "Clock, $($t.AddMinutes(1).ToString('HH:mm')),*") $c
  try { Set-Date -Adjust 03:07:00 | Out-Null; Start-Sleep 3; $d = Name $app 'Clock, *'; $w = Get-Date } finally { Set-Date -Adjust -03:07:00 | Out-Null }
  Check 'it follows when the clock is set' ($d -like "Clock, $($w.ToString('HH:mm')),*") "$d, not $($w.ToString('HH:mm'))"; Start-Sleep 3; $d = Name $app 'Clock, *'; Check 'and back' ($d -like "Clock, $((Get-Date).ToString('HH:mm')),*") $d; Stop $app
}

Part 'Focus' {
  $app = StartApp 'focus' (With @('focus', 'todos')); BarOf $app | Out-Null; Check 'the timer waits at 25:00' ((Name $app 'Focus timer, *') -eq 'Focus timer, 25:00, Focus'); ClickOn $app 'Focus timer, *'; ClickOn $app '5 minutes'; $t = Now; ClickOn $app 'Start'
  $f = (State $app).data.focus; $left = ($f.endsAt - $t) / 1000; Check 'the file says it runs, for 5 minutes' ($f.running -eq $true -and $left -gt 299 -and $left -lt 303) "$($f.running) $left"
  Check 'in the shape that Lanterna reads' ((Raw $app) -match '"focus":\s*\{[^}]*"running":\s*true[^}]*"endsAt":\s*\d{13}\s*[,}]') (Raw $app)
  $a = Name $app 'Focus timer, 0*'; Start-Sleep 3; $b = Name $app 'Focus timer, 0*'; $s = foreach ($x in $a, $b) { $m = [regex]::Match($x, '(\d+):(\d+)'); [int]$m.Groups[1].Value * 60 + [int]$m.Groups[2].Value }; Check 'it counts the seconds' ($s[0] - $s[1] -ge 2 -and $s[0] - $s[1] -le 5) "$a, $b"
  Picture 'focus-runs' | Out-Null; ClickOn $app 'Pause'; $f = (State $app).data.focus; Check 'paused' ($f.running -eq $false -and $f.left -gt 280 -and $f.left -lt 300) "$($f.running) $($f.left)"; Stop $app
  $e = (Now) + 9000; $app = StartApp 'focus-ends' (With @('focus') '' "{`"focus`":{`"minutes`":5,`"running`":true,`"endsAt`":$e,`"done`":0}}"); BarOf $app | Out-Null; [Win]::Keys(0x11, 0x12, 0x4D); Start-Sleep 1
  Check 'Ctrl+Alt+M hides the bar' (-not (WindowOf $app 'Mensola')); Check 'and frees its room' ([More]::Work() -eq '0 0 1024 720') ([More]::Work()); Check 'the session still runs' ((State $app).data.focus.running -eq $true -or (Now) -ge $e)
  while ((Now) -lt $e + 1200) { Start-Sleep -Milliseconds 100 }; $f = (State $app).data.focus; Check 'it ends on time, out of sight' ($f.running -eq $false -and $f.done -eq 1 -and $f.left -eq 300) "$($f.running) $($f.done) $($f.left)"; Start-Sleep 1; Picture 'focus-ended' | Out-Null
  [Win]::Keys(0x11, 0x12, 0x4D); Start-Sleep 1; Check 'and shows it again' ([bool](WindowOf $app 'Mensola')); Stop $app
}

Part 'Notes, tasks and order' {
  $app = StartApp 'keep' (With @('notes', 'todos', 'water', 'clock')); BarOf $app | Out-Null; ClickOn $app 'Note, Empty note'; Press 'Boat at 9'; Press '{ENTER}Blue bag'; Check 'a note is saved while typing' ((State $app).data.note -eq "Boat at 9`nBlue bag") (State $app).data.note
  Picture 'note' | Out-Null; Press '{ESC}'; Check 'Escape closes the card' (-not (WindowOf $app 'Note')); ClickOn $app 'To-do, *'; Press 'Oars{ENTER}'; Press 'Rope{ENTER}'; ClickOn $app 'Oars'; $t = (State $app).data.todos; Check 'tasks are added and ticked' ($t.Count -eq 2 -and $t[0].done -eq $true -and $t[1].done -eq $false) "$($t | ConvertTo-Json -Compress)"
  Picture 'todos' | Out-Null; [Win]::Click(300, 200); Start-Sleep 1; Check 'a click elsewhere closes the card' (-not (WindowOf $app 'To-do')); Menu $app 'Clock, *' 'Edit bar'; Picture 'edit-bar' | Out-Null
  $c = Middle (Find $app 'Clock, *'); $n1 = (Find $app 'Note, *').Current.BoundingRectangle; [More]::Drag($c[0], $c[1], [int]$n1.X + 6, $c[1]); $o = (State $app).profiles[0].widgets.type -join ' '; Check 'a tile is dragged to the front' ($o -eq 'clock notes todos water') $o
  ClickOn $app 'Done editing'; ClickOn $app 'Water, *'; ClickOn $app 'Add a glass'; Check 'a glass of water' ((State $app).data.water.glasses -eq 1); $s = Raw $app; Stop $app
  $app = StartApp 'keep-2' $s; BarOf $app | Out-Null; $a = Find $app 'Clock, *'; $b = Find $app 'Note, Boat at 9'; Check 'all of it is there after a restart' ($a.Current.BoundingRectangle.X -lt $b.Current.BoundingRectangle.X -and (Name $app 'To-do, *') -eq 'To-do, 1, Rope' -and (Name $app 'Water, *') -eq 'Water, 1/8, glasses') "$(Name $app 'To-do, *') $(Name $app 'Water, *')"
  Menu $app 'Water, *' 'Remove from bar'; $o = (State $app).profiles[0].widgets.type -join ' '; Check 'a tile is removed' ($o -eq 'clock notes todos') $o; Stop $app
}

# Pixels of the heading of a card that are not its background.
function Heading($p, $title) { $c = WindowOf $p $title; if (-not $c) { return -1 }; $r = Rect $c; $b = New-Object System.Drawing.Bitmap 150, 30; $g = [System.Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($r.Left + 10, $r.Top + 6, 0, 0, $b.Size); $g.Dispose(); $back = $b.GetPixel(149, 0).ToArgb(); $n = 0; for ($x = 0; $x -lt 150; $x++) { for ($y = 0; $y -lt 30; $y++) { if ($b.GetPixel($x, $y).ToArgb() -ne $back) { $n++ } } }; $b.Dispose(); return $n }
Part 'Cards are drawn whole' {
  $app = StartApp 'whole' (With @('calc', 'color', 'clipboard', 'todos')); BarOf $app | Out-Null; $all = foreach ($i in 1..5) { foreach ($t in 'Calculator', 'Colour picker', 'Clipboard', 'To-do') { ClickOn $app "$t, *"; Heading $app $t } }
  Check 'every card has its heading, 20 times' (@($all | Where-Object { $_ -lt 150 -or $_ -gt 3000 }).Count -eq 0) "$all"; "        $all"; Picture 'whole' | Out-Null; Stop $app
}

Part 'Full screen and sliding away' {
  $app = StartApp 'full'; BarOf $app | Out-Null; $film = Start-Process $pwsh "-NoProfile -File `"$PSScriptRoot/helper.ps1`" full `"$Out/film.txt`"" -PassThru -WindowStyle Hidden; $script:Started += $film; Until 25 { Test-Path "$Out/film.txt" } | Out-Null; Start-Sleep 2
  Picture 'film' | Out-Null; Check 'the bar leaves a film alone' (-not (WindowOf $app 'Mensola')); Check 'and keeps its room for later' ([More]::Work() -eq '0 0 1024 626') ([More]::Work()); StopApp $film; Start-Sleep 2; Check 'it comes back' ([bool](WindowOf $app 'Mensola')); Stop $app
  [Win]::SetCursorPos(500, 300) | Out-Null; $app = StartApp 'slide' '{"autohide":true}'; BarOf $app | Out-Null; Check 'it slides away' (Until 6 { -not (WindowOf $app 'Mensola') }); Check 'without keeping room' ([More]::Work() -eq '0 0 1024 720') ([More]::Work())
  [Win]::SetCursorPos(500, 767) | Out-Null; Start-Sleep 1; $b = WindowOf $app 'Mensola'; Check 'the edge brings it back' ($b -and (Rect $b).Bottom -eq 712) "$(if ($b) { Text (Rect $b) })"; [Win]::SetCursorPos(500, 680) | Out-Null; Start-Sleep 2; Check 'and it stays under the pointer' ([bool](WindowOf $app 'Mensola')); Stop $app
}

Part 'Files, clipboard and colours' {
  $f = "$Out\plan.txt" -replace '/', '\'; 'plan' | Set-Content $f; $app = StartApp 'files' (With @('files', 'clipboard', 'color', 'calc')); BarOf $app | Out-Null; $h = Start-Process $pwsh "-NoProfile -File `"$PSScriptRoot/helper.ps1`" drag `"$Out/drag.txt`" `"$f`"" -PassThru -WindowStyle Hidden; $script:Started += $h; Until 25 { Test-Path "$Out/drag.txt" } | Out-Null; Start-Sleep 1
  $m = Middle (Find $app 'File tray, *'); Picture 'before-the-drop' | Out-Null; [More]::Drag(180, 180, $m[0], $m[1]); "        $((Get-Content "$Out/drag.txt") -join '; ')"; Check 'a dropped file is in the tray' ("$((State $app).data.files)" -eq $f) "$((State $app).data.files)"; ClickOn $app 'File tray, 1*'; Picture 'tray-card' | Out-Null
  $m = Middle (Find $app 'plan.txt'); [More]::Drag($m[0], $m[1], 180, 180); $d = Get-Content "$Out/drag.txt" -Raw; Check 'and can be dragged out' ($d -like "*dropped $f*") $d; Press '{ESC}'; Set-Clipboard 'north pier'; Start-Sleep 1; Set-Clipboard 'tide table'; Start-Sleep 1; Check 'copied texts are kept' ((Name $app 'Clipboard, *') -eq 'Clipboard, 2, tide table') (Name $app 'Clipboard, *')
  $s = New-Object System.Windows.Forms.DataObject; $s.SetText('hunter2'); $s.SetData('ExcludeClipboardContentFromMonitorProcessing', $true); [System.Windows.Forms.Clipboard]::SetDataObject($s, $true); Start-Sleep 1; Check 'a password is not' ((Name $app 'Clipboard, *') -eq 'Clipboard, 2, tide table') (Name $app 'Clipboard, *'); Check 'and nothing of it is in the file' ((Raw $app) -notmatch 'north pier|hunter2')
  ClickOn $app 'Clipboard, *'; ClickOn $app 'north pier'; Check 'a click copies it again' ((Get-Clipboard) -eq 'north pier') (Get-Clipboard); ClickOn $app 'Colour picker, *'; ClickOn $app 'Pick from screen'; [Win]::SetCursorPos(150, 190) | Out-Null; Start-Sleep 1; Picture 'loupe' | Out-Null; [Win]::Click(160, 200); Start-Sleep 1
  Check 'the colour under the pointer' ("$((State $app).data.colors)" -eq '#1E90FF' -and (Get-Clipboard) -eq '#1E90FF') "$((State $app).data.colors) $(Get-Clipboard)"; Press '{ESC}'; ClickOn $app 'Calculator, *'; Press '{(}120{+}35{)}*1.22{ENTER}'; Check 'the sum is copied' ((Get-Clipboard) -eq '189.1') (Get-Clipboard); Picture 'calculator' | Out-Null; StopApp $h; Stop $app
}

Part 'Now playing' {
  $png = "$Out\cover.png" -replace '/', '\'; $b = New-Object System.Drawing.Bitmap 300, 300; $g = [System.Drawing.Graphics]::FromImage($b); $g.Clear([System.Drawing.Color]::FromArgb(230, 90, 40)); $b.Save($png); $dll = "$Root/build/player"; $dotnet = (Get-Command dotnet).Source; & $dotnet build "$Root/windows/tests/Player" -c Release -o $dll --nologo -v quiet | Out-Host
  $app = StartApp 'media' (With @('media', 'system', 'controls')); BarOf $app | Out-Null; Check 'nothing plays at first' ((Name $app 'Now playing, *') -eq 'Now playing, Nothing playing'); $pl = Start-Process "$dll/Player.exe" "`"$png`" `"$Out/player.txt`"" -PassThru -WindowStyle Hidden; $script:Started += $pl
  Check 'the song shows up' ((Name $app 'Now playing, Low*') -eq 'Now playing, Low Tide, The Harbour Lights'); ClickOn $app 'Pause'; Find $app 'Play' | Out-Null; ClickOn $app 'Next track'; Check 'the next song' ((Name $app 'Now playing, S*') -eq 'Now playing, Second Wind, The Harbour Lights'); ClickOn $app 'Previous track'; Start-Sleep 1
  $l = (Get-Content "$Out/player.txt") -join ' '; Check 'the player heard each button once' ($l -eq 'started Pause Next Previous') $l; $m = Middle (Find $app 'Now playing, *'); [Win]::Click($m[0] - 60, $m[1]); Start-Sleep 1; $p = Picture 'now-playing'; $c = WindowOf $app 'Now playing'; $r = Rect $c; $x = $p.GetPixel($r.Left + 150, $r.Top + 180); Check 'with its cover' ($x.R -gt 215 -and $x.G -gt 75 -and $x.G -lt 105 -and $x.B -lt 60) "$x"
  $s = Name $app 'System, *'; $m = [regex]::Match($s, 'Processor (\d+)%, memory (\d+)%'); Check 'readings of the PC' ($m.Success -and [int]$m.Groups[1].Value -le 100 -and [int]$m.Groups[2].Value -ge 5 -and [int]$m.Groups[2].Value -le 99) $s
  StopApp $pl; Check 'and it goes when the player does' (Until 15 { (Look $app 'Now playing, *').Current.Name -eq 'Now playing, Nothing playing' }); ClickOn $app 'Quick controls, *'; Picture 'quick-controls' | Out-Null; Stop $app
}

Part 'From the network' {
  $day = [DateTime]::UtcNow.AddDays(1).ToString('yyyyMMdd'); $web = Start-Job -ArgumentList $day { param($day) $l = New-Object Net.HttpListener; $l.Prefixes.Add('http://localhost:8917/'); $l.Start(); while ($true) { $c = $l.GetContext(); $t = if ($c.Request.Url.AbsolutePath -eq '/n') { '{"data":[{"visitors":"70815"}]}' } else { "BEGIN:VCALENDAR`r`nBEGIN:VEVENT`r`nUID:1`r`nDTSTART:${day}T231500Z`r`nDURATION:PT1H`r`nSUMMARY:Night dive`r`nEND:VEVENT`r`nEND:VCALENDAR" }; $b = [Text.Encoding]::UTF8.GetBytes($t); $c.Response.OutputStream.Write($b, 0, $b.Length); $c.Response.Close() } }; Start-Sleep 3
  $app = StartApp 'web' (With @('{"id":"n","type":"number","cfg":{"url":"http://localhost:8917/n","path":"data[0].visitors","label":"Visitors"}}', '{"id":"c","type":"calendar","cfg":{"url":"http://localhost:8917/c"}}', 'weather')); BarOf $app | Out-Null; Check 'a number from an address' (Until 10 { (Look $app 'Live number, *').Current.Name -eq 'Live number, 70.8k, Visitors' }) (Name $app 'Live number, *')
  Check 'the next event of a calendar' (Until 10 { (Look $app 'Calendar, *').Current.Name -like 'Calendar, 23:15, * · Night dive' }) (Name $app 'Calendar, *'); ClickOn $app 'Calendar, *'; Picture 'calendar' | Out-Null; Stop $app; Stop-Job $web; Remove-Job $web -Force
}

Part 'Launcher and settings' {
  $app = StartApp 'settings' (With @('launcher', 'clock', 'todos')); BarOf $app | Out-Null; ClickOn $app 'Add apps'; Check 'the settings open' ([bool](WindowOf $app 'Mensola settings')); ClickOn $app 'Find an app'; Press 'notepad'; $e = Find $app 'Add Notepad'; Picture 'launcher-search' | Out-Null; ClickOn $app 'Add Notepad'
  $x = (State $app).profiles[0].widgets[0].cfg.items; Check 'an app of the Start menu is added' (@($x).Count -eq 1 -and $x[0].name -eq 'Notepad') "$($x | ConvertTo-Json -Compress)"; $old = [Win]::Of(0); ClickOn $app 'Open Notepad'; Check 'and opens from the bar' (Until 20 { [Win]::Of(0) | Where-Object { $_ -notin $old -and [Win]::Class($_) -eq 'Notepad' } }); [Win]::Of(0) | Where-Object { $_ -notin $old -and [Win]::Class($_) -eq 'Notepad' } | ForEach-Object { [Win]::ShowWindow($_, 6) | Out-Null }
  Front (WindowOf $app 'Mensola settings'); ClickOn $app 'Look'; ClickOn $app 'Dark'; ClickOn $app 'Large'; Start-Sleep 1; $s = State $app; Check 'theme and size are saved' ($s.theme -eq 'dark' -and $s.size -eq 1.2) "$($s.theme) $($s.size)"; $p = Picture 'settings-dark'; $r = Rect (WindowOf $app 'Mensola'); Check 'the bar grows' ($r.Bottom - $r.Top -eq 94) (Text $r); Check 'and its room with it' ([More]::Work() -eq '0 0 1024 610') ([More]::Work())
  ClickOn $app 'Vivid'; Start-Sleep 1; Picture 'settings-vivid' | Out-Null; ClickOn $app 'Position'; ClickOn $app 'Top'; Start-Sleep 1; Check 'the bar moves to the top' ((Rect (WindowOf $app 'Mensola')).Top -eq 8 -and [More]::Work() -eq '0 110 1024 720') ([More]::Work()); Picture 'settings-position' | Out-Null
  ClickOn $app 'Widgets'; Picture 'settings-widgets' | Out-Null; (Find $app 'Add Water').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 1; Check 'a widget is added' ((State $app).profiles[0].widgets[-1].type -eq 'water'); Check 'and is on the bar' ((Name $app 'Water, *') -eq 'Water, 0/8, glasses'); TrayPicture $app 'icon'; Stop $app; if ($n) { [Win]::ShowWindow($n, 6) | Out-Null }
}
# Uses a button or a box the way a screen reader does, also when it is scrolled out of sight.
function Use($p, $name) { $e = Find $p $name; $t = $null; if ($e.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$t)) { $t.Toggle() } else { $e.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }; Start-Sleep -Milliseconds 800 }
Part 'Profiles and private widgets' {
  $app = StartApp 'more' (With @('clock')); BarOf $app | Out-Null; Menu $app 'Clock, *' 'Add widgets…'; Use $app 'New profile'; $s = State $app; Check 'a new profile is on show' ($s.profiles.Count -eq 2 -and $s.active -eq $s.profiles[1].id) "$($s.profiles.Count) $($s.active)"; Check 'with its own bar' ([bool](Find $app 'Add widgets'))
  Use $app 'Delete profile…'; Check 'it asks before it deletes' ((State $app).profiles.Count -eq 2); Use $app 'Delete New profile and its widgets?'; $s = State $app; Check 'and then the first is back' ($s.profiles.Count -eq 1 -and $s.active -eq 'p' -and (Name $app 'Clock, *') -like 'Clock, *:*') "$($s.profiles.Count) $($s.active)"
  Set-Clipboard $code; (Find $app 'Widget code').SetFocus(); Start-Sleep 1; Press '^v'; Press '{ENTER}'; Picture 'private' | Out-Null; Use $app 'Add Shop'; Check 'a widget code puts its widget on the bar' ((Name $app 'Shop, *') -eq 'Shop, Sign in') (Name $app 'Shop, *'); Use $app 'Remove Shop'; $s = State $app; Check 'its tile can be removed' (@($s.profiles[0].widgets).Count -eq 1) "$(@($s.profiles[0].widgets).Count)"
  Stop $app
}

Start-Sleep 2; LikeAPerson
Finish
