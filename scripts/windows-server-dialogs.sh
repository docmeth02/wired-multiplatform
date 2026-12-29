#!/bin/bash
# Answers the dialogs of the server app on the desktop of the Windows test machine and saves an image of each:
# windows-server-dialogs.sh [folder for images]. The user has to be signed in there.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "$here/.."
COPYFILE_DISABLE=1 tar cf - Sources/CDialogs tests/server | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(if not exist C:\b\agent mkdir C:\b\agent) & tar xf - -C C:\b\agent'
"$here/windows-bash.sh" <<'P'
cd /c/b/agent && touch wired.log && rm -f dialog-*.png &&
gcc -std=gnu17 -O1 -g -Wall -Wextra -Wno-unused-parameter -municode -mwindows -o dialogs.exe tests/server/dialogs.c -lole32 -lshell32 -lgdi32 -luuid
P
log=$(mktemp)
"$here/windows-desktop.sh" 80 <<'P' > "$log" || true
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class Front {
	[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
	[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr w, out Rect r);
	[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr w, uint kind);
	[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
	[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr w);
	[DllImport("user32.dll")] public static extern IntPtr GetLastActivePopup(IntPtr w);
	[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint process);
}
'@
[Front]::SetProcessDPIAware() | Out-Null
$umlaut = [char] 0xE4
foreach ($case in @(
	@('delete', '{ENTER}', '0'), @('delete', '{LEFT}{ENTER}', '1'), @('restart', '{ENTER}', '1'), @('restart', '{ESC}', '0'),
	@('needs', '{ESC}', $null), @('tell', '{ESC}', '0'),
	@('password', "a b{TAB}${umlaut}2{ENTER}", "1 a b ${umlaut}2"), @('password', '{ESC}', '0 - -'),
	@('save', '{ENTER}', 'C:\b\agent\wired.log'), @('save', '{ESC}', '-'), @('folder', '{ESC}', '-'), @('image', '{ESC}', '-'))) {
	$name, $keys, $expected = $case
	$process = Start-Process C:\b\agent\dialogs.exe $name -PassThru -RedirectStandardOutput C:\b\agent\dialog.out
	$handle = $process.Handle
	$popup = [IntPtr]::Zero
	for ($i = 0; $i -lt 40; $i++) {
		Start-Sleep -Milliseconds 100
		$process.Refresh()
		if ($process.MainWindowHandle -ne 0) {
			$popup = [Front]::GetForegroundWindow(); $id = 0
			[Front]::GetWindowThreadProcessId($popup, [ref] $id) | Out-Null
			if ($id -eq $process.Id -and [Front]::GetWindow($popup, 4) -ne 0) { break }
		}
	}
	Start-Sleep -Milliseconds 600
	$r = New-Object Front+Rect
	[Front]::GetWindowRect($popup, [ref] $r) | Out-Null
	if ($r.Right -gt $r.Left) {
		$image = New-Object Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
		[Drawing.Graphics]::FromImage($image).CopyFromScreen($r.Left, $r.Top, 0, 0, $image.Size)
		$image.Save("C:\b\agent\dialog-$name.png")
	}
	[Windows.Forms.SendKeys]::SendWait($keys)
	$ended = $process.WaitForExit(1500)
	$answer = if ($ended) { "$(Get-Content C:\b\agent\dialog.out -Encoding UTF8)" } else { $process.Kill(); $null }
	$word = if ($answer -eq $expected) { 'ok' } else { 'wrong' }
	"${word}: $name $keys -> $answer"
}
P
grep -E "^(ok|wrong|stopped)" "$log" || cat "$log"
[ -z "${1:-}" ] || "$here/windows-get.sh" 'C:/b/agent/dialog-*.png' "$1/"
[ "$(grep -c "^ok" "$log")" = 12 ]
