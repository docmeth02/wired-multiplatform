# What works and what doesn't yet

[← Back to the README](../README.md)

The version number is that of the Mac apps it is made from, plus "preview". The preview has what Wired Classic 2.1 beta 2 for the Mac has, except for this:

| Missing in the client | |
|---|---|
| Previews of RTF and PDF files | Texts and pictures work |
| Dragging files into and out of the window | Use the buttons and menus |
| Columns that can be made wider | |
| Opening `wired://` links from other programs | Type the address |
| `/exec` in the chat, on Windows | |
| Selecting text over several messages | "Copy" in the menu of a message takes all of it |
| Pasting formatted text into a message | It is pasted as plain text; format it with the menu or the shortcuts |
| Pasting several pictures at once | Paste them one after the other, or choose them with the button |

A backup of the server is a folder here, which you choose in the server app. It can't be opened with a double-click.

Servers in your network are only found with IPv4. With Hyper-V, WSL, Docker or a VPN the list may stay empty; the address works anyway.

## Which versions fit together

| | Servers from this project | Original servers from 2011 |
|---|---|---|
| **Wired Classic** on Windows, Linux and the Mac | Yes | No |
| **Original clients** from 2011 | Only if the server [allows it](https://github.com/docmeth02/wired/blob/main/docs/compatibility.md#letting-old-clients-connect) | Yes |

The reason is the encryption: the original programs only know TLS 1.0, which is outdated.

Boards, the stored chat, formatted text, pictures and reactions need version 2.1 on both sides. With a server or client of version 2.0 everything else works as before.

**This is not the other Wired 2.0.** The programs called Wired 2.0 and 2.5 have a completely different protocol and can't connect to these ones.

## What comes next

First what people report about this preview, and the gaps above. Then the next versions follow those for the Mac.
