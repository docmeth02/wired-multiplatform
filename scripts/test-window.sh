#!/bin/bash
# Uses the window like a user would: test-window.sh <build folder> <WiredWindow> <folder for images>
# WIRED_ONLY is a pattern of grep for the names of the windows to use, if not all.
set -u
source=$(cd "$(dirname "$0")/../wired" && pwd)
folder=$(mktemp -d); chmod 700 "$folder"
mkfifo "$folder/input"
WIRED_BIN="$1/wired/wired" python3 "$source/WiredMac/Tests/server.py" proxied < "$folder/input" > "$folder/port" 2> "$folder/server.log" &
exec 3> "$folder/input"
for _ in $(seq 100); do [ "$(wc -l < "$folder/port")" -ge 2 ] && break; sleep 0.1; done
"$(dirname "$0")/test-files.sh" "$(sed -n 2p "$folder/port")"
mkdir "$folder/Downloads"; echo "XDG_DOWNLOAD_DIR=\"$folder/Downloads\"" > "$folder/user-dirs.dirs"
export HOME="$folder" XDG_CONFIG_HOME="$folder" XDG_RUNTIME_DIR="$folder" LANG=de_DE.UTF-8 LANGUAGE=de GDK_BACKEND=x11 GSK_RENDERER=cairo
address="127.0.0.1:$(head -1 "$folder/port")"

# <display> <name> <page> <lines> <commands for xdotool>...
# The page Start is that to connect, without a server. All windows keep passwords in a keyring of this test.
use() {
	local display=":$1" name=$2 page=$3 lines=$4; shift 4
	grep -qE "${WIRED_ONLY:-.}" <<< "$name" || return 0
	Xvfb "$display" -screen 0 1040x700x24 > /dev/null 2>&1 & local screen=$!
	sleep 0.7
	local arguments=("$address" admin secret "$page")
	[ "$page" = Start ] && arguments=()
	# The settings belong to the identifier, so that a window doesn't change those of the others, unless it is to continue with them.
	DISPLAY="$display" WIRED_ID="wired-${settings:-$name}" WIRED_LINES=$lines WIRED_PICTURE="$source/../tests/pictures/avatar.png" dbus-run-session -- bash -c 'printf test | gnome-keyring-daemon --unlock --components=secrets > /dev/null 2>&1; exec "$@"' - \
		"$window" "${arguments[@]}" > "$images/$name.log" 2>&1 &
	sleep 9
	local process; process=$(pgrep -f "^$window${arguments[*]:+ ${arguments[*]}}\$" | while read -r id; do grep -qz "WIRED_LINES=$lines\$" /proc/$id/environ && grep -qz "DISPLAY=$display\$" /proc/$id/environ && echo "$id"; done | head -1)
	if [ -z "$process" ]; then echo "$name: the window has ended"; else
		local before after
		for step in "$@"; do case $step in sleep*) $step;; *) eval "DISPLAY=\"$display\" xdotool $step";; esac; sleep 0.8; done
		sleep 1.5
		before=$(awk '{print $14+$15}' /proc/$process/stat); sleep 3; after=$(awk '{print $14+$15}' /proc/$process/stat)
		echo "$name: $(awk '/VmRSS/{print int($2/1024)}' /proc/$process/status) MB, processor time until now $(awk "BEGIN{print $after/100}") s, while idle $(( (after-before)/3 )) %"
	fi
	DISPLAY="$display" import -window root "$images/$name.png"
	kill "$process" "$screen" 2> /dev/null
}

