#!/bin/bash
# Uses the window like a user would: test-window.sh <build folder> <WiredWindow> <folder for images>
set -u
source=$(cd "$(dirname "$0")/../wired" && pwd)
folder=$(mktemp -d); chmod 700 "$folder"
mkfifo "$folder/input"
WIRED_BIN="$1/wired/wired" python3 "$source/WiredMac/Tests/server.py" wired < "$folder/input" > "$folder/port" 2> "$folder/server.log" &
exec 3> "$folder/input"
for _ in $(seq 100); do [ -s "$folder/port" ] && break; sleep 0.1; done
export HOME="$folder" XDG_CONFIG_HOME="$folder" XDG_RUNTIME_DIR="$folder" LANG=de_DE.UTF-8 LANGUAGE=de GDK_BACKEND=x11 GSK_RENDERER=cairo
address="127.0.0.1:$(head -1 "$folder/port")"

# <display> <name> <page> <lines> <commands for xdotool>...
use() {
	local display=":$1" name=$2 page=$3 lines=$4; shift 4
	Xvfb "$display" -screen 0 1040x700x24 > /dev/null 2>&1 & local screen=$!
	sleep 0.7
	DISPLAY="$display" WIRED_LINES=$lines dbus-run-session -- "$window" "$address" admin secret "$page" > "$images/$name.log" 2>&1 &
	sleep 9
	local process; process=$(pgrep -f "^$window .* $page" | while read -r id; do grep -qz "WIRED_LINES=$lines\$" /proc/$id/environ && grep -qz "DISPLAY=$display\$" /proc/$id/environ && echo "$id"; done | head -1)
	if [ -z "$process" ]; then echo "$name: the window has ended"; else
		local before after
		for step in "$@"; do eval "DISPLAY=\"$display\" xdotool $step"; sleep 0.8; done
		sleep 1.5
		before=$(awk '{print $14+$15}' /proc/$process/stat); sleep 3; after=$(awk '{print $14+$15}' /proc/$process/stat)
		echo "$name: $(awk '/VmRSS/{print int($2/1024)}' /proc/$process/status) MB, processor time until now $(awk "BEGIN{print $after/100}") s, while idle $(( (after-before)/3 )) %"
	fi
	DISPLAY="$display" import -window root "$images/$name.png"
	kill "$process" "$screen" 2> /dev/null
}

window=$2 images=$3
use 95 chat-typed Chat 0 "mousemove 520 607 click 1" "type --delay 40 'Hallo aus Linux <b>fett</b> & <span foreground=\"red\">rot</span>'" "key Return" & first=$!
use 96 account-open Accounts 0 "mousemove 330 85 click 1" & second=$!
wait $first $second
use 97 chat-1000 Chat 1000 "mousemove 520 300 click 4 click 4 click 4 click 4 click 4"
exec 3>&-
sleep 1
# The services that each window started for itself.
for service in $(grep -lsz "^XDG_RUNTIME_DIR=$folder\$" /proc/[0-9]*/environ | cut -d/ -f3); do kill "$service" 2> /dev/null; done
sleep 0.5
# A desktop mounts folders of its own here, which must not be deleted from.
for mount in "$folder/doc" "$folder/gvfs"; do while fusermount3 -uz "$mount" 2> /dev/null; do :; done; done
rm -rf --one-file-system "$folder"
