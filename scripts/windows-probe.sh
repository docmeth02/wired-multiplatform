#!/bin/bash
# Starts a server on this computer and logs in to it from the Windows test machine: windows-probe.sh <build folder of wired>
# The connection goes through SSH, so that the server is not open to the network. Needs windows-libwired.sh and windows-swift.sh.
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
folder=$(mktemp -d)
mkfifo "$folder/input"
WIRED_BIN="$1/wired/wired" python3 "$here/../wired/WiredMac/Tests/server.py" wired < "$folder/input" > "$folder/port" &
exec 3> "$folder/input"
for _ in $(seq 100); do [ -s "$folder/port" ] && break; sleep 0.1; done
port=$(head -1 "$folder/port")
connection=(ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ExitOnForwardFailure=yes)
"${connection[@]}" -N -R "127.0.0.1:$port:127.0.0.1:$port" -R "127.0.0.1:$((port + 1)):127.0.0.1:$((port + 1))" "$WINDOWS_HOST" &
tunnel=$!
sleep 2
"$here/windows.sh" <<P
\$env:Path = 'C:\\b\\wired-build\\libwired;' + [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
\$env:WIRED_TEXTS = 'C:\\b\\wm\\wired\\WiredMac\\Localizable.xcstrings'
\$program = Get-ChildItem C:\\b\\wm-build -Recurse -Filter WiredProbe.exe | Select-Object -First 1
\$process = Start-Process \$program.FullName -ArgumentList '127.0.0.1:$port' -NoNewWindow -PassThru -RedirectStandardOutput C:\\b\\probe.log -RedirectStandardError C:\\b\\probe.err
\$handle = \$process.Handle
if (-not \$process.WaitForExit(30000)) { \$process.Kill(); 'it did not end' }
Get-Content C:\\b\\probe.log, C:\\b\\probe.err -Encoding UTF8 | Select-Object -First 40
"exit \$(\$process.ExitCode)"
P
kill $tunnel
exec 3>&-
wait
rm -r "$folder"
