#!/bin/bash
# Tests the model of the server app on the Windows test machine, after windows-server.sh and windows-server-agent.sh:
# windows-server-tests.sh [class of tests[/test]]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "$here/.."
python3 scripts/server-tests.py
COPYFILE_DISABLE=1 tar cf - Package.swift Sources wired/WiredMac wired/WiredServer wired/wired/run scripts tests | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(for %d in (Sources tests wired) do @if exist C:\b\sm\%d rmdir /s /q C:\b\sm\%d) & (if not exist C:\b\sm mkdir C:\b\sm) & tar xf - -C C:\b\sm'
"$here/windows.sh" <<P
\$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User') + ';C:\\b\\server-build\\libwired'
\$env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT','User')
\$env:WIRED_BUILD = 'C:/b/server-build'
\$env:WIRED_PROGRAM = 'server'
\$libraries = Get-ChildItem "\$env:LOCALAPPDATA\\Programs\\Swift\\Platforms\\*\\Windows.platform\\Developer\\Library\\*\\usr\\bin64" -Directory
\$env:Path = ((\$libraries.FullName) -join ';') + ';' + \$env:Path
Set-Location C:\\b\\sm
cmd /c "swift build --build-tests --scratch-path C:/b/sm-build > C:\\b\\sm.log 2>&1"
\$result = \$LASTEXITCODE
"swift: \$result"
Get-Content C:\\b\\sm.log -Encoding UTF8 | Select-String -Pattern 'error:|error ' | Where-Object { \$_.Line -notmatch 'nonzero exit' } | ForEach-Object { \$_.Line } | Sort-Object -Unique | Select-Object -First 50
if (\$result) { Get-Content C:\\b\\sm.log -Tail 3; exit \$result }
\$ErrorActionPreference = 'Stop'
\$folder = 'C:\\b\\sm-build\\debug'
# The model finds these beside itself.
Copy-Item C:\\b\\agent\\wired-server-agent.exe, C:\\b\\server-build\\wired\\wired.exe, C:\\b\\server-build\\libwired\\libwired.dll \$folder
if (Test-Path \$folder\\Defaults) { Remove-Item -Recurse -Force \$folder\\Defaults }
Copy-Item -Recurse wired\\wired\\run \$folder\\Defaults
New-Item -ItemType Directory -Force \$folder\\Defaults\\etc | Out-Null
Copy-Item C:\\b\\server-build\\wired\\etc\\wired.conf \$folder\\Defaults\\etc
# Each class has its own data folders and ports, so they can run at the same time.
\$classes = if ('${1:-}') { '${1:-}' } else { 'AccountsTests', 'ModelTests', 'PortTests' }
\$running = foreach (\$class in \$classes) {
	\$log = "C:\\b\\sm-" + (\$class -replace '/', '-')
	Start-Process "\$folder\\WiredServerTests-test-runner.exe" "WiredServerTests.\$class" -NoNewWindow -PassThru -RedirectStandardOutput "\$log.out" -RedirectStandardError "\$log.err"
}
# Without having asked for the handle, there is no exit code later.
\$running | ForEach-Object { \$_.Handle } | Out-Null
\$running | Wait-Process -Timeout 150 -ErrorAction SilentlyContinue
\$running | Where-Object { -not \$_.HasExited } | ForEach-Object { "timeout: \$(\$_.Id)"; Stop-Process \$_ }
foreach (\$class in \$classes) {
	\$log = "C:\\b\\sm-" + (\$class -replace '/', '-')
	Get-Content "\$log.out", "\$log.err" -Encoding UTF8 | Select-String -Pattern 'error:|failed|Executed|Fatal' | Select-Object -First 40 | ForEach-Object { \$_.Line }
}
if (\$running | Where-Object { \$_.ExitCode -ne 0 }) { exit 1 }
P
