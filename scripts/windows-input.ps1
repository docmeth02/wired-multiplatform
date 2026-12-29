# Keys, mouse and the parts of the window for the actions of windows-window.sh. $process is the app, whose window is in front.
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
	public static void Select() { Send(17, 0, 0); Send(65, 0, 0); Send(65, 0, 2); Send(17, 0, 2); }
	public static void Down(ushort key) { Send(key, 0, 0); }
	public static void Up(ushort key) { Send(key, 0, 2); }
	public static void Enter() { Send(13, 0, 0); Send(13, 0, 2); }
	public static void DoubleClick() { Click(); Thread.Sleep(60); Click(); }
	public static void RightClick() { mouse_event(8, 0, 0, 0, IntPtr.Zero); Thread.Sleep(40); mouse_event(16, 0, 0, 0, IntPtr.Zero); }
	[DllImport("user32.dll")] static extern int GetSystemMetrics(int index);
	[DllImport("user32.dll")] static extern bool GetCursorPos(out Point point);
	// On its way, like a hand would: a menu that opens again ignores a click of a mouse that has only jumped there.
	public static void MoveTo(int x, int y) {
		Point from; GetCursorPos(out from);
		for (int i = 1; i <= 12; i++) {
			double nextX = from.X + (x - from.X) * i / 12.0, nextY = from.Y + (y - from.Y) * i / 12.0;
			mouse_event(0x8001, (int)((nextX + 0.5) * 65536 / GetSystemMetrics(0)), (int)((nextY + 0.5) * 65536 / GetSystemMetrics(1)), 0, IntPtr.Zero); Thread.Sleep(12);
		}
	}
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
$desktop = [Windows.Automation.AutomationElement]::RootElement
$mine = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ProcessIdProperty, $process.Id)
$everything = [Windows.Automation.Condition]::TrueCondition
# Saves an image as C:\b\files-<name>.png.
function Shoot($name, $of = $process.MainWindowHandle) {
	$r = New-Object Screen2+Rect
	[Screen2]::DwmGetWindowAttribute($of, 9, [ref] $r, 16) | Out-Null
	$image = New-Object Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
	[Drawing.Graphics]::FromImage($image).CopyFromScreen($r.Left, $r.Top, 0, 0, $image.Size)
	$image.Save("C:\b\files-$name.png")
}
# Menus are windows of their own.
function Named($pattern, $kind = 'Button|MenuItem|Text|ListItem') {
	$desktop.FindAll('Children', $mine) | ForEach-Object { $_.FindAll('Descendants', $everything) } |
		Where-Object { $_.Current.Name -match $pattern -and $_.Current.ControlType.ProgrammaticName -match $kind -and -not $_.Current.IsOffscreen } | Select-Object -First 1
}
function GoTo($pattern, $kind = 'Button|MenuItem|Text|ListItem') {
	$found = Named $pattern $kind
	if (-not $found) { "nothing called $pattern"; $script:isThere = $false; return }
	$script:isThere = $true
	$b = $found.Current.BoundingRectangle
	[Input2]::MoveTo([int]($b.X + $b.Width / 2), [int]($b.Y + $b.Height / 2)); Start-Sleep -Milliseconds 100
}
function Press($pattern, $kind = 'Button|MenuItem') { GoTo $pattern $kind; if ($isThere) { [Input2]::Click(); Start-Sleep -Milliseconds 900 } }
function Row($name) { GoTo "^$name`$" 'Text' }
function Shown($pattern) { [bool](Named $pattern 'Text') }
