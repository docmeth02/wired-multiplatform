# For windows-window.sh: types into the chat, scrolls it and presses a link. $process is the app, whose window is in front.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.Drawing; using System.Runtime.InteropServices; using System.Threading;
public static class Input2 {
	[StructLayout(LayoutKind.Sequential)] struct Key { public ushort Code, Scan; public uint Flags, Time; public IntPtr Extra; }
	[StructLayout(LayoutKind.Explicit, Size = 40)] struct Item { [FieldOffset(0)] public uint Type; [FieldOffset(8)] public Key Key; }
	[DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, Item[] items, int size);
	[DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
	[DllImport("user32.dll")] static extern void mouse_event(uint flags, int x, int y, int data, IntPtr extra);
	static void Send(ushort code, ushort scan, uint flags) { SendInput(1, new[] { new Item { Type = 1, Key = new Key { Code = code, Scan = scan, Flags = flags } } }, 40); }
	public static void Type(string text, int pause = 15) { foreach (var c in text) { Send(0, c, 4); Send(0, c, 6); if (pause > 0) Thread.Sleep(pause); } }
	public static void Enter() { Send(13, 0, 0); Send(13, 0, 2); }
	public static void Click() { mouse_event(2, 0, 0, 0, IntPtr.Zero); Thread.Sleep(40); mouse_event(4, 0, 0, 0, IntPtr.Zero); }
	// Turns the wheel all the time and counts how often the picture of the text changes.
	public static string Scroll(int x, int y, int width, int height, int notch, double seconds) {
		SetCursorPos(x + width / 2, y + height / 2);
		var gaps = new List<double>(); int looks = 0, last = 0; double lastChange = 0, nextTurn = 0;
		var clock = Stopwatch.StartNew();
		using (var image = new Bitmap(width, height)) using (var g = Graphics.FromImage(image))
			while (clock.Elapsed.TotalSeconds < seconds) {
				if (clock.Elapsed.TotalSeconds >= nextTurn) { mouse_event(0x800, 0, 0, notch, IntPtr.Zero); nextTurn += 0.05; }
				g.CopyFromScreen(x, y, 0, 0, image.Size); looks++;
				int hash = 17; for (int i = 0; i < height; i++) for (int j = 0; j < width; j += 7) hash = hash * 31 + image.GetPixel(j, i).ToArgb();
				double now = clock.Elapsed.TotalSeconds;
				if (hash != last) { if (last != 0) gaps.Add(now - lastChange); last = hash; lastChange = now; }
			}
		gaps.Sort();
		if (gaps.Count == 0) return "no movement, " + looks + " looks";
		return string.Format("{0:F0} pictures/s of {1:F0} looks/s, gap median {2:F0} ms, 95% {3:F0} ms, longest {4:F0} ms", gaps.Count / seconds, looks / seconds, gaps[gaps.Count / 2] * 1000, gaps[gaps.Count * 95 / 100] * 1000, gaps[gaps.Count - 1] * 1000);
	}
}
'@
$root = [Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
function Find($type) { $root.FindAll('Descendants', (New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ControlTypeProperty), ([Windows.Automation.ControlType]::$type))) }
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
