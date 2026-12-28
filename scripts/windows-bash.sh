#!/bin/bash
# Runs the bash script from stdin in MSYS2 on the Windows test machine, with these arguments.
set -eu
. "$(dirname "$0")/../local/windows"
script="C:/b/script-$$.sh"
arguments=
[ $# -gt 0 ] && arguments=$(printf ' "%s"' "$@")
connection=(ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=20 "$WINDOWS_HOST")
"${connection[@]}" "C:\\msys64\\usr\\bin\\tee.exe $script > NUL"
exec "${connection[@]}" "set MSYSTEM=UCRT64& set CHERE_INVOKING=1& set LANG=C.UTF-8& C:\\msys64\\usr\\bin\\bash.exe -l $script$arguments& del ${script//\//\\}"
