#!/bin/bash
# Opens the window on the Windows test machine, connected through SSH to a server on this computer, and saves an image of each
# page: windows-window.sh <build folder of wired> <folder for images> [page]...
# Needs the user signed in there, windows-swift.sh with TEPUI=C:/tepui/src SCRATCH=C:/b/ww, and TepUI's launcher.
# The page Start, which has to be the last one, is that to connect.
# WIRED_ACTIONS is a file with PowerShell commands to run before the image, such as scripts/chat-actions.ps1 or, for the page Start, scripts/connect-actions.ps1.
# WIRED_APP is a finished app there to use instead, such as that of windows-zip.sh. It finds none of the tools.
# With WIRED_OTHER somebody else is on the server and writes that many seconds after each start, see other-user.py.
# WIRED_SECONDS is what they need in addition.
# WIRED_LINES is the number of lines to add to the chat, to see how it copes with them.
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
build=$1; images=$2; shift 2
[ $# -gt 0 ] || set -- Chat News Files Accounts
folder=$(mktemp -d)
mkfifo "$folder/input"
WIRED_BIN="$build/wired/wired" python3 "$here/../wired/WiredMac/Tests/server.py" proxied < "$folder/input" > "$folder/port" &
exec 3> "$folder/input"
for _ in $(seq 100); do [ "$(wc -l < "$folder/port")" -ge 2 ] && break; sleep 0.1; done
"$here/test-files.sh" "$(sed -n 2p "$folder/port")"
port=$(head -1 "$folder/port")
ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ExitOnForwardFailure=yes -N \
	-R "127.0.0.1:$port:127.0.0.1:$port" -R "127.0.0.1:$((port + 1)):127.0.0.1:$((port + 1))" "$WINDOWS_HOST" &
tunnel=$!
other=
if [ -n "${WIRED_OTHER:-}" ]; then python3 "$here/other-user.py" "$port" "$WIRED_OTHER" & other=$!; fi
sleep 1.5
"$here/windows-desktop.sh" $((40 + 20 * $# + ${WIRED_SECONDS:-0})) <<P
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class Screen2 {
	[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
	[DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr w, int a, out Rect r, int s);
	[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr w);
	[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
	[DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
	[DllImport("advapi32.dll")] static extern bool ConvertStringSidToSid(string text, out IntPtr sid);
	[DllImport("advapi32.dll")] static extern bool SetTokenInformation(IntPtr token, int kind, ref Label label, int size);
	[StructLayout(LayoutKind.Sequential)] struct Label { public IntPtr Sid; public uint Attributes; }
	// Without User Account Control everything runs elevated, and Windows shows no notifications of such programs.
	public static bool TakeRights(IntPtr process) {
		IntPtr token; var label = new Label { Attributes = 0x20 };
		return OpenProcessToken(process, 0x80, out token) && ConvertStringSidToSid("S-1-16-8192", out label.Sid)
			&& SetTokenInformation(token, 25, ref label, Marshal.SizeOf(label) + 12);
	}
}
'@
[Screen2]::SetProcessDPIAware() | Out-Null
\$window = Get-ChildItem C:\\b\\ww -Recurse -Filter WiredWindow.dll | Select-Object -First 1
\$launcher = Get-ChildItem C:\\tepui\\src\\Sources\\TepWinUI\\WinUIHost\\TepWinUI.Launcher\\bin\\x64\\Release -Recurse -Filter TepWinUI.Launcher.exe | Select-Object -First 1
\$env:Path = "\$(\$window.DirectoryName);C:\\b\\wired-build\\libwired;" + [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
New-Item -ItemType Directory C:\b\texts -Force | Out-Null
Copy-Item C:\b\wm\wired\WiredMac\Localizable.xcstrings, C:\b\wm\Sources\Texts\*.lproj C:\b\texts -Recurse -Force
\$env:TEPUI_ASSETS_DIR = 'C:\b\texts'
\$program = \$launcher.FullName
\$arguments = '--dll', \$window.FullName, '--entry', 'wired_window_create_session', '--title', '"Wired Classic"'
if ('${WIRED_APP:-}') {
	\$program = '${WIRED_APP:-}'
	\$arguments = @('--title', '"Wired Classic"')
	\$env:Path = "\$env:SystemRoot\System32;\$env:SystemRoot"
	Remove-Item Env:TEPUI_ASSETS_DIR, Env:SDKROOT -ErrorAction SilentlyContinue
}
\$address = '127.0.0.1:$port'
\$env:WIRED_ADDRESS = '127.0.0.1:$port'; \$env:WIRED_LOGIN = 'admin'; \$env:WIRED_PASSWORD = 'secret'; \$env:WIRED_LINES = '${WIRED_LINES:-0}'
\$env:WIRED_ID = 'wired-window-test'
\$env:WIRED_PICTURE = 'C:\b\wm\tests\pictures\avatar.png'
Remove-Item "\$env:LOCALAPPDATA\wired-window-test", "\$env:LOCALAPPDATA\wired-window-test.plist" -Recurse -ErrorAction SilentlyContinue
Remove-Item C:\\b\\window-*.png
foreach (\$page in '$*' -split ' ') {
	\$env:WIRED_PAGE = \$page
	if (\$page -eq 'Start') { Remove-Item Env:WIRED_ADDRESS -ErrorAction SilentlyContinue }
	\$process = Start-Process \$program -ArgumentList \$arguments -PassThru -RedirectStandardError "C:\\b\\\$page.err" -RedirectStandardOutput "C:\\b\\\$page.out"
	\$handle = \$process.Handle
	if (-not [Screen2]::TakeRights(\$handle)) { 'The app runs elevated.' }
	for (\$i = 0; \$i -lt 60 -and -not \$process.HasExited; \$i++) { \$process.Refresh(); if (\$process.MainWindowHandle -ne 0) { break }; Start-Sleep -Milliseconds 200 }
	Start-Sleep -Seconds 5
	if (\$process.HasExited) { "\${page}: ended with \$(\$process.ExitCode)" }
	else {
		\$process.Refresh()
		[Screen2]::SetForegroundWindow(\$process.MainWindowHandle) | Out-Null
		Start-Sleep -Milliseconds 700
$([ -z "${WIRED_ACTIONS:-}" ] || cat "$here/windows-input.ps1" "$WIRED_ACTIONS")
		if (\$process.HasExited) { continue }
		\$r = New-Object Screen2+Rect
		[Screen2]::DwmGetWindowAttribute(\$process.MainWindowHandle, 9, [ref] \$r, 16) | Out-Null
		\$image = New-Object Drawing.Bitmap (\$r.Right - \$r.Left), (\$r.Bottom - \$r.Top)
		[Drawing.Graphics]::FromImage(\$image).CopyFromScreen(\$r.Left, \$r.Top, 0, 0, \$image.Size)
		\$image.Save("C:\\b\\window-\$page.png")
		"\${page}: \$(\$image.Width) x \$(\$image.Height), \$([int](\$process.WorkingSet64 / 1MB)) MB, \$([math]::Round(\$process.CPU, 1)) s of CPU"
		\$process.Kill()
	}
	Get-Content "C:\\b\\\$page.err", "C:\\b\\\$page.out" -Encoding UTF8 | Select-Object -First 15
}
P
for page in "$@"; do "$here/windows-get.sh" "C:/b/window-$page.png" "$images/"; done
kill $tunnel $other
exec 3>&-
wait
rm -r "$folder"