window=$2 images=$3
# The rows of the files begin at 98 and are 32 high: the archive, Audio, Drop Box, folder, Incoming, Pictures, readme.txt, Uploads.
use 124 files Files 0 "mousemove 400 290 click 1" & first=$!
use 125 files-opened Files 0 "mousemove 400 130 click --repeat 2 --delay 60 1" "sleep 1" "mousemove 400 130 click --repeat 2 --delay 60 1" "sleep 1" "mousemove 670 66 click 1" & second=$!
use 126 files-menu Files 0 "mousemove 400 130 click 3" & third=$!
use 127 files-columns Files 0 "mousemove 594 28 click 1" "sleep 1" "mousemove 330 82 click 1" "sleep 1" "key Down" "sleep 1" "key Right" "sleep 1" & fourth=$!
wait $first $second $third $fourth
use 128 files-several Files 0 "mousemove 400 130 click 1" "keydown shift mousemove 400 226 click 1 keyup shift" "keydown ctrl mousemove 400 290 click 1 keyup ctrl" & first=$!
use 129 files-new-folder Files 0 "mousemove 654 28 click 1" "sleep 1" "key ctrl+a" "type --delay 40 'Neue Uploads'" "sleep 1" & second=$!
use 130 files-delete Files 0 "mousemove 400 290 click 3" "sleep 1" "mousemove 420 517 click 1" "sleep 1" & third=$!
use 131 search Search 0 "type --delay 40 rec" "key Return" "sleep 2" & fourth=$!
wait $first $second $third $fourth
use 134 files-columns-again Files 0 "mousemove 594 28 click 1" "sleep 1" "mousemove 120 174 click 1" "sleep 1" "mousemove 120 282 click 1" "sleep 1" & third=$!
use 132 transfers Files 0 "mousemove 400 98 click --repeat 2 --delay 60 1" "sleep 1" "mousemove 400 130 click 1" "mousemove 793 287 click 1" "sleep 1" "mousemove 120 350 click 1" "sleep 1" & first=$!
use 133 files-preview Files 0 "mousemove 400 290 click 1" "sleep 1" "key ctrl+shift+y" "sleep 2" & second=$!
wait $first $second $third
find "$folder/Downloads" -type f | wc -l
# A list with a newer version, as GitHub has it. The version of the window itself is that of packages/Info.plist.
mkdir "$folder/releases"
printf '[{"tag_name": "v99.0-beta1", "draft": false}, {"tag_name": "v100.0", "draft": true}, {"tag_name": "latest", "draft": false}]' > "$folder/releases/list"
cp "$source/../packages/Info.plist" "$(dirname "$window")/"
python3 -u -m http.server --bind 127.0.0.1 -d "$folder/releases" 0 > "$folder/releases.port" 2> /dev/null & releases=$!
for _ in $(seq 50); do [ -s "$folder/releases.port" ] && break; sleep 0.1; done
export WIRED_RELEASES="http://127.0.0.1:$(grep -o 'port [0-9]*' "$folder/releases.port" | cut -d' ' -f2)/list"
use 136 update Start 0 "sleep 1" & second=$!
use 137 settings-connections Start 0 "sleep 1" "key Escape" "mousemove 98 610 click 1" "sleep 1" "mousemove 98 154 click 1" & third=$!
wait $second $third
kill $releases; rm "$(dirname "$window")/Info.plist"; unset WIRED_RELEASES
use 135 chat-found Chat 60 "key ctrl+f" "type --delay 40 'line 4'" "sleep 1" "key Return" "key Return" "sleep 1" & first=$!
wait $first
use 95 chat-typed Chat 0 "mousemove 520 612 click 1" "type --delay 40 'Hallo aus Linux <b>fett</b> & <span foreground=\"red\">rot</span>'" "key Return" & first=$!
use 96 disconnect Chat 0 "mousemove 205 127 click 1" & second=$!
use 97 collapsed Files 0 "mousemove 40 127 click 1" & third=$!
wait $first $second $third
use 98 settings Start 0 "mousemove 98 610 click 1" & first=$!
use 99 bookmark-saved Start 0 "mousemove 599 322 click 1" "type --delay 40 '$address'" "mousemove 468 394 click 1" "type --delay 40 admin" "mousemove 713 394 click 1" \
	"type --delay 40 secret" "mousemove 605 446 click 1" "mousemove 808 446 click 1" & second=$!
