#!/bin/bash
# Copies the package to the Windows test machine and builds it there, after windows-libwired.sh: windows-swift.sh [arguments of swift build]
# TEPUI is the folder of TepUI there; SCRATCH is the build folder.
# WIRED_PROGRAM=server builds the server app, after windows-server.sh. With WIRED_CORE=1, only what has no window is built, for tests.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "$here/.."
sources='C:\b\wm' libraries=C:/b/wired-build
tests=(); [ ! -d tests ] || tests=(tests)
[ "${WIRED_PROGRAM:-}" != server ] || { sources='C:\b\ssw'; libraries=C:/b/server-build; }
COPYFILE_DISABLE=1 tar cf - Package.swift Sources packages wired/WiredMac wired/WiredServer wired/libwired/windows wired/wired/wired/rightrules.c wired/wired/wired/rightrules.h wired/wired/run scripts ${tests[@]+"${tests[@]}"} | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	"(for %d in (Sources wired) do @if exist $sources\\%d rmdir /s /q $sources\\%d) & (if not exist $sources mkdir $sources) & tar xf - -C $sources"
"$here/windows.sh" <<P
\$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
\$env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT','User')
\$env:WIRED_BUILD = '$libraries'
\$env:WIRED_PROGRAM = '${WIRED_PROGRAM:-}'
\$env:TEPUI = '${TEPUI:-C:/tepui/src}'
\$env:WIRED_CORE = '${WIRED_CORE:-}'
if (-not \$env:WIRED_CORE) { Remove-Item Env:WIRED_CORE -ErrorAction SilentlyContinue }
Set-Location '$sources'
cmd /c "swift build --scratch-path ${SCRATCH:-C:/b/wm-build} $* > C:\\b\\swift.log 2>&1"
\$result = \$LASTEXITCODE
"swift: \$result"
Get-Content C:\\b\\swift.log -Encoding UTF8 | Select-String -Pattern 'error:|error ' | Where-Object { \$_.Line -notmatch 'nonzero exit' } | ForEach-Object { \$_.Line } | Sort-Object -Unique | Select-Object -First 50
Get-Content C:\\b\\swift.log -Tail 3
exit \$result
P
