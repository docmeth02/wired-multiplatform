# Wired Classic on Linux

[← Back to the README](../README.md)

Client and server app are a Flatpak each, so they run on every distribution that has Flatpak. This is the server with a window. For a machine without a screen, take [the one for the terminal or Docker](https://github.com/docmeth02/wired/blob/main/docs/linux.md).

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/linux-boards-dark.png"><img src="../screenshots/linux-boards-light.png" alt="A message board on Linux"></picture>

## Install

```sh
flatpak install --user <the file you downloaded>
```

It gets the runtime of GNOME from Flathub, if you don't have that yet. Then you find Wired Classic among your applications. If it isn't there, sign out and in again: a desktop only looks for Flatpak apps from the next login on, if Flatpak itself is new.

To update, install the newer file in the same way. The client tells you once when there is one; you can turn that off in the settings under Connections.

## What it may access

The client only sees your folder for downloads. Everything else goes through the file dialog of your desktop: what you choose there is shared with it, and nothing beside it.

The server app may use your home folder and attached drives, because you want to share what is in there. The server can only share files that you can open yourself.

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/linux-transfers-dark.png"><img src="../screenshots/linux-transfers-light.png" alt="Running, waiting and finished transfers on Linux"></picture>

## Where things are

| | |
|---|---|
| Settings and bookmarks | `~/.var/app/com.zanka.WiredClassic/config` |
| Passwords | the keyring of your desktop |
| Downloads | your folder for downloads, unless you choose another one |
| Everything of the server | shown in Wired Classic Server on the page "System" |

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/linux-server-dark.png"><img src="../screenshots/linux-server-light.png" alt="Wired Classic Server on Linux with a running server"></picture>

## Remove

```sh
flatpak uninstall --delete-data com.zanka.WiredClassic
```