use 100 account-open Accounts 0 "mousemove 330 130 click 1" & third=$!
wait $first $second $third
# With the password that the one before has saved.
settings=bookmark-saved use 101 bookmark-opened Start 0 "mousemove 110 127 click 1" "mousemove 396 403 click 1" & first=$!
use 102 chat-1000 Chat 1000 "mousemove 520 300 click 4 click 4 click 4 click 4 click 4" & second=$!
# The Escape key answers with no, and the question can come again.
use 103 quit Chat 0 "mousemove 918 27 click 1" "key Escape" "mousemove 918 27 click 1" & third=$!
wait $first $second $third
use 104 person-menu Chat 0 "mousemove 751 123 click 3" & first=$!
use 105 profile Start 0 "mousemove 98 610 click 1" & second=$!
# The menu closes when others come or go, so this waits until the two windows before have ended.
use 106 person-info Chat 0 "sleep 4" "mousemove 751 123 click 3" "mousemove 722 244 click 1" & third=$!
wait $first $second $third
# Three lines, of which up brings back the first. A field with two lines is higher.
use 107 chat-history Chat 0 "mousemove 520 612 click 1" "type --delay 40 first" "key Return" "type --delay 40 second" "key Return" "key Up" "key Up" & first=$!
use 108 chat-lines Chat 0 "mousemove 520 612 click 1" "type --delay 40 'one line'" "key shift+Return" "type --delay 40 'and another'" & second=$!
use 109 chat-topic Chat 0 "mousemove 520 612 click 1" "type --delay 40 /top" "key Tab" "type --delay 40 'New topic'" "key Return" "type --delay 40 /unknown" "key Return" & third=$!
wait $first $second $third
# Somebody else is the first in the list and gets an invitation.
use 110 invited Chat 0 "mousemove 520 612 click 1" "type --delay 40 'I am here'" "key Return" "sleep 2" & first=$!
sleep 3
use 111 private-chat Chat 0 "mousemove 751 123 click 3" "mousemove 722 198 click 1" "sleep 1" & second=$!
use 112 chat-scrolled Chat 300 "mousemove 520 300 click 4 click 4 click 4 click 4 click 4" "mousemove 520 612 click 1" "key Prior" "key Prior" & third=$!
wait $first $second $third
# Somebody else writes to each window that opens from here on, and their answer comes to what is written to them.
python3 "$(dirname "$0")/other-user.py" "${address#*:}" 3 & other=$!
sleep 1
use 113 messages Messages 0 "sleep 3" "mousemove 330 120 click 1" "mousemove 700 612 click 1" "type --delay 40 'Hallo Bea'" "key Return" & first=$!
use 114 messages-unread News 0 "sleep 3" & second=$!
use 115 broadcast Messages 0 "sleep 3" "mousemove 330 120 click 1" & third=$!
wait $first $second $third
kill $other
# The first opens the settings, and the arrow keys go through its pages.
use 116 settings-chat Start 0 "mousemove 98 610 click 1" "sleep 1" "key Down Down Down" & first=$!
use 117 settings-notifications Start 0 "mousemove 98 610 click 1" "sleep 1" "key Down Down Down Down Down" & second=$!
use 118 menu Chat 0 "mousemove 228 28 click 1" "sleep 1" "key Down Down Down" "key Right" "sleep 1" & third=$!
use 142 menu-mouse Chat 0 "mousemove 228 28 click 1" "sleep 1" "mousemove 210 224 click 1" "sleep 1" & fourth=$!
wait $first $second $third $fourth
# The settings of files, and a choice in them.
use 138 settings-files Start 0 "mousemove 98 610 click 1" "sleep 1" "key Down Down Down Down" "sleep 1" "mousemove 697 232 click 1" & first=$!
# A text of the greatest length keeps its end when something is typed at its beginning, and the cursor stays there.
use 139 chat-full Chat 0 "mousemove 520 612 click 1" "type --delay 1 '$(printf 'full %.0s' $(seq 819))X'" "sleep 1" "key ctrl+Home" "type --delay 60 'abc'" "key ctrl+End" "sleep 1" & second=$!
wait $first $second
use 119 menu-key Chat 0 "mousemove 520 612 click 1" "type --delay 40 'still here'" "key ctrl+n" & first=$!
# The font is chosen in the settings, over a chat that shows it at once.
use 120 chat-font Chat 5 "mousemove 98 610 click 1" "sleep 1" "key Down Down Down" "mousemove 700 142 click 1" "sleep 1" "mousemove 700 400 click 1" "sleep 1" "mousemove 772 33 click 1" "sleep 1" & second=$!
wait $first $second
# Two new bookmarks in the settings. The next click is on the other one while a field has the cursor, or one is removed.
page='"mousemove 98 610 click 1" "sleep 1" "key Down" "sleep 1" "mousemove 231 561 click 1" "sleep 1" "mousemove 231 561 click 1" "sleep 1"'
eval use 121 settings-bookmarks Start 0 $page '"mousemove 560 290 click 1" "type --delay 20 ab" "mousemove 270 143 click 1" "mousemove 560 290 click 1" "type --delay 20 cd" "mousemove 270 180 click 1" "mousemove 560 137 click 1" "type --delay 20 Second"' & first=$!
eval use 122 settings-removed Start 0 $page '"mousemove 266 561 click 1" "sleep 1" "mousemove 483 349 click 1" "sleep 1"' & second=$!
# The question before it quits, answered with yes: the window is gone.
use 123 quit-answered Chat 0 "mousemove 932 28 click 1" "sleep 1" "mousemove 560 369 click 1" "sleep 2" & third=$!
wait $first $second $third
exec 3>&-
sleep 1
# The services that each window started for itself.
for service in $(grep -lsz "^XDG_RUNTIME_DIR=$folder\$" /proc/[0-9]*/environ | cut -d/ -f3); do kill "$service" 2> /dev/null; done
sleep 0.5
# A desktop mounts folders of its own here, which must not be deleted from.
for mount in "$folder/doc" "$folder/gvfs"; do while fusermount3 -uz "$mount" 2> /dev/null; do :; done; done
rm -rf --one-file-system "$folder"
