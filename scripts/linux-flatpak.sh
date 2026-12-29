#!/bin/bash
# Puts the client together on Linux as one file that Flatpak can install: linux-flatpak.sh <file.flatpak>
# Needs flatpak-builder, elfutils and the runtime of packages/com.zanka.WiredClassic.yml, and the variables TEPUI and WIRED_BUILD
# as Package.swift does. SCRATCH is the build folder; JOBS=1 needs the least memory.
set -euo pipefail
file=$(realpath -m "$1")
cd "$(dirname "$0")/.."
id=com.zanka.WiredClassic
arguments=(--build-system native -c release -j "${JOBS:-2}" --scratch-path "${SCRATCH:-.build}" --product WiredWindow)
swift build "${arguments[@]}"
built=$(swift build "${arguments[@]}" --show-bin-path)
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
mkdir -p "$folder/app/bin" "$folder/app/lib"
cp "$built/WiredWindow" "$folder/app/bin/wired-classic"
cp -R "$built"/*.resources "$folder/app/bin/"
cp packages/Info.plist "$folder/app/bin/"
# Swift is the only library that the runtime doesn't have.
ldd "$built/WiredWindow" | awk '$3 ~ /\/swift\/linux\// { print $3 }' | xargs cp -t "$folder/app/lib"
version=$(sed -n '/CFBundleShortVersionString/{n;s/.*<string>\(.*\)<.*/\1/p;}' packages/Info.plist)
cp packages/$id.* "$folder/app/"
sed -i "s/@VERSION@/$version/; s/@DATE@/$(date -u +%F)/" "$folder/app/$id.metainfo.xml"
flatpak-builder --force-clean --user --disable-rofiles-fuse --state-dir="$folder/state" --repo="$folder/repo" "$folder/build" "$folder/app/$id.yml"
# The other libraries have to be in the runtime with the same names.
if flatpak-builder --run "$folder/build" "$folder/app/$id.yml" ldd -r /app/bin/wired-classic 2>&1 | grep -E 'not found|undefined'; then exit 1; fi
flatpak build-bundle --runtime-repo=https://flathub.org/repo/flathub.flatpakrepo "$folder/repo" "$file" $id
ls -lh "$file"
