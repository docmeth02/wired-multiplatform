#!/bin/bash
# Builds the program that runs the server on the Windows test machine and tests it, after windows-server.sh: windows-server-agent.sh [test]...
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "$here/.."
COPYFILE_DISABLE=1 tar cf - Sources/CServer Sources/ServerAgent tests/server | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(if not exist C:\b\agent mkdir C:\b\agent) & tar xf - -C C:\b\agent'
"$here/windows-bash.sh" "$@" <<'P'
cd /c/b/agent
gcc -std=gnu17 -O2 -g -Wall -Wextra -Wno-unused-parameter -municode -mwindows -static-libgcc -o wired-server-agent.exe Sources/ServerAgent/windows.c \
	-ladvapi32 -lshell32 -liphlpapi -lws2_32 || exit 1
export PYTHONUTF8=1
python tests/server/agent.py wired-server-agent.exe /c/b/server-build/wired/wired.exe /c/b/server -v "$@" 2>&1 | tr -d '\r'
P
