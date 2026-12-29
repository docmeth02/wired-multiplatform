# What works and what doesn't yet

[← Back to the README](../README.md)

The version number is that of the Mac apps it is made from, plus "preview". The preview has what Wired Classic 2.0 for the Mac has, except for this:

| Missing in the client | |
|---|---|
| Previews of RTF and PDF files | Texts and pictures work |
| Dragging files into and out of the window | Use the buttons and menus |
| Columns that can be made wider | |
| Opening `wired://` links from other programs | Type the address |
| `/exec` in the chat, on Windows | |
| Selecting text over several messages | "Copy" in the menu of a message takes all of it |

Servers in your network are only found with IPv4. With Hyper-V, WSL, Docker or a VPN the list may stay empty; the address works anyway.

## Which versions fit together

| | Servers from this project | Original servers from 2011 |
|---|---|---|
| **Wired Classic** on Windows, Linux and the Mac | Yes | No |
| **Original clients** from 2011 | Only if the server [allows it](https://github.com/docmeth02/wired/blob/main/docs/compatibility.md#letting-old-clients-connect) | Yes |

The reason is the encryption: the original programs only know TLS 1.0, which is outdated.

**This is not the other Wired 2.0.** The programs called Wired 2.0 and 2.5 have a completely different protocol and can't connect to these ones.

## What comes next

Preview 2 brings what the next version for the Mac brings: boards, a history of the chat on the server, and pictures and formatting in it.
