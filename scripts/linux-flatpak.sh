#!/bin/bash
# Puts the client together on Linux as one file that Flatpak can install: linux-flatpak.sh <file.flatpak>
# Needs flatpak-builder, elfutils, patchelf and the runtime of packages/com.zanka.WiredClassic.yml, and the variables TEPUI and WIRED_BUILD
# as Package.swift does. SCRATCH is the build folder; JOBS=1 needs the least memory.
# WIRED_PROGRAM=server does that with the server app, whose server has to be in WIRED_BUILD as well.
set -euo pipefail
file=$(realpath -m "$1")
cd "$(dirname "$0")/.."
id=com.zanka.WiredClassic product=WiredWindow program=wired-classic
[ "${WIRED_PROGRAM:-}" != server ] || { id=com.zanka.WiredClassicServer; product=WiredServerWindow program=wired-classic-server; }
arguments=(--build-system native -c release -j "${JOBS:-2}" --scratch-path "${SCRATCH:-.build}" --product $product)
swift build "${arguments[@]}"
built=$(swift build "${arguments[@]}" --show-bin-path)
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
mkdir -p "$folder/app/bin" "$folder/app/lib"
cp "$built/$product" "$folder/app/bin/$program"
cp -R "$built"/*.resources "$folder/app/bin/"
cp packages/Info.plist "$folder/app/bin/"
if [ "${WIRED_PROGRAM:-}" = server ]; then
	gcc -std=gnu17 -O2 -Wall -o "$folder/app/bin/wired-server-agent" Sources/ServerAgent/linux.c $(pkg-config --cflags --libs gio-2.0)
	cp "$WIRED_BUILD/wired/wired" "$folder/app/bin/"
	# That of the runtime makes the server complain each time that it starts.
	ldd "$WIRED_BUILD/wired/wired" | awk '/libtinfo/ && $3 ~ /^\// { print $3 }' | xargs -r cp -t "$folder/app/lib"
	cp -R wired/wired/run "$folder/app/bin/Defaults"
	mkdir -p "$folder/app/bin/Defaults/etc"
	cp "$WIRED_BUILD/wired/etc/wired.conf" "$folder/app/bin/Defaults/etc/"
fi
# Otherwise it takes the libraries from the folder of Swift on this computer, if there is one with the same name.
patchelf --remove-rpath "$folder/app/bin/$program"
# Swift is the only library that the runtime doesn't have.
ldd "$built/$product" | awk '$3 ~ /\/swift\/linux\// { print $3 }' | xargs cp -t "$folder/app/lib"
version=$(sed -n '/CFBundleShortVersionString/{n;s/.*<string>\(.*\)<.*/\1/p;}' packages/Info.plist)
cp packages/$id.* "$folder/app/"
# The symbols that the theme of the system doesn't have.
cp -R packages/icons "$folder/app/"
# The sandbox hides those of the system.
[ "${WIRED_PROGRAM:-}" = server ] || cp -R packages/sounds "$folder/app/"
sed -i "s/@VERSION@/$version/; s/@DATE@/$(date -u +%F)/" "$folder/app/$id.metainfo.xml"
flatpak-builder --force-clean --user --disable-rofiles-fuse --state-dir="$folder/state" --repo="$folder/repo" "$folder/build" "$folder/app/$id.yml"
# The other libraries have to be in the runtime with the same names.
for name in $(cd "$folder/app/bin" && find . -maxdepth 1 -type f -perm -u+x); do
	if flatpak-builder --run "$folder/build" "$folder/app/$id.yml" ldd -r "/app/bin/$name" 2>&1 | grep -E 'not found|undefined'; then exit 1; fi
done
if [ "${WIRED_PROGRAM:-}" = server ] && flatpak-builder --run "$folder/build" "$folder/app/$id.yml" /app/bin/wired -v 2>&1 | grep 'no version information'; then exit 1; fi
flatpak build-bundle --runtime-repo=https://flathub.org/repo/flathub.flatpakrepo "$folder/repo" "$file" $id
ls -lh "$file"
