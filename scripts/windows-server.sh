#!/bin/bash
# Copies the C sources to the Windows test machine and builds the server there with MinGW: windows-server.sh [target]...
# WIRED_SOURCES is another folder than the submodule.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "${WIRED_SOURCES:-$here/../wired}"
revision=$(git rev-list --count HEAD)
COPYFILE_DISABLE=1 tar cf - --exclude __pycache__ CMakeLists.txt cmake libwired wired trackerd tests WiredMac/Tests/styles.py WiredServer/Tests | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(if exist C:\b\server rmdir /s /q C:\b\server) & mkdir C:\b\server & tar xf - -C C:\b\server'
"$here/windows-bash.sh" "$revision" "$@" <<'P'
revision=$1; shift
cmake -G Ninja -S /c/b/server -B /c/b/server-build -DCMAKE_BUILD_TYPE=RelWithDebInfo -DBUILD_TESTING=ON -DWIRED_REVISION=$revision > /c/b/server-cmake.log 2>&1 || { grep -A8 Error /c/b/server-cmake.log | head -40; exit 1; }
ninja -k 0 -C /c/b/server-build "$@" > /c/b/server-ninja.log 2>&1
echo "ninja: $?"
grep -E "error:|undefined reference|warning:|note: expected" /c/b/server-ninja.log | sed "s/.*b.server.//" | sort | uniq -c | sort -rn | head -80
P
