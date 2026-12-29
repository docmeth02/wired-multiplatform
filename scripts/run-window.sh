#!/bin/bash
# Shows the window on a virtual screen, connected to a server of this source folder, and saves an image of each page:
# run-window.sh <build folder> <WiredWindow> <folder for images> [language]
set -u
source=$(cd "$(dirname "$0")/../wired" && pwd)
folder=$(mktemp -d)
mkfifo "$folder/input"
WIRED_BIN="$1/wired/wired" python3 "$source/WiredMac/Tests/server.py" wired < "$folder/input" > "$folder/port" 2> "$folder/server.log" &
exec 3> "$folder/input"
for _ in $(seq 100); do [ -s "$folder/port" ] && break; sleep 0.1; done
export HOME="$folder" XDG_CONFIG_HOME="$folder" XDG_RUNTIME_DIR="$folder" LANG="${4:-en}" LANGUAGE="${4:-en}" GDK_BACKEND=x11 GSK_RENDERER=cairo
chmod 700 "$folder"
number=90
# Without a server, the window shows its start page.
for page in Start Chat Messages News Files Accounts; do
	(
		Xvfb ":$number" -screen 0 1040x700x24 > /dev/null 2>&1 & screen=$!
		sleep 0.7
		arguments=("127.0.0.1:$(head -1 "$folder/port")" admin secret "$page")
		[ "$page" = Start ] && arguments=()
		DISPLAY=":$number" WIRED_ID="wired-$page" dbus-run-session -- timeout 25 "$2" "${arguments[@]}" > "$3/$page.log" 2>&1 & window=$!
		sleep 9
		DISPLAY=":$number" import -window root "$3/$page.png"
		kill $window $screen 2> /dev/null
	) &
	number=$((number + 1))
done
sleep 14
exec 3>&-
pkill -P $$ 2> /dev/null
# The services that each window started for itself.
for service in $(grep -lsz "^XDG_RUNTIME_DIR=$folder\$" /proc/[0-9]*/environ | cut -d/ -f3); do kill "$service" 2> /dev/null; done
sleep 0.5
# A desktop mounts folders of its own here, which must not be deleted from.
for mount in "$folder/doc" "$folder/gvfs"; do while fusermount3 -uz "$mount" 2> /dev/null; do :; done; done
rm -rf --one-file-system "$folder"
