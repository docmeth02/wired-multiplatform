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
