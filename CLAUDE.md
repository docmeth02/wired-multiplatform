# CLAUDE.md

Wired Classic and Wired Classic Server for Windows and Linux. Both are the SwiftUI apps for the Mac from the [wired](https://github.com/docmeth02/wired) repository, with [TepUI](https://github.com/vindhyadatascience/TepUI) in place of SwiftUI.

**Keep "State" and "Plan" up to date: change them in the same commit as the work.**

## State

*29 December 2026*

| | |
|---|---|
| Client | does what the Mac app 2.0 does, on both systems, except for the points under "Open". Packages: a ZIP of 140 MB for Windows, a Flatpak of 23 MB for Linux |
| Server on Windows | `wired` runs there since pull request 6 of the `wired` repository, with line endings of Windows and letters like ü in its folder since pull request 7 |
| App for the server | complete on both systems, also from its packages: a ZIP of 129 MB for Windows, a Flatpak of 23 MB for Linux |
| `wired`, branch `libwired-windows` | v2.0-rc1 with the port and the pull requests 1 to 9. Pull request 10 brings 2.1 beta 1 to it, and the submodule on `preview-2` points to that |
| TepUI | branch `wired` of our fork [docmeth02/TepUI](https://github.com/docmeth02/TepUI). Pull requests 2 to 8 are accepted by its author; the rest follows in small ones |

**Preview 1 is released** since 29 December 2026, tag `v2.0-preview1`. Its four packages were tried in new accounts, on Windows without administrator rights, and by the user.

**Preview 2 is in work** on the branch `preview-2`, with the sources of 2.1 beta 1. The server passes all of its tests on Windows and Linux with SQLite, and so does the model of the server app. Client and server app show all of their pages on both systems, also in German and dark. On Linux writing, menus, reactions, pictures, boards, profiles and changing the settings of the server were tried, on Windows all steps of the server app. **Next:** the menus of texts on Windows with a real mouse, the final review, then the packages. The README follows once the `wired` repository has its new one.

## Plan

1. **Preview 1**, client and server together, on the sources of 2.0 RC 1: released. What people report comes first now. When the README of `wired` has been redone for 2.1, this one follows in the same style.
2. **Preview 2:** Wired 1.2 (rfc4) with the sources of 2.1 beta 1 (tag `v2.1-beta1`): boards, stored history, pictures, formatting, and all of the administration in the client.
3. **Later:** resetting the server in its app, signing for Windows, a service of Windows.

### Release

One release on GitHub, "Wired Classic 2.0 preview 1", tag `v2.0-preview1`, marked as a prerelease. It has four files:

| | Windows | Linux |
|---|---|---|
| Client | `Wired-Classic-2.0-preview1-windows.zip` | `Wired-Classic-2.0-preview1-linux.flatpak` |
| Server | `Wired-Classic-Server-2.0-preview1-windows.zip` | `Wired-Classic-Server-2.0-preview1-linux.flatpak` |

Only with the user's word, in this order:

1. Version in `packages/Info.plist`; the submodule points to a commit on GitHub.
2. Delete the build folders, build all four packages, and try each on a system without anything of ours.
3. In one commit: the section "Download" of `README.md` with links, "State" here.
4. Tag, release with the four files and their SHA-256, and what is known not to work.
5. Description of the repository: without "trial, nothing to download yet".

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
- **Files of the server:** characters that Windows doesn't allow are stored as others that stand for them. Shortcuts (`.lnk`) are never followed, since a client could upload one that points anywhere. Further folders are shared through links. Data of a server on another system is not imported.
- **Dialogs of the server app** are those of the system (`Sources/CDialogs`), because its model waits for the answer.

## Open

- The server app doesn't offer to reset the server, as the Mac app does.
- Missing in the client: previews of RTF and PDF, dragging files, columns that can be made wider, `/exec` on Windows, opening `wired://` links.
- Servers in the network are only looked for with IPv4 on the interface that the system prefers. With Hyper-V, WSL, Docker or a VPN the list may stay empty.
- An upload of a folder from Windows takes `desktop.ini` and `Thumbs.db` along.
- A page that takes the focus when it opens also does so while someone moves through the sidebar with the arrow keys.
- Up and down in the chat bring back what was sent only while the text is short, because TepUI doesn't tell in which line the cursor is.
- The menu of a person closes when somebody comes or goes meanwhile.
- On Linux a few pixels of a text that has moved can stay behind.
- `Sources/Windows/ReservedPaths.swift` is a copy with one other line, for paths that begin with a drive.
- Server on Windows: a folder can't be renamed while a file in it is open, and network folders (`\\server\share`) can't be shared. The firewall asks about "wired" with a plain icon, only administrators can allow it, and the app doesn't notice when it is blocked. Another user of the computer can take the names of the events for the signals, so that stopping has no effect.
- Server app: in a narrow window, the texts of the access rights wrap in the middle of words. Not tried: quitting with unsaved changes.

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
| `Sources/Window` | The client: what the Mac app has in AppKit |
| `Sources/Server`, `Sources/ServerAgent` | The server app, and its helper in C |
| `Sources/Portable` | Counterparts of the files that only wrap macOS |
| `Sources/Linux`, `Sources/Windows` | What of the C library and the folders is different there |
| `Sources/Modules` | Small modules with the names of Apple's, so that shared sources need no `#if` |
| `Sources/CRights` | Which rights an account has, with the source of the server |
| `Sources/CPasswords`, `CPictures`, `CFileManager`, `CDialogs`, `CServer`, `CWired` | Services of both systems in C: password stores, reading pictures, showing a file, dialogs, files and processes of the server, `libwired` |
| `Sources/Texts`, `Sources/Server/Texts` | Texts that the catalogues of the Mac apps lack, in five languages |
| `packages` | Icons, version, and what the Flatpak is made of |
| `scripts` | Building on Linux and on a Windows machine, and the packages |

## Building

A checkout of TepUI, branch `wired` of our fork, belongs beside this one; `TEPUI` is its folder. With `WIRED_CORE=1` only what has no window is built, for tests. `WIRED_PROGRAM=server` chooses the server app.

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
