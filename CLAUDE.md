# CLAUDE.md

Wired Classic and Wired Classic Server for Windows and Linux. Both are the SwiftUI apps for the Mac from the [wired](https://github.com/docmeth02/wired) repository, with [TepUI](https://github.com/vindhyadatascience/TepUI) in place of SwiftUI.

Open tasks and the state of work are not in this file; `local/NOTES.md` says where they are. What doesn't work yet is in `docs/compatibility.md`.

## Versions

| Preview | Tag | Sources of `wired` |
|---|---|---|
| 1, 29 December 2026 | `v2.0-preview1` | 2.0 RC 1 |
| 2, 30 December 2026 | `v2.1-preview2` | 2.1 beta 1 |
| 3, 30 December 2026 | `v2.1-preview3` | 2.1 beta 1 |
| 4, 31 December 2026 | `v2.1-preview4` | 2.1 beta 2 |

The submodule points to the branch `libwired-windows` of `wired`, which has the port. TepUI comes from the branch `wired` of our fork [docmeth02/TepUI](https://github.com/docmeth02/TepUI). The next previews follow the versions for the Mac, and what people report comes first.

## Release

One release on GitHub for each preview, for example "Wired Classic 2.1 preview 4" with the tag `v2.1-preview4`, marked as a prerelease. It has four files:

| | Windows | Linux |
|---|---|---|
| Client | `Wired-Classic-2.1-preview4-windows.zip` | `Wired-Classic-2.1-preview4-linux.flatpak` |
| Server | `Wired-Classic-Server-2.1-preview4-windows.zip` | `Wired-Classic-Server-2.1-preview4-linux.flatpak` |

Only with the user's word, in this order:

1. Version in `packages/Info.plist`; the submodule points to a commit on GitHub.
2. Delete the build folders, build all four packages, and try each on a system without anything of ours.
3. In one commit: the section "Download" of `README.md` with links, "Versions" here.
4. Tag, release with the four files and their SHA-256, and what is known not to work.
5. `preview-…` goes into `main`. The README of `wired` shows `screenshots/windows-chat-*.png` and `linux-chat-*.png` from there, so these names stay.

The client finds newer versions through the releases of this repository.

## Decisions

- **Connection:** `libwired` is the only connection layer on all systems, on Windows as a DLL built with MinGW. Swift can't read its headers there, so `libwired/windows/include` has a header with the part that is needed; the build compares it with the real ones. A new function has to be added there.
- **Closing a socket** wakes no thread that waits for it on Windows; `wi_windows_cancel()` does that.
- **TepUI:** our fork is synced with its author at set times. Nothing of `libwired` goes into it.
- **Shared sources** in `wired/WiredMac` and `wired/WiredServer` are used unchanged; what is different is in `Sources`. The Objective-C classes of `WiredServer` have counterparts with the same names in `Sources/Server`.
- **Transcript:** written new, also for replies, reactions, pictures and older messages.
- **Input field:** the editor of TepUI with the formatting of the shared model. The marks of lists and quotations stand beside the text and are no part of it. Pasted text loses its formatting. One picker for emoji of our own, since the systems have none that an application can open.
- **Pictures** are decoded by the system (`Sources/CPictures`), except for the frames of a GIF, which `Sources/Modules/ImageIO` does itself. Everything there takes damaged files.
- **Passwords** are in the Credential Manager on Windows and the Secret Service on Linux, each with the server and login it belongs to, so that it never goes to another one.
- **Systems:** Windows 11 on Intel/AMD, Windows 10 without promises. Linux as a Flatpak, not on Flathub. Native look on each.
- **Signing:** the ZIP is unsigned at first, then an application to SignPath.
- **Versions:** the number of the Mac version plus "preview". A notice about new versions with a link; later the automatic update that the Mac client gets after 2.1.
- **The server** runs as the user who is signed in, built so that a service of Windows can follow without moving data. It goes on when the app is closed. On Windows an icon beside the clock shows it, opens the app and stops the server; on Linux there is none. Starting at login is off at first. On Windows its command needs backslashes, or Windows ignores it without a word. A small helper (`Sources/ServerAgent`) starts and watches the server: on Linux it takes commands through a socket in the data folder, because in the sandbox of a Flatpak the app can't see processes from before it was closed, on Windows through a named pipe.
- **Files of the server:** characters that Windows doesn't allow are stored as others that stand for them. Shortcuts (`.lnk`) are never followed, since a client could upload one that points anywhere. Further folders are shared through links. Data of a server on another system is not imported by itself, only from a backup.
- **Backup, restore and reset** are the model of the Mac app. `Files` and `FileCopier` have their counterparts in `Sources/Server/Model`, with the calls for each system in `FileCalls`. A backup is a plain folder here. The choice of the shared files is on the page, as the dialogs of the systems have no place for it.
- **Dialogs of the server app** are those of the system (`Sources/CDialogs`), because its model waits for the answer.

## Rules

- Commits and pushes to this repository and the fork of TepUI are free. **Every push to the `wired` repository needs the user's approval**, and so do releases and issues. Approved are own branches and pull requests against `libwired-windows` for the server.
- Bugs found in the Mac apps or `libwired` are not fixed here: they become a pull request against `protocol-1.2` in `wired`, or against `libwired-windows` if they only exist there, and are decided on there.
- The submodule may only point to a commit that is on GitHub.
- The author of commits, pull requests and texts is docmeth02, without any other signature. Commit messages are one plain sentence, with one or two more about the reason if it is not obvious.
- The tests are not part of this repository. Addresses, accounts and keys of test machines are only in `local/`, which is ignored; read `local/NOTES.md` before working on them. Images for the documentation only show invented content.

## Layout

| Folder | What |
|---|---|
| `wired` | Submodule, not changed here |
| `Sources/Start` | What starts the client. Everything else of it is the library `WiredCore`, which it imports with `@testable` |
| `Sources/Window` | The client: what the Mac app has in AppKit |
| `Sources/Server`, `Sources/ServerAgent` | The server app, and its helper in C |
| `Sources/Portable` | Counterparts of the files that only wrap macOS |
| `Sources/Linux`, `Sources/Windows` | What of the C library and the folders is different there |
| `Sources/Modules` | Small modules with the names of Apple's, so that shared sources need no `#if` |
| `Sources/CRights` | Which rights an account has, with the source of the server |
| `Sources/CPasswords`, `CPictures`, `CFileManager`, `CDialogs`, `CServer`, `CSQLite`, `CWired` | Services of both systems in C: password stores, reading pictures, showing a file, dialogs, files and processes of the server, SQLite, `libwired` |
| `Sources/Texts`, `Sources/Server/Texts` | Texts that the catalogues of the Mac apps lack, in five languages |
| `packages` | Icons, version, and what the Flatpak is made of |
| `scripts` | Building on Linux and on a Windows machine, and the packages |

## Building

A checkout of TepUI, branch `wired` of our fork, belongs beside this one; `TEPUI` is its folder. With `WIRED_CORE=1`, the package offers the library `WiredCore` without a window, for tests and for others who need the client's model. They add this folder by its path, with its submodule, as SwiftPM doesn't allow the compiler flags in packages that it fetches itself, and give `WIRED_BUILD` and `TEPUI` as absolute paths. `WIRED_PROGRAM=server` chooses the server app.

On Linux the packages of the `Dockerfile` are needed:

```sh
cmake -G Ninja -S wired -B build -DBUILD_TESTING=OFF && ninja -C build libwired wired
export TEPUI=<folder> WIRED_BUILD=$PWD/build
swift build --build-system native -j 1 --product WiredWindow
WIRED_PROGRAM=server swift build --build-system native -j 1 --scratch-path .build-server --product WiredServerWindow
JOBS=1 scripts/linux-flatpak.sh <file.flatpak>    # also with WIRED_PROGRAM=server
```

Each job more needs over 2 GB of memory; a release build needs over 6 GB in all.

On a Windows machine with Swift, MSYS2 and SSH, from the Mac; `local/windows` has its address:

```sh
scripts/windows-libwired.sh libwired             # the DLL
scripts/windows-server.sh                        # the server
scripts/windows-server-agent.sh                  # its helper
TEPUI=C:/tepui/src SCRATCH=C:/b/ww scripts/windows-swift.sh --product WiredWindow
TEPUI=C:/tepui/src SCRATCH=C:/b/sw WIRED_PROGRAM=server scripts/windows-swift.sh --product WiredServerWindow
scripts/windows-zip.sh <file.zip>                # the client in a folder that needs nothing else
WIRED_PROGRAM=server scripts/windows-zip.sh <file.zip>    # the server app
```

`windows.sh` runs PowerShell from stdin there, `windows-bash.sh` a script in MSYS2.

**Delete the build folders before packages that somebody gets**, and after TepUI was changed: SwiftPM doesn't compile everything again that depends on a changed type.
