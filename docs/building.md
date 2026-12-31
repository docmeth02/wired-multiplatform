# Building it yourself

[← Back to the README](../README.md)

```sh
git clone --recurse-submodules https://github.com/docmeth02/wired-multiplatform
git clone --branch wired https://github.com/docmeth02/TepUI
cd wired-multiplatform
```

## On Linux

You need Swift 6.4 and the packages that are in the `Dockerfile`. Then:

```sh
cmake -G Ninja -S wired -B build -DBUILD_TESTING=OFF
ninja -C build libwired wired
export TEPUI=$PWD/../TepUI WIRED_BUILD=$PWD/build
swift build --build-system native -j 1 --product WiredWindow
.build/debug/WiredWindow
```

With `WIRED_PROGRAM=server` and `--product WiredServerWindow` you get the server app; give it a build folder of its own with `--scratch-path`. The first build takes a while, and with more jobs than one it needs a lot of memory. `scripts/linux-flatpak.sh` makes the Flatpak of the client, or with `WIRED_PROGRAM=server` that of the server app.

## On Windows

The scripts `scripts/windows*.sh` build on a Windows machine that they reach with SSH. It needs Swift, MSYS2 with MinGW, .NET and the Windows App SDK. `local/windows` tells them where it is:

```sh
WINDOWS_HOST=<user>@<address>
WINDOWS_KEY=<file with the SSH key>
```

`windows-libwired.sh` builds the library, `windows-server.sh` the server, `windows-server-agent.sh` its helper, `windows-swift.sh` the windows and `windows-zip.sh` the ZIP file of the client, or with `WIRED_PROGRAM=server` that of the server app.

## What is where

| Folder | What |
|---|---|
| `wired` | The sources of the Mac apps, `libwired` and the server, as a submodule |
| `Sources/Start` | What starts the client |
| `Sources/Window` | The client, where the Mac app uses AppKit |
| `Sources/Server`, `Sources/ServerAgent` | The server app and its helper |
| `Sources/Portable` | What replaces services of macOS on both systems |
| `Sources/Linux`, `Sources/Windows` | What is different on each |
| `Sources/Modules` | Small modules with the names of Apple's |
| `Sources/C…` | Services of the systems in C |
| `packages` | Icons, version and the description of the Flatpak |
| `scripts` | Building and packaging |

Decisions and rules are in [CLAUDE.md](../CLAUDE.md), and what doesn't work yet in [What works and what doesn't yet](compatibility.md).
