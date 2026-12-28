# Wired Client and Wired Server on other systems: first research

> This is a record of the first research. The decisions since then are in [CLAUDE.md](../CLAUDE.md): Windows comes first, and `libwired` is ported. File names and commands below are those of the trial, not of this repository.

28 December 2026, on the code of `protocol-1.2-join` (86adf9b). "Tried" means built and run here, on Linux (arm64, Ubuntu 26.04 in Docker, Swift 6.4.4). Nothing was run on Windows, Android or a real Linux desktop.

## Result

1. **The client can go to Linux.** Everything below its views runs there and talks to a real `wired`, with Wired 1.2 and 1.1.
2. **Much of the interface can go along.** With TepUI in place of SwiftUI, the pages for news and accounts run on Linux from the unchanged files of the Mac app.
3. **SwiftCrossUI, our candidate until now, is not the best choice for this app.** It lacks too much of what our views use.
4. **The server app should not be ported.** The client with the planned remote settings does the same for every system.
5. **Windows is possible but open.** It needs work on the network layer and a computer to test on.

![Accounts on Linux](images/linux-accounts.png)

## The client without its views

| | Lines |
|---|---:|
| Shared sources (Files, Link, Model, Protocol) | 20,961 |
| of them in 15 files that only wrap macOS, left out on Linux | 1,992 |
| Written for Linux instead, partly only stand-ins | 629 |

One shared file needed a change: `Events.swift` now imports Observation itself. `libwired` lacked an `#include <stdlib.h>`, without which Clang 21 doesn't build it; that also concerns the server on new Linux systems.

`run-probe.sh` logs in two users and checks the user list, chat, topic, a folder and leaving. It passes for both protocol versions, in English and German.

**Still only stand-ins:** passwords (libsecret), servers on the local network (Avahi), decoding pictures, sounds, notifications, opening links, screen reader announcements. Downloads refuse a link only at the end of the path, macOS at any place; this has to be fixed before a release.

## The views

Our 69 files with views, compiled for Linux without changes:

| | TepUI | SwiftOpenUI |
|---|---:|---:|
| Files without errors | 31 | 3 |
| Errors in the views | 776 | 2,056 |

With TepUI, 26 more files have a few errors each, mostly from missing stand-ins. The other 12 files (about 5,000 lines) contain AppKit and need a counterpart: above all the transcript, the input field with formatting, the table of files and the pictures. That is the real work of a port.

SwiftCrossUI was not compiled with our views, because the source shows that it can't work: no `Form`, `Section`, `Label`, `LazyVStack`, `Grid`, context menus, keyboard shortcuts, toolbars, accessibility labels or text with several styles, and tables only on the Mac.

### The frameworks

| | For | Against |
|---|---|---|
| [TepUI](https://github.com/vindhyadatascience/TepUI) (Apache 2.0) | SwiftUI's own names; Linux, Windows, Android; reads our string catalogue; native GTK 4 and WinUI 3 | Very young: started in December 2026 by one author, no release yet. Needs over 5 GB of memory to build with several jobs |
| [SwiftCrossUI](https://github.com/moreSwift/swift-cross-ui) (MIT) | Since 2022, several authors, releases, 2,100 stars | The gaps above; the whole interface would be written a second time. Its rules want contributions with AI disclosed |
| [SwiftOpenUI](https://github.com/codelynx/SwiftOpenUI) (MIT) | Linux, Windows, web | One author; much less of SwiftUI than TepUI |
| [Adwaita for Swift](https://github.com/AparokshaUI/adwaita-swift) (MIT) | Good on GNOME | Last change on GitHub in October 2024; mainly Linux |
| [Qt Bridge for Swift](https://codeberg.org/qtproject/qtbridge-swift) | Qt behind it | Beta; interface in QML, so nothing is shared |
| [Skip](https://skip.dev) | Mature for Android | No desktop |

Another project has [tried SwiftCrossUI on Linux and Windows](https://github.com/hadrienl/polyvibe-dev/pull/715): 1,000 messages took 6 to 10 seconds to appear on Linux and 3 to 6 on Windows, and screen readers crash the Windows app ([issue 787](https://github.com/moreSwift/swift-cross-ui/issues/787), open). Its author still decided to use it.

### What was tried in the window

`window/` has a small window with TepUI. News and accounts are our files; the chat, the list of users and the files are simple new views.

- Typing, sending, choosing and showing an account work. HTML-like text in the chat is shown as it is.
- A chat with 1,000 lines used under one second of processor time from the start on. This is a debug build without a graphics card, and not comparable with the figures above.
- About 260 MB of memory in a debug build.
- **Seen on the way:** a few texts stay English in German ("Select All", the placeholder of the input field, "7 days"), and times are shown as in English. The cause of these is not known yet.
- **Not tried:** saving an account, real desktops, Wayland, input methods, screen readers, dragging files, dark mode, long use.

## The server app

Wired Server.app starts `wired` with launchd and edits its files on the same computer. On Linux, systemd and Docker already do the first part, and `wired-setup` creates the files. Only comfortable settings are missing there, and the proposal for remote settings, monitor and event log would bring them into the client, for servers on any system.

A port would need new code for the service, the certificate and the installation, for people who mostly run the server without a screen. A Windows version would first need `wired` itself there: 33 of the 54 C files of `libwired` include POSIX headers, and none has code for Windows.

## Windows

- `libwired` doesn't run there. The client only needs one TLS connection, so `Link/Socket.swift` could get a counterpart with OpenSSL. SwiftNIO is no way out yet, as far as could be found.
- TepUI on Windows shows all parts of a text alike, without links that can be clicked. Our chat needs both.
- TepUI also needs .NET for its host there.
