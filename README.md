# Wired Classic for Windows and Linux

Chat, news and file sharing on your own server. No cloud, no company in between, just you and the people you invite. Now also without a Mac.

[Wired Classic](https://github.com/docmeth02/wired) is the good old Wired 1.x by Zanka Software, brought back for current systems. This is its client and its server app for Windows and Linux: the same apps as on the Mac, with the look of the system they run on.

<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-chat-dark.png"><img src="screenshots/windows-chat-light.png" alt="The chat of a server in Wired Classic on Windows"></picture>

<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-chat-dark.png"><img src="screenshots/linux-chat-light.png" alt="The same chat in Wired Classic on Linux"></picture>

## What it can do

- **Chat** in public or in private, with topics, pictures of people and private messages
- **News** that everybody on the server can read
- **Files** with search, comments and previews of texts and pictures
- **Transfers** that wait in a queue and continue where they stopped, also for whole folders
- **Several servers** at the same time, with bookmarks, and passwords kept by the system
- **Trackers** to find other servers, and those in your own network without any setup
- **Encrypted**, always. TLS 1.2 or later, and the client tells you when a server's certificate has changed
- **Your own server** with a few clicks, on the PC that you already have
- **Five languages**: English, German, French, Italian and Japanese, light and dark

| | |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-files-dark.png"><img src="screenshots/windows-files-light.png" alt="The files of a server on Windows"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-transfers-dark.png"><img src="screenshots/linux-transfers-light.png" alt="Running and finished transfers on Linux"></picture> |
| **Files** with search, comments and previews | **Transfers** that wait in a queue and continue where they stopped |
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-news-dark.png"><img src="screenshots/linux-news-light.png" alt="The news of a server on Linux"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-messages-dark.png"><img src="screenshots/windows-messages-light.png" alt="Private messages on Windows"></picture> |
| **News** for everybody on the server | **Messages** just between two people |
| <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/windows-server-dark.png"><img src="screenshots/windows-server-light.png" alt="Wired Classic Server on Windows with a running server"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/linux-server-accounts-dark.png"><img src="screenshots/linux-server-accounts-light.png" alt="The accounts in Wired Classic Server on Linux"></picture> |
| **Wired Classic Server** runs your own server | **Accounts and groups** with exact privileges |

## Download

**Wired Classic 2.0 preview 1**

| | Windows | Linux |
|---|---|---|
| **Wired Classic** | [ZIP file](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.0-preview1/Wired-Classic-2.0-preview1-windows.zip) | [Flatpak](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.0-preview1/Wired-Classic-2.0-preview1-linux.flatpak) |
| **Wired Classic Server** | [ZIP file](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.0-preview1/Wired-Classic-Server-2.0-preview1-windows.zip) | [Flatpak](https://github.com/docmeth02/wired-multiplatform/releases/download/v2.0-preview1/Wired-Classic-Server-2.0-preview1-linux.flatpak) |

How to install them: [Windows](docs/windows.md), [Linux](docs/linux.md), [your own server](docs/server.md). What is new and what doesn't work yet is on the page [Releases](https://github.com/docmeth02/wired-multiplatform/releases).

| | Needs |
|---|---|
| **Windows** | Windows 11 on Intel or AMD. Windows 10 may work, but I don't test it |
| **Linux** | Any distribution with Flatpak, on Intel or AMD |
| **Mac** | Get the apps for the Mac from [their own page](https://github.com/docmeth02/wired) |

All of them talk to each other, whatever system they run on.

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

Found a bug or miss something? Tell me in the [issues](https://github.com/docmeth02/wired-multiplatform/issues).

## Thanks

To Zanka Software for Wired, and to the makers of [TepUI](https://github.com/vindhyadatascience/TepUI), without which none of this would exist.

## License

BSD, see [LICENSE](LICENSE). The ready-made programs contain OpenSSL, which is under the Apache License 2.0.
