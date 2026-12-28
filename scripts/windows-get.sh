#!/bin/bash
# Copies files from the Windows test machine: windows-get.sh <C:/path>... <folder here>
set -eu
. "$(dirname "$0")/../local/windows"
target=${!#}
for path in "${@:1:$#-1}"; do scp -q -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$WINDOWS_HOST:$path" "$target"; done
