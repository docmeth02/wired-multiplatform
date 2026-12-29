#!/bin/bash
# Builds the program that runs the server on the Windows test machine: windows-server-agent.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "$here/.."
COPYFILE_DISABLE=1 tar cf - Sources/CServer Sources/ServerAgent | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(if not exist C:\b\agent mkdir C:\b\agent) & tar xf - -C C:\b\agent'
"$here/windows-bash.sh" <<'P'
cd /c/b/agent
gcc -std=gnu17 -O2 -g -Wall -Wextra -Wno-unused-parameter -municode -mwindows -static-libgcc -o wired-server-agent.exe Sources/ServerAgent/windows.c \
	-ladvapi32 -lshell32 -liphlpapi -lws2_32 || exit 1
P
