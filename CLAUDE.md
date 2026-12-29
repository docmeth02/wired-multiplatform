# CLAUDE.md

Wired Classic for Windows and Linux: the Mac client in SwiftUI from the [wired](https://github.com/docmeth02/wired) repository, with [TepUI](https://github.com/vindhyadatascience/TepUI) in place of SwiftUI. Background and measurements are in `docs/RESEARCH.md`.

**Keep "State" and "Plan" up to date: change them in the same commit as the work.**

## State

*29 December 2026. The trial is passed, also on a real PC. Preview 1 has the main window of the Mac app, with several servers, bookmarks and saved passwords, pictures and details of people, the chat, private messages, notifications, the files with transfers and previews, the search, and the menus and settings for all this.*

| | |
|---|---|
| Core on Linux | builds with the unchanged client sources of v2.0-beta3 (arm64, Docker). `run-probe.sh` passes in English and German: two users, TLS 1.3, chat, topic, a folder, leaving |
| Linux on Intel | a laptop with Ubuntu 26.04: all 127 tests of the C programs pass (the server tests need `::1 localhost` in `/etc/hosts`, which Ubuntu 26.04 leaves out), `run-probe.sh` too, and the window works on a virtual screen (184 MB with 1,000 lines). On its real screen the trial opened, connected as administrator and showed chat and files. Of the server tests 413 pass; four in `test_ipv6.py` fail, because they expect `localhost` to lead to `::1`, which it doesn't on Ubuntu |
| `libwired` on Windows | one DLL of 10 MB, built with MinGW, that needs nothing but Windows. All 94 tests that apply pass; 30 for files, settings, logs, dates in texts and signals are left out there. On Mac and Linux all 122 pass |
| Core on Windows | builds with the unchanged client sources of v2.0-beta3. `windows-probe.sh` passes: the same as on Linux, but in English, since it has no window and with that no TepUI |
| TepUI | branch `wired` of our fork [docmeth02/TepUI](https://github.com/docmeth02/TepUI), with everything of upstream up to 2406e947 (28 December 2026). Changed there for Windows: language, formats and time zone of the system, whole characters from text fields, Return after quick typing and for the default button of a form. On all systems: a file type has no description instead of its identifier, buttons with a stored closure as action are translated, and views with an empty `ArraySlice` can be compared, which ended the app on Windows as soon as it connected to a server with an empty chat. For the main window: what is in a `DisclosureGroup` in a list are rows of it, lines in a row are upright with something over them, widths on GTK keep to their limits, menus without entries keep their name, fields in forms show their label and can have several lines, the title of a page with its own toolbar and subtitles are shown, a page without a toolbar has a bar too, `ViewThatFits` on GTK chooses once instead of forever, notifications with the count at the icon of the app, sidebars have less space between their rows and take the whole height on Windows, and a key press there comes after the text typed before it. Each is a commit of its own, for pull requests to its author: 2 to 8 are accepted and come with one of the next merges (`ArraySlice`, translated titles, `@Entry`, first window, several rows, texts of .lproj folders, `CGColor`) |
| App for the server | works on Linux from the build folder: all pages, first password, starting and stopping, further folders. A server goes on when the window is closed. `Sources/Server` has counterparts of the Objective-C classes of `WiredServer` and `Sources/ServerAgent` the helper that runs the server. `linux-server-tests.sh` runs the tests of the Mac app for the model, taken over by `server-tests.py`, and our own beside them; `tests/server/agent.py` tests the helper, and `test-server-window.sh` uses the window on an invisible screen. Its own parts of the window are in `Sources/Server/Window`; dialogs are those of the system (`Sources/CDialogs`), because the model waits for the answer, and views don't change until then. On Windows the helper (`windows.c`) has the same commands over a named pipe, takes the server with it when it ends, and shows an icon beside the clock, which was not seen on a desktop yet. The model passes the same tests there; it uses the files through `libwired.dll`, so with the locks and rights of the server. Its dialogs are done and answered in a test, but not the window. Not done: the packages, and the columns of the access rights, whose texts wrap in the middle of words because TepUI thinks they are narrower. Not tried: quitting with unsaved changes, keeping the computer awake and start at login on a real desktop |
| Window | the `MainView` of the Mac app on Linux and Windows: sidebar with several servers and their pages, bookmarks, start page, the chat of the Mac app (see below), news, files (see below), accounts, settings for profile, bookmarks and connections, in the language of the system. It asks before it quits, and waits for passwords to be saved. In the VM a chat of 1,000 lines scrolls with 55 to 59 pictures a second in a release build (95 % of the gaps below 26 ms) and needs 218 MB. Umlauts and emoji can be typed, also fast, and a link opens the browser |
| People and chat | pictures are read by WIC on Windows and gdk-pixbuf on Linux (`Sources/CPictures`), only in the types and sizes that the Mac app takes, and in 64 pixels at most. `WiredProbe pictures` checks it with `tests/pictures`. The chat is written new (`TranscriptView`, `InputField`, `ChatPage`): grouped by speaker, a line above what is unread, a button for new lines below, the keys of the Mac app with Shift+Return for a new line, topic, private chats, saving as plain text. Text can be selected in one message at a time; "Copy" in the menu of a message takes all of it. Ctrl+F opens a bar above the chat (`TranscriptSearch`), which marks what it finds and begins with the newest message. A chat is saved as text or as RTF, which `RichText.swift` writes itself. `find-actions.ps1` tries both. |
| Messages and news | the pages of the Mac app, with unread counts in the sidebar and at the icon of the app. `SystemEventPresenter` of the Mac app shows the notifications through the module `UserNotifications` of our TepUI: `AppNotificationManager` on Windows, `GNotification` on Linux. `other-user.py` plays somebody else for the tests of both windows. Windows shows none of a program that runs elevated, as everything does in the VM, so `windows-window.sh` takes the rights from the app; a click on one is only tried there with a call of the same interface. GNOME needs the desktop file to be called `com.zanka.wired.Window.desktop` |
| Settings and menus | the pages profile, bookmarks, connections, chat, files and notifications, and `WiredCommands` with what there is yet. Next and previous server are Ctrl+Page Down and Page Up, as Linux takes Ctrl+Alt with the arrow keys for itself. The sounds have their names of the Mac, for which TepUI plays one of the system. Texts that the catalogue of the Mac app lacks are in `Sources/Texts`. `settings-actions.ps1` and `quit-actions.ps1` try it on Windows, `test-window.sh` on Linux. In the list of bookmarks on Linux the selected one is not marked yet, and in a very small window the page for notifications can't be read on Windows |
| Files | the pages for files, search and transfers of the Mac app; written new are the table (`FileTable`), the icons, the menus (`FileActions`), and what belongs to each system: `CLibrary.swift` with the calls that keep a download inside its folder, `DownloadLocation.swift` for Windows with names that it doesn't allow and the mark of the web, and `CFileManager`, which selects a file in Explorer or the file manager of Linux. `WiredProbe paths` checks the folders and names with links, reserved names and long paths. Previews are windows of their own for texts, "nfo" files and pictures (`PreviewView`); the file is removed when its window closes. `file-actions.ps1`, `info-actions.ps1` and `preview-actions.ps1` try it on Windows, `test-window.sh` on Linux. Missing: previews of RTF and PDF, dragging files, columns that can be made wider, a menu on the empty part of the list, and names for more types than "document" |
| ZIP for Windows | 140 MB, unpacked 402 MB. Starts without Swift, .NET or MSYS2 in the path, and connects from the start page with the keyboard. With Defender on and the ZIP marked as downloaded, nothing is found or removed; SmartScreen warns of an unknown publisher ("More info", "Run anyway"), the first start takes about 30 seconds and later ones 2 to 5. The first one crashed when it connected to a server with an empty chat; the second doesn't, and logs in to a real server with an account, typed or from a bookmark. These are from the trial. If the app ends by itself, the reason is in `%LOCALAPPDATA%\wired-window\errors.log` |
| Servers in the network | `Sources/Portable/ServiceBrowser.swift` asks for them itself with multicast DNS, on both systems, because Linux would need Avahi for it. `WiredProbe network` lists them, `WiredProbe errors` shows what a failed connection says; `dns-sd -R Name _wired._tcp local 2000` on a Mac announces one |
| Version and packages | the version is only in `packages/Info.plist`, which lies beside the program on both systems. `windows-zip.sh` gives the program its icon and version. `linux-flatpak.sh` makes the Flatpak of 23 MB, in the runtime of GNOME 51, from a release build. In its sandbox it only gets the folder for downloads; all others go through the file dialog |
| New versions | `UpdateNotice` asks GitHub for the releases once a day and tells about a newer one once; it can be turned off in the settings under Connections. `WIRED_RELEASES` is a list for tests |
| Passwords | in the Credential Manager on Windows and the Secret Service on Linux (`Sources/CPasswords`), each with the server and login it belongs to, so that it never goes to another one. `WiredProbe passwords` checks it; on Windows only in the session of the desktop, since there is no Credential Manager through SSH |
| `wired`, branch `libwired-windows` | v2.0-beta3, the port, and the fixes and the server of pull requests 1 to 6, all merged |
| Server on Windows | merged with pull request 6 on 29 December. It builds, runs in the foreground, announces itself in the network, and passes the tests of the server and all of `libwired`, except those for the tracker, sanitizers and what Windows doesn't have. Signals are named events, names that Windows forbids are stored with characters that stand for them, and files get rights for the user alone. Stand-ins of control characters are never turned back, except in exactly `Icon\r`: a client could fake messages of the server with them. The server of 2.1 will need SQLite on Windows. On a drive with exFAT it works without links, rights and a certificate of its own. Known limits: a folder can't be renamed while a file in it is open, and network folders (`\\server\share`) can't be shared. Not tried yet: a user without administrator rights, the question of the firewall, and folders with very many files |

**Next:** the round of the user and their friend in step 12 of preview 1, which has begun, and beside it the app for the server (see 3 below).

## Plan

Goal: the client on Windows and Linux. The server follows as a preview of its own, see below; work on it began on 29 December 2026. Server settings come into the client with a later extension of rfc4, which is made in the `wired` project.

1. **Trial on Windows**, with the sources of v2.0-beta2. *Passed on 28 December 2026*. The steps:
   1. *Done.* Swift loads `libwired` as a DLL built with MinGW.
   2. *Done.* Log in to a real `wired`, send and receive, without a window.
   3. *Done.* A window with TepUI and a simple chat.
   4. *Done.* Coloured and bold text with clickable links in one line, 1,000 lines scroll smoothly, umlauts and emoji can be typed. Screen readers are noted, but don't decide.

   The server is a throwaway one with made-up accounts on the development Mac. After each round: a short report with images, then go on unless stopped. At the end the user tries a ZIP on a real Windows 11 PC, with Defender turned on.
2. **Preview 1** for both systems, *begun*. In this order, each step reviewed by DeepSeek, and the finished work by Fable:
   1. *Done.* A clean base: the sources of v2.0-beta3 and what the trial left.
   2. *Done.* The main window: the sidebar of the Mac app with several servers, bookmarks, disconnecting.
   3. *Done.* Bookmarks with passwords (Credential Manager on Windows, Secret Service on Linux); add, edit and delete them. *Build for the user.*
   4. *Done.* People: pictures, idle and away, their info, own nick, status and picture.
   5. *Done.* The chat, written new instead of the AppKit view: topic, commands, private chats, prepared for 2.1. *Build for the user.*
   6. *Done.* Private messages, unread counts, notifications of the system, news checked. *Build for the user.*
   7. *Done.* Settings for all this, and the menus. *Build for the user.*
   8. *Done.* Files: open folders, sort, info and comments, new folders, move and delete. The logic is that of the Mac app; its table is AppKit and is written new.
   9. *Done.* Transfers: download and upload with queue and resume, also of folders, and their page. Before that, paths on both systems: links in the folder for downloads (`O_NOFOLLOW_ANY`) and names that Windows doesn't allow. *Build for the user.*
   10. *Done.* Search, find in the chat, saving a chat as rich text, servers in the network, and what was not tried before. Previews of RTF and PDF stay out of preview 1.
   11. *Done.* Packages: ZIP and Flatpak, icon, version number, a notice about new versions.
   12. All tests on both systems and the final review (*done, with what came out of it*), then a round of the user and their friend. Published only with the user's word.

   With this it does what the Mac app 2.0 does. Files and transfers were added on 28 December 2026. Accounts stay as in the trial.
3. **Server preview 1** (the user's word of 28 December 2026): the server of the 2.0 beta, before the features of Wired 1.2. Two parts:
   - `wired` on Windows. The port of `libwired` is a start, but leaves out what only servers need. *Done*, see above; on Linux it runs already.
   - An app like Wired Server on the Mac, for both systems. Its views are SwiftUI, but its model is written in Objective-C and has to be written again.
   Decided with the user on 29 December 2026:
   - *Running:* as the user who is signed in, on both systems; built so that a service of Windows can follow without moving data. The server goes on when the app is closed. On Windows an icon beside the clock shows it, opens the app and stops the server; on Linux there is none. Starting at login is a switch, off at first. On Linux the app runs a server of its own, not the service of the package.
   - *Files:* characters that Windows doesn't allow are stored as others that stand for them and turned back for clients. Shared files are in the data folder at first, with a button that opens it. Shortcuts (`.lnk`) are never followed, since a client could upload one that points anywhere. Data of a server on another system is not imported yet, only described.
   - *Beyond the Mac app:* a switch that keeps the PC awake while the server runs, and a button that shares further folders through links.
   - *How the app runs it:* a small helper program (`Sources/ServerAgent`) starts the server, watches it and goes on when the app is closed. On Windows it is also the icon beside the clock, so TepUI needs none. On Linux it takes commands through a socket in the data folder, because in the sandbox of a Flatpak the app can't see processes from before it was closed.
   - *Sources:* the Swift model and most pages of `WiredServer` are used as they are; its Objective-C classes get counterparts with the same names in `Sources/Server`.
   - *Packages:* Wired Classic Server, a ZIP of its own, and a Flatpak that may use the home folder and attached drives. `trackerd` stays on Linux and the Mac.
   - *Order:* the server with its tests on Windows first, then the app. The user and their friend get both together after the final review, nothing before. DeepSeek reviews the server often, at least after every part. The final review is by Fable, GLM 5.4 and DeepSeek, and by Codex once if its limit allows. Changes to `wired` are pull requests against `libwired-windows`; those to TepUI go to its author in small batches without asking each time.
4. **Preview 2 of the client:** Wired 1.2 (rfc4), once the sources of the 2.1 beta are there: move the submodule to them, add boards, stored history, pictures and formatting. Then the MVP is complete. Accounts and other administration follow.

**Stop rule:** if TepUI fails on Windows, first extend it in our fork or write the transcript as a native WinUI view inside it. If the goals are still not met, the project stops. There is no fixed limit.

### Decisions

- **Connection:** `libwired` is ported to Windows as far as the client needs it, and is the only connection layer on all systems. Nothing of it goes into TepUI.
  - `net/wi-socket.c` is the real work: errors, `recv`/`send`/`closesocket`, timeouts, non-blocking mode. Then time zones, signals, network addresses, regular expressions, home folder.
  - Processes, terminal, syslog and walking through folders are left out, with empty versions where they are registered at startup.
  - Its adapter is in `libwired/windows`. Swift can't read the headers of libwired there, so `wired-client.h` has the part that the client needs; the build compares it with the real ones. A new function has to be added there.
  - On Windows closing a socket wakes no thread that waits for it. `wi_windows_cancel()` does that, and `wi_test_socket_close_waiting` tests it.
  - Windows reports a refused connection only after two seconds, because it tries again.
  - The tests of `libwired` run on Windows too, and keep passing on Mac and Linux.
- **TepUI:** a public fork, synced at set times. Pull requests to its author at usable milestones.
- **Shared sources** in `wired/WiredMac` are changed for all systems only after the 2.1 beta; until then stand-ins in `Sources/`.
- **Transcript:** written new, prepared for replies, reactions, pictures and older messages.
- **Systems:** Windows 11 on Intel/AMD, Windows 10 without promises. Linux as Flatpak. Native look on each.
- **Releases:** same number as the Mac version plus "preview". Windows as ZIP, unsigned at first, then an application to SignPath. A notice about new versions with a link; later the automatic update that the Mac client gets after 2.1. Not on Flathub.
- **Name:** Wired Classic, as on the Mac from before 2.0 final on.

### Open

- Are graphics in the VM fast enough to judge scrolling? If not, VMware Fusion or the PC.
- Does SignPath accept the parts of WinUI and .NET that are shipped along?
- The stand-ins for 2.1 (pictures, link addresses, rights) were removed for 2.0. They are in the research worktree, branch `multiplatform` of the `wired` repository on the development Mac, uncommitted.
- Foundation knows neither the language nor, unless it is in English, the time zone of Windows. TepUI finds them out; `Sources/Portable/Formats.swift` gives them to what the shared sources format themselves.
- A page that takes the focus when it opens also does so while someone moves through the sidebar with the arrow keys. The Mac app looks at the current event for that.
- Up and down in the chat bring back what was sent only while the text is short, because TepUI doesn't tell in which line the cursor is.
- `/exec` is missing on Windows.
- Not tried in the window yet: private chats on several servers, and the arrow keys in the menus on Linux, which do nothing on a virtual screen without a window manager.
- Servers in the network are only looked for with IPv4 on the interface that the system prefers. With Hyper-V, WSL, Docker or a VPN the list may stay empty.
- An upload of a folder from Windows takes `desktop.ini` and `Thumbs.db` along, because the shared sources only leave out names with a dot at the beginning.
- `Sources/Windows/ReservedPaths.swift` is a copy with one other line, for paths that begin with a drive.
- On Linux a few pixels of a text that has moved can stay behind, such as the dots of an "Ü", with both renderers of GTK. Seen on a virtual screen.
- The menu of a person closes when somebody comes or goes meanwhile.
- The emoji panel of Windows is not tested.
- Links with `wired://` don't open the application yet.

## Rules

- Commits and pushes to this repository and the fork of TepUI are free. **Every push to the `wired` repository needs the user's approval**, and so do releases, issues and pull requests to others.
- Bugs found in the Mac client or `libwired` are not fixed here: they become a pull request against `protocol-1.2` in `wired`, or against `libwired-windows` if they only exist there, and are decided on there.
- Changes to `libwired` for the port go to the branch `libwired-windows` in the submodule, which starts at v2.0-beta2. The submodule may only point to a commit that is on GitHub.
- The author of commits, pull requests and texts is docmeth02, without any other signature. Commit messages are one plain sentence, with one or two more about the reason if it is not obvious.
- Addresses, accounts and keys of test machines are only in `local/`, which is ignored. Read `local/NOTES.md` before working on the Windows VM.

## Layout

| Folder | What |
|---|---|
| `wired` | Submodule, not changed here except on its own branch |
| `Sources/Portable` | Counterparts of the files that only wrap macOS, partly only stand-ins |
| `Sources/Linux`, `Sources/Windows` | What of the C library and the folders is different there |
| `Sources/Modules` | Small modules with the names of Apple's, so that shared sources need no `#if` |
| `Sources/WiredProbe` | Two users on a real server, without a window |
| `Sources/Server`, `Sources/CServer`, `Sources/ServerAgent` | The app that runs a server, built with `WIRED_PROGRAM=server`, and its helper |
| `Sources/CPasswords` | The password stores of both systems, in C |
| `Sources/CPictures`, `Sources/CFileManager` | Reading pictures, and showing a file in Explorer or the file manager |
| `Sources/Window` | The application: what the Mac app has in AppKit, only built if `TEPUI` is set |
| `packages` | Icon, version, and what the Flatpak is made of |
| `scripts` | `run-probe.sh`, `run-window.sh`, `test-window.sh`; `windows*.sh` for the Windows test machine, see below |

## Building and testing

On Linux in Docker; the sources are mounted read-only and built from a copy.

```sh
docker build -t wired-multiplatform - < Dockerfile
docker run -it -v "$PWD":/src:ro wired-multiplatform bash
cmake -G Ninja -S /src/wired -B /b -DBUILD_TESTING=OFF && ninja -C /b libwired wired
cp -r /src /p && cd /p && WIRED_BUILD=/b swift build --product WiredProbe
scripts/run-probe.sh /b .build/debug/WiredProbe
scripts/linux-server-tests.sh /b                 # the model of the server app; needs libglib2.0-dev
WIRED_PROGRAM=server TEPUI=<folder> swift build --build-system native --product WiredServerWindow
scripts/test-server-window.sh .build .build-server <folder for images>
```

On the Windows test machine, from the Mac; `local/windows` has its address. The probe needs a `wired` that was built on the Mac.

```sh
scripts/windows-libwired.sh libwired libwired-tests && scripts/windows-tests.sh
scripts/windows-swift.sh --product WiredProbe
scripts/windows-server.sh                        # the server, in C:\b\server-build
scripts/windows-server-agent.sh                  # the helper of the server app, with its tests
scripts/windows-server-tests.sh                  # the model of the server app, after the two above
scripts/windows-server-dialogs.sh <folder>       # its dialogs, answered with the keyboard of the desktop
scripts/windows-probe.sh <build folder of wired>
TEPUI=C:/tepui/src SCRATCH=C:/b/ww scripts/windows-swift.sh --product WiredWindow
WIRED_LINES=1000 WIRED_ACTIONS=scripts/chat-actions.ps1 scripts/windows-window.sh <build folder of wired> <folder for images> Chat
```

The last one uses the mouse of the test machine, so nobody else may. It has settings of its own (`WIRED_ID`). `scripts/bookmark-actions.ps1` saves a bookmark and connects with it. `scripts/windows-zip.sh <file.zip>` puts everything into a folder that needs nothing else, and `WIRED_APP` lets the script before it use the unpacked app.

On Linux `TEPUI=<folder> WIRED_BUILD=/b JOBS=1 scripts/linux-flatpak.sh <file.flatpak>` makes the Flatpak. The release build of TepUI's core needs over 6 GB of memory.

**Delete the build folders before packages that somebody gets** (`C:\b\wr`, `SCRATCH`), and after TepUI was changed or merged: SwiftPM doesn't compile everything again that depends on a changed type, which ended the tests of TepUI in the middle of a view. That takes 20 minutes on each machine instead of 3.

Of the live tests of TepUI for GTK, 8 fail on Ubuntu 26.04 with 10 issues, the same with the unchanged sources of its author (2406e947); on GitHub with an older Ubuntu all pass. They are about F10 and Shift+F10, the focus with another window in front, the types in a file dialog, the close button of a sheet, and colors (color scheme of a part, slider, delete). So only other failures there are ours.

`windows.sh` runs PowerShell from stdin there, `windows-bash.sh` a script in MSYS2.

The window needs a checkout of TepUI: `TEPUI=<folder> WIRED_BUILD=/b swift build --build-system native -j 1`. With more jobs TepUI needs over 5 GB of memory; with `-j 2` it just fits into the 7 GB of the laptop. Ubuntu needs the packages of the `Dockerfile` and `libedit-dev` for `wire`; Swift comes from swift.org.
