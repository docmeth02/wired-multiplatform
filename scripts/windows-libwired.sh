#!/bin/bash
# Copies libwired to the Windows test machine and builds it there with MinGW: windows-libwired.sh [target]...
# WIRED_SOURCES is another folder than the submodule.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
cd "${WIRED_SOURCES:-$here/../wired}"
COPYFILE_DISABLE=1 tar cf - --exclude __pycache__ CMakeLists.txt cmake libwired wired tests | ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST" \
	'(if not exist C:\b\wired mkdir C:\b\wired) & tar xf - -C C:\b\wired'
"$here/windows-bash.sh" "${@:-libwired}" <<'P'
cmake -G Ninja -S /c/b/wired -B /c/b/wired-build -DBUILD_TESTING=ON > /c/b/cmake.log 2>&1 || { grep -A8 Error /c/b/cmake.log | head -40; exit 1; }
ninja -k 0 -C /c/b/wired-build "$@" > /c/b/ninja.log 2>&1
echo "ninja: $?"
grep -E "error:|undefined reference|warning:" /c/b/ninja.log | sed "s/.*wired.libwired.//" | sort | uniq -c | sort -rn | head -60
P
