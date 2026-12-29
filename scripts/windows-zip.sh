#!/bin/bash
# Puts the client together on the Windows test machine as a folder that needs nothing else, and gets it as a ZIP:
# windows-zip.sh <file.zip>, after windows-libwired.sh. Builds without debugging aids, which takes a while.
# WIRED_PROGRAM=server does that with the server app, after windows-server.sh and windows-server-agent.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name='Wired Classic' window=WiredWindow icon=WiredClassic scratch=C:/b/wr sources='C:\b\wm'
[ "${WIRED_PROGRAM:-}" != server ] || { name='Wired Classic Server' window=WiredServerWindow icon=WiredClassicServer scratch=C:/b/sr sources='C:\b\ssw'; }
TEPUI=C:/tepui/src SCRATCH=$scratch "$here/windows-swift.sh" -c release --product $window
echo "& powershell -NoProfile -ExecutionPolicy Bypass -File '$sources\scripts\windows-zip.ps1' '$name' $window.dll $icon $scratch '$sources'; exit \$LASTEXITCODE" |
	"$here/windows.sh"
"$here/windows-get.sh" C:/b/zip/wired.zip "$1"
