# For windows-window.sh: types into the chat, scrolls it and presses a link.
$field = Find 'Edit' | Select-Object -Last 1
"field: '$($field.Current.Name)'"
$b = $field.Current.BoundingRectangle
[Input2]::SetCursorPos([int]($b.X + 60), [int]($b.Y + $b.Height / 2)) | Out-Null
[Input2]::Click(); Start-Sleep -Milliseconds 300
$text = "Gr$([char]0xFC)$([char]0xDF)e, $([char]0xC4)$([char]0xD6)$([char]0xDC) $([char]0x20AC) $([char]::ConvertFromUtf32(0x1F427))$([char]::ConvertFromUtf32(0x1F44D)) https://example.org/typed"
[Input2]::Type($text); Start-Sleep -Milliseconds 300
"typed as it was sent: $($field.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).Current.Value -ceq $text)"
[Input2]::Enter(); Start-Sleep -Milliseconds 1200
"field is empty afterwards: $($field.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).Current.Value -eq '')"
# Lines that follow each other faster than anyone types, each with its Enter at once.
$lines = 1..20 | ForEach-Object { "No. $_ $([char]::ConvertFromUtf32(0x1F427))$([char]::ConvertFromUtf32(0x1F44D))$([char]0xE4)" }
foreach ($line in $lines) { [Input2]::Type($line, $(if ($line -match 'No. \d ') { 15 } else { 1 })); [Input2]::Enter(); Start-Sleep -Milliseconds 60 }
Start-Sleep -Milliseconds 1500
$shown = Find 'Text' | ForEach-Object { $_.Current.Name } | Where-Object { $_ -match 'No\. ' }
$missing = $lines | Where-Object { $line = $_; -not ($shown | Where-Object { $_.EndsWith($line) }) }
"20 fast lines: $(@($shown).Count) shown, not as typed: $(@($missing).Count) $($missing | Select-Object -First 3)"
if ($missing) { $shown | Select-Object -Last 20 | ForEach-Object { "    $_" } }
$links = Find 'Hyperlink'
"links on screen: $($links.Count), last: '$(($links | Select-Object -Last 1).Current.Name)'"
$x = [int]$b.X + 60; $y = [int]$b.Y - 330
'up:   ' + [Input2]::Scroll($x, $y, 420, 60, 120, 5)
'down: ' + [Input2]::Scroll($x, $y, 420, 60, -120, 5)
$process.Refresh(); "after scrolling: $([int]($process.WorkingSet64 / 1MB)) MB"
Start-Sleep -Milliseconds 800
$link = Find 'Hyperlink' | Select-Object -Last 1
$before = @(Get-Process msedge -ErrorAction SilentlyContinue).Count
$l = $link.Current.BoundingRectangle
[Input2]::SetCursorPos([int]($l.X + $l.Width / 2), [int]($l.Y + $l.Height / 2)) | Out-Null
[Input2]::Click(); Start-Sleep -Seconds 4
$started = Get-CimInstance Win32_Process -Filter "Name = 'msedge.exe'" | Where-Object { $_.CommandLine -like '*example.org/typed*' }
"browser: $before processes before, $(@(Get-Process msedge -ErrorAction SilentlyContinue).Count) after, one with the address of the link: $([bool]$started)"
Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
[Screen2]::SetForegroundWindow($process.MainWindowHandle) | Out-Null
Start-Sleep -Milliseconds 500
