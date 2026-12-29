#!/bin/bash
# Uses the window of the server app on an invisible screen of Linux: sets the password, starts the server, connects to it, closes the
# window, opens it again and stops the server. Then it takes an image of each page.
# test-server-window.sh <build folder of the window> <build folder of linux-server-tests.sh> <folder for images> [language]
# Needs xvfb, xdotool, imagemagick, dbus-x11 and python3, and nothing else at port 2000.
set -uo pipefail
cd "$(dirname "$0")/.."
sources=$PWD window=$(realpath "$1")/debug model=$(realpath "$2")/debug language=${4:-de}
mkdir -p "$3"; images=$(realpath "$3")
status=0; processes=()

[ -z "$(ss -Hltn sport = :2000)" ] || { echo "port 2000 is in use"; exit 1; }
cp -R "$model/wired-server-agent" "$model/wired" "$window/"; rm -rf "$window/Defaults"; cp -R "$model/Defaults" "$window/"
folder=$(mktemp -d); data="$folder/Wired Data"; mkdir "$folder/Music"; echo song > "$folder/Music/song.txt"
export HOME=$folder XDG_CONFIG_HOME=$folder XDG_DATA_HOME=$folder XDG_RUNTIME_DIR=$folder WIRED_SERVER_ROOT="$data"
export LANG=C.UTF-8 LANGUAGE=$language GDK_BACKEND=x11 GSK_RENDERER=cairo DISPLAY=:170

finish() {
	[ -S "$data/agent" ] && python3 -c 'import socket, sys; s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.send(b"t")' "$data/agent"
	kill "${processes[@]}" 2>/dev/null; sleep 1
	for mount in gvfs doc; do fusermount3 -uz "$folder/$mount" 2>/dev/null; done
	rm -rf --one-file-system "$folder"
}
trap finish EXIT

check() { if eval "$2"; then echo "ok      $1"; else echo "FAILED  $1"; status=1; import -window root "$images/failed.png"; fi; }
serves() { [ -n "$(ss -Hltn sport = :2000)" ]; }
until_it() { for _ in $(seq 40); do eval "$1" && return; sleep 0.25; done; return 1; }
click() { xdotool mousemove "$1" "$2"; sleep 0.2; xdotool click 1; }
start_app() { "$window/WiredServerWindow" >> "$images/app.log" 2>&1 & app=$!; processes+=($app); sleep 7; }

Xvfb :170 -screen 0 940x740x24 > /dev/null 2>&1 & processes+=($!)
sleep 1; kill -0 "${processes[0]}" 2>/dev/null || { echo "the screen :170 is in use"; exit 1; }
eval "$(dbus-launch --sh-syntax)"; processes+=("$DBUS_SESSION_BUS_PID"); : > "$images/app.log"

start_app
import -window root "$images/password.png"
# The button that shows the password is between the two fields.
xdotool type --delay 30 secret; xdotool key Tab; sleep 0.2; xdotool key Tab; sleep 0.3; xdotool type --delay 30 secret; xdotool key Return; sleep 2
check "the server waits for the button" "kill -0 $app && ! serves"
ln -s "$folder/Music" "$data/files/Music"
click 365 158; check "the button starts the server" "until_it serves"
sleep 2; import -window root "$images/running.png"
check "a client opens a linked folder with the new password" "[ \"\$(PYTHONPATH='$sources/wired/tests/integration' python3 -c '
import client
with client.ControlConnection(2000) as connection:
    connection.login(\"admin\", \"secret\")
    print(*connection.list(\"/Music\")[0], connection.download(\"/Music/song.txt\"))')\" = \"/Music/song.txt b'song\\n'\" ]"
check "the window is still open" "kill -0 $app"
click 912 27; check "the window closes" "until_it '! kill -0 $app 2>/dev/null'"
check "the server goes on" "serves"
start_app; click 365 158; check "the button of the next window stops it" "until_it '! serves'"
kill "$app"; sleep 1

for page in overview accounts general advanced system log; do
	WIRED_PAGE=$page start_app
	import -window root "$images/$page.png"; check "the page $page" "kill -0 $app"; kill "$app"; sleep 0.5
done

exit $status
