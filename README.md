# Wired Classic for Windows and Linux

**Your own place on the Internet for chat, boards, pictures and files.** No cloud, no company in between, just you and the people you invite. And no Mac needed any more.

**[Download](#download)** · **[Install on Windows](docs/windows.md)** · **[Install on Linux](docs/linux.md)** · **[Your own server](docs/server.md)** · **[Wired Classic for the Mac](https://github.com/docmeth02/wired)**

<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-chat-dark.png"><img src="screenshots/windows-chat-light.png" alt="The chat of a server in Wired Classic on Windows"></picture>

<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-chat-dark.png"><img src="screenshots/linux-chat-light.png" alt="The same chat in Wired Classic on Linux"></picture>

## Come say hi!

[Get Wired Classic](#download) and visit my server. Its address and an invitation code are on [the page of the Mac version](https://github.com/docmeth02/wired#come-say-hi).

## The good old Wired, now also here

Wired 1.x by Zanka Software was a small, fast and friendly way to run your own community, but only with a Mac. [Wired Classic](https://github.com/docmeth02/wired) has brought it back for current systems. This is its client and its server app for Windows and Linux.

They are the same apps as on the Mac, made from the same sources, with real controls of Windows 11 and GNOME. **Everybody can talk to everybody**, whatever system they are on, and programs that only know the old protocol can still join in.

## Talk

- **Read what you have missed.** The server keeps the public chat for some days, and a line shows where you stopped reading
- **Reply** to a line, **react** with an emoji, and correct what you have just written with the up arrow
- **Bold, italic, colors, links, quotations, lists and code**, messages with several lines, and `:emoji:` by name
- **Private messages** and private chats, whose texts the server never stores

## Show

- **Pictures** in the chat, in private messages and on boards: paste them or choose them with a button
- **Animated GIFs** that really move
- **Private by default:** the client removes place, time and camera from your photos before it sends them

## Discuss

<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-boards-dark.png"><img src="screenshots/linux-boards-light.png" alt="A message board with topics, replies, a picture and reactions on Linux"></picture>

**Boards** for everything that shouldn't scroll away, with topics, replies, pictures and unread marks. Open to everybody, or only to the accounts and groups you choose. The news are a board, too.

## Share

<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-files-dark.png"><img src="screenshots/windows-files-light.png" alt="The files of a server on Windows"></picture>

- **Files** with previews of texts and pictures, comments and search, and a list of what is new since your last visit
- **Transfers** that wait in a queue, continue where they stopped, and also take whole folders

| | |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-transfers-dark.png"><img src="screenshots/linux-transfers-light.png" alt="Running, waiting and finished transfers on Linux"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-messages-dark.png"><img src="screenshots/windows-messages-light.png" alt="Private messages on Windows"></picture> |
| **Transfers** in a queue | **Messages** just between two people |

- **Trackers** to find other servers, and those in your own network without any setup
- **Several servers** at the same time, with bookmarks, and passwords kept by the system
- **Profiles** with a picture, a text and links, and a list of who was here lately

## Run the place

Look after your server right in the client, from wherever you are.

| | |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-settings-dark.png"><img src="screenshots/windows-settings-light.png" alt="The settings of a server in the client on Windows"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-monitor-dark.png"><img src="screenshots/linux-monitor-light.png" alt="Who is online, on Linux"></picture> |
| **Settings** for name, limits, chat, boards and more, without touching a file | **Monitor** with who is online, what is being transferred, and who is banned |
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-events-dark.png"><img src="screenshots/linux-events-light.png" alt="The event log of a server on Linux"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-accounts-dark.png"><img src="screenshots/windows-accounts-light.png" alt="The rights of an account on Windows"></picture> |
| **Event log:** who changed what, and what a setting was before | **Exact rights** for accounts and groups: who can upload, moderate, send pictures, or read a single board |

- **Invitations** with a code or a link, or let people apply
- **Encrypted, always.** TLS 1.2 or later, unless you allow more for very old clients, and the client tells you when a server's certificate has changed. The server keeps passwords as salted hashes

## Run your own server

| | |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-server-dark.png"><img src="screenshots/windows-server-light.png" alt="Wired Classic Server on Windows with a running server"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-server-accounts-dark.png"><img src="screenshots/linux-server-accounts-light.png" alt="The accounts in Wired Classic Server on Linux"></picture> |
| **Wired Classic Server** on Windows | **Accounts and groups** on Linux |

Open Wired Classic Server, set a password for the admin and start it. That's it. It runs on the PC that you already have, and goes on when you close the window. Its page "System" backs up the whole server with one button, and restores it on this computer or another one. [Your own server](docs/server.md) tells you the rest, also how to let people in from outside.

For a computer without a screen there is [the server with Docker](https://github.com/docmeth02/wired/blob/main/docs/docker.md), and [the one for the terminal](https://github.com/docmeth02/wired/blob/main/docs/linux.md).

## Download

**Wired Classic 2.1 preview 4**

| | Windows | Linux |
|---|---|---|
| **Wired Classic** | [ZIP file](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.1-preview4/Wired-Classic-2.1-preview4-windows.zip) | [Flatpak](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.1-preview4/Wired-Classic-2.1-preview4-linux.flatpak) |
| **Wired Classic Server** | [ZIP file](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.1-preview4/Wired-Classic-Server-2.1-preview4-windows.zip) | [Flatpak](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.1-preview4/Wired-Classic-Server-2.1-preview4-linux.flatpak) |

| | Needs |
|---|---|
| **Windows** | Windows 11 on Intel or AMD. Windows 10 may work, but I don't test it |
| **Linux** | Any distribution with Flatpak, on Intel or AMD |
| **Mac** | Get the apps for the Mac from [their own page](https://github.com/docmeth02/wired) |

How to install them: [Windows](docs/windows.md), [Linux](docs/linux.md). It is a preview: nearly everything of the Mac version is there, and [what isn't yet](docs/compatibility.md) has its own page. Everything new of 2.1, such as boards and pictures, needs version 2.1 on both sides, client and server.

Both apps speak English, German, French, Italian and Japanese, light and dark.

**Not to be confused with the other Wired 2.0 and 2.5.** Those are separate programs with a completely different protocol, and they can't talk to these ones.

## More

| Page | What you find there |
|---|---|
| [Windows](docs/windows.md) | Installing, the warning of Windows, where your data is |
| [Linux](docs/linux.md) | Installing the Flatpak, what it may access, where your data is |
| [Your own server](docs/server.md) | Setting up a server, sharing folders, letting people in from outside |
| [What works and what doesn't yet](docs/compatibility.md) | Compared with the Mac, and which versions fit together |
| [How it works](docs/how-it-works.md) | How two Mac apps run on Windows and Linux |
| [Building it yourself](docs/building.md) | How to build, and what is in which folder |
| [New in 2.1](https://github.com/docmeth02/wired/blob/v2.1-beta2/docs/wired-2.1.md) | All new features, what the server stores, and what changes on your server |

Found a bug or miss something? Tell me in the [issues](https://github.com/docmeth02/wired-multiplatform/issues), or right on the server.

## Thanks

To Axel Andersson and Zanka Software for Wired, to the makers of [TepUI](https://github.com/vindhyadatascience/TepUI), without which none of this would exist, and to everybody who tests, reports and hangs around.

## License

BSD, see [LICENSE](LICENSE). The ready-made programs contain OpenSSL, which is under the Apache License 2.0. The client for Linux contains sounds of [Yaru](https://github.com/ubuntu/yaru) by Mads Rosendahl, which are under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The names of emoji in the client are those of [gemoji](https://github.com/github/gemoji), which is under the MIT License.
