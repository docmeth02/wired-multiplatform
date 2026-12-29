#!/bin/bash
# Tests the model of the server app on Linux: linux-server-tests.sh <build folder of wired> [class of tests[/test]]
# SCRATCH is the build folder.
set -euo pipefail
cd "$(dirname "$0")/.."
wired=$(realpath "$1"); shift
export WIRED_PROGRAM=server
scratch=${SCRATCH:-.build-server}
arguments=(--build-system native -j "${JOBS:-2}" --scratch-path "$scratch")
python3 scripts/server-tests.py
# With that of the build before, the package manager builds everything and then reports an unknown build description.
rm -f "$scratch/debug.yaml" "$scratch"/*/debug/description.json
swift build "${arguments[@]}" --build-tests
folder=$scratch/debug
# The model finds these beside itself.
cc -std=gnu17 -O1 -Wall -Wextra -o "$folder/wired-server-agent" Sources/ServerAgent/linux.c $(pkg-config --cflags --libs gio-2.0)
cp "$wired/wired/wired" "$folder/"
rm -rf "$folder/Defaults"
cp -R wired/wired/run "$folder/Defaults"
mkdir -p "$folder/Defaults/etc"
cp "$wired/wired/etc/wired.conf" "$folder/Defaults/etc/"
export LANG=C.UTF-8 LC_ALL=C.UTF-8
[ $# -eq 0 ] || exec "$folder/WiredMultiplatformPackageTests.xctest" "$@"
# Each class has its own data folders and ports, so they can run at the same time.
logs=$(mktemp -d); trap 'rm -rf "$logs"' EXIT
classes=$(grep -rhoE '^final class \w+Tests: ServerAppTestCase' tests/WiredServerTests | cut -d' ' -f3 | tr -d :)
declare -A running
for class in $classes; do
	"$folder/WiredMultiplatformPackageTests.xctest" "WiredServerTests.$class" > "$logs/$class" 2>&1 &
	running[$class]=$!
done
status=0
for class in $classes; do
	wait "${running[$class]}" || { status=1; echo "failed: $class"; }
	cat "$logs/$class"
done
exit $status
