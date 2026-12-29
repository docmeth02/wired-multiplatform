#!/bin/bash
# Creates files for a test server: test-files.sh <its folder>
set -eu
source=$(cd "$(dirname "$0")/.." && pwd)
cd "$1"
mkdir -p "Audio/Field Recordings" Pictures Incoming
echo 'Read me first.' > readme.txt
head -c 300000 /dev/zero > Audio/birds.mp3
head -c 40000000 /dev/urandom > "a long name of an archive that does not fit into its column, however wide it is.zip"
cp "$source/tests/pictures/avatar.png" Pictures/
for number in $(seq 200); do echo "$number" > "Audio/Field Recordings/Recording $number.txt"; done
