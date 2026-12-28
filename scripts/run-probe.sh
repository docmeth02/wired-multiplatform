#!/bin/bash
# Starts a server of this source folder and logs in to it with WiredProbe: run-probe.sh <build folder> <WiredProbe>
set -u
source=$(cd "$(dirname "$0")/../wired" && pwd)
folder=$(mktemp -d)
mkfifo "$folder/input"
WIRED_BIN="$1/wired/wired" python3 "$source/WiredMac/Tests/server.py" wired < "$folder/input" > "$folder/port" &
exec 3> "$folder/input"
for _ in $(seq 100); do [ -s "$folder/port" ] && break; sleep 0.1; done
XDG_CONFIG_HOME="$folder" WIRED_TEXTS="$source/WiredMac/Localizable.xcstrings" timeout 40 "$2" "127.0.0.1:$(head -1 "$folder/port")"
result=$?
exec 3>&-
wait
rm -r "$folder"
exit $result
