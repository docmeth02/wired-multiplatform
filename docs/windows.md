# Wired Classic on Windows

[← Back to the README](../README.md)

You need Windows 11 on Intel or AMD. There is no installer: client and server are a folder each, which you can put wherever you like.

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/windows-files-dark.png"><img src="../screenshots/windows-files-light.png" alt="The files of a server on Windows"></picture>

## Install

1. Unpack the ZIP file, for example into a folder `Programs` of your own. Don't start the program from inside the ZIP file.
2. Open **Wired Classic**, or **Wired Classic Server** for a server.

**Windows will warn you** that it doesn't know the publisher, because the preview is not signed yet. Choose "More info" and then "Run anyway". The first start takes about half a minute, later ones a few seconds.

To update, quit the program and replace its folder. The server goes on without its window, so stop it first. Your settings are somewhere else and stay. The client tells you once when there is a newer version; you can turn that off in the settings under Connections.

## Where things are

| | |
|---|---|
| Settings and bookmarks | `%LOCALAPPDATA%\wired-window.plist` |
| Certificates of servers | `%LOCALAPPDATA%\wired-window` |
| Passwords | Credential Manager of Windows |
| Downloads | your folder for downloads, unless you choose another one |
| Everything of the server | `%LOCALAPPDATA%\Wired Classic Server` |

If a program ends by itself, the reason is in `%LOCALAPPDATA%\wired-window\errors.log`, or in `wired-server-window\errors.log` for the server app. Please attach that file when you tell me about it.

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/windows-server-accounts-dark.png"><img src="../screenshots/windows-server-accounts-light.png" alt="The accounts in Wired Classic Server on Windows"></picture>

## Remove

Delete the folder of the program and, if you don't need your settings any more, what is in the table above. For the server, first turn off "Start automatically at login" and stop it.
