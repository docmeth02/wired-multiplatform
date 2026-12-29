#!/bin/bash
# Copies the package to the Windows test machine and builds it there, after windows-libwired.sh: windows-swift.sh [arguments of swift build]
# TEPUI is the folder of TepUI there, for the window; SCRATCH is the build folder.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "$here/.."
COPYFILE_DISABLE=1 tar cf - Package.swift Sources packages wired/WiredMac wired/libwired/windows scripts tests | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(if exist C:\b\wm\Sources rmdir /s /q C:\b\wm\Sources) & (if not exist C:\b\wm mkdir C:\b\wm) & tar xf - -C C:\b\wm'
"$here/windows.sh" <<P
\$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
\$env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT','User')
\$env:WIRED_BUILD = 'C:/b/wired-build'
\$env:TEPUI = '${TEPUI:-}'
if (-not \$env:TEPUI) { Remove-Item Env:TEPUI -ErrorAction SilentlyContinue }
Set-Location C:\\b\\wm
cmd /c "swift build --scratch-path ${SCRATCH:-C:/b/wm-build} $* > C:\\b\\swift.log 2>&1"
\$result = \$LASTEXITCODE
"swift: \$result"
Get-Content C:\\b\\swift.log -Encoding UTF8 | Select-String -Pattern 'error:|error ' | Where-Object { \$_.Line -notmatch 'nonzero exit' } | ForEach-Object { \$_.Line } | Sort-Object -Unique | Select-Object -First 50
Get-Content C:\\b\\swift.log -Tail 3
exit \$result
P
