# CLAUDE.md

Wired Classic for Windows and Linux: the Mac client in SwiftUI from the [wired](https://github.com/docmeth02/wired) repository, with [TepUI](https://github.com/vindhyadatascience/TepUI) in place of SwiftUI. Background and measurements are in `docs/RESEARCH.md`.

**Keep "State" and "Plan" up to date: change them in the same commit as the work.**

## State

*28 December 2026. The trial on Windows has not started. Its test machine has all tools.*

| | |
|---|---|
| Core on Linux | builds from the unchanged sources of v2.0-beta2 (arm64, Docker). `run-probe.sh` passes in English and German: two users, TLS 1.3, chat, topic, a folder, leaving |
| `libwired` on Windows | 44 of 54 files compile with MinGW and thin adapter headers (sources of 2.1); nothing linked or run |
| Swift on Windows | 6.4.4 compiles and runs a small program. It printed the date in English and in UTC, although Windows was German |
| TepUI | tried on Linux with commit aff6d768 and the sources of 2.1; not tried on Windows. Its fork doesn't exist yet |
| Window with the sources of 2.0 | not built yet; `Sources/Window` and its target were written for 2.1 |
| GitHub | this repository is only local so far |

**Next:** step 1.1 of the plan.

## Plan

Goal: the client on Windows and Linux. No server on Windows, no port of the server app. Server settings come into the client with a later extension of rfc4, which is made in the `wired` project.

1. **Trial on Windows**, with the sources of v2.0-beta2. Each step can end it:
   1. Swift loads `libwired` as a DLL built with MinGW.
   2. Log in to a real `wired`, send and receive, without a window.
   3. A window with TepUI and a simple chat.
   4. Coloured and bold text with clickable links in one line, 1,000 lines scroll smoothly, umlauts and emoji can be typed. Screen readers are noted, but don't decide.

   The server is a throwaway one with made-up accounts on the development Mac. After each round: a short report with images, then go on unless stopped. At the end the user tries a ZIP on a real Windows 11 PC, with Defender turned on.
2. **Preview 1** for both systems: connecting, bookmarks, passwords, chat, private messages, user list, news, notifications.
3. **Later previews:** files and transfers.
4. **After 2.1:** move the submodule to its sources, add boards, stored history, pictures and formatting. Then the MVP is complete. Accounts and other administration follow.

**Stop rule:** if TepUI fails on Windows, first extend it in our fork or write the transcript as a native WinUI view inside it. If the goals are still not met, the project stops. There is no fixed limit.

### Decisions

- **Connection:** `libwired` is ported to Windows as far as the client needs it, and is the only connection layer on all systems. Nothing of it goes into TepUI.
  - `net/wi-socket.c` is the real work: errors, `recv`/`send`/`closesocket`, timeouts, non-blocking mode. Then time zones, signals, network addresses, regular expressions, home folder.
  - Processes, terminal, syslog and walking through folders are left out, with empty versions where they are registered at startup.
  - The tests of `libwired` run on Windows too, and keep passing on Mac and Linux.
- **TepUI:** a public fork, synced at set times. Pull requests to its author at usable milestones.
- **Shared sources** in `wired/WiredMac` are changed for all systems only after the 2.1 beta; until then stand-ins in `Sources/`.
- **Transcript:** written new, prepared for replies, reactions, pictures and older messages.
- **Systems:** Windows 11 on Intel/AMD, Windows 10 without promises. Linux as Flatpak. Native look on each.
- **Releases:** same number as the Mac version plus "preview". Windows as ZIP, unsigned at first, then an application to SignPath. A notice about new versions with a link; later the automatic update that the Mac client gets after 2.1. Not on Flathub, whose rules on AI-generated code don't fit.
- **Name:** Wired Classic, as on the Mac from before 2.0 final on.

### Open

- Are graphics in the VM fast enough to judge scrolling? If not, VMware Fusion or the PC.
- Does SignPath accept the parts of WinUI and .NET that are shipped along?
- `O_NOFOLLOW_ANY` is only `O_NOFOLLOW` on Linux; downloads need `openat2` before a release.
- The stand-ins for 2.1 (pictures, link addresses, rights) were removed for 2.0. They are in the research worktree, branch `multiplatform` of the `wired` repository on the development Mac, uncommitted.
- Dates in the language and time zone of the system on Windows.

## Rules

- Commits and pushes to this repository and the fork of TepUI are free. **Every push to the `wired` repository needs the user's approval**, and so do releases, issues and pull requests to others.
- Changes to `libwired` go to the branch `libwired-windows` in the submodule, which starts at v2.0-beta2. The submodule may only point to a commit that is on GitHub.
- No signatures of AI tools in commits, pull requests or texts. The author is docmeth02.
- Addresses, accounts and keys of test machines are only in `local/`, which is ignored. Read `local/NOTES.md` before working on the Windows VM.

## Layout

| Folder | What |
|---|---|
| `wired` | Submodule, not changed here except on its own branch |
| `Sources/Linux` | Counterparts of the files that only wrap macOS, partly only stand-ins |
| `Sources/Modules` | Small modules with the names of Apple's, so that shared sources need no `#if` |
| `Sources/WiredProbe` | Two users on a real server, without a window |
| `Sources/Window` | The trial window, only built if `TEPUI` is set |
| `scripts` | `run-probe.sh`, `run-window.sh`, `test-window.sh`; `windows.sh` runs PowerShell on the test machine |

## Building and testing

On Linux in Docker; the sources are mounted read-only and built from a copy.

```sh
docker build -t wired-multiplatform - < Dockerfile
docker run -it -v "$PWD":/src:ro wired-multiplatform bash
cmake -G Ninja -S /src/wired -B /b -DBUILD_TESTING=OFF -DCMAKE_C_FLAGS="-include stdlib.h" && ninja -C /b libwired wired
cp -r /src /p && cd /p && WIRED_BUILD=/b swift build --product WiredProbe
scripts/run-probe.sh /b .build/debug/WiredProbe
```

`-include stdlib.h` replaces an include that `wi-p7-socket.c` lacks for new versions of Clang. It can go once the branch `libwired-windows` has the fix.

The window needs a checkout of TepUI: `TEPUI=<folder> WIRED_BUILD=/b swift build --build-system native -j 1`. With more jobs TepUI needs over 5 GB of memory.
