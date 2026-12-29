# How it works

[← Back to the README](../README.md)

There is no second Wired here. Both apps are the ones for the Mac, from the same source files, and only what is different on Windows and Linux is written again.

```mermaid
flowchart TD
    A["Views and model of the Mac apps<br>(SwiftUI, from the wired repository)"] --> B["TepUI"]
    A --> C["What each system does in its own way<br>(this repository)"]
    A --> D["libwired: TLS, protocol, files"]
    B --> E["WinUI 3 on Windows"]
    B --> F["GTK and libadwaita on Linux"]
```

- **The apps.** The wired repository is a submodule and is not changed here. A fix for the Mac is a fix for all three systems.
- **The window.** [TepUI](https://github.com/vindhyadatascience/TepUI) has the same interface as Apple's SwiftUI and draws with the real controls of each system. That is why the client looks like a program for Windows on Windows and like one for GNOME on Linux. I use [a fork](https://github.com/docmeth02/TepUI) of it; what I change there goes back to its authors.
- **The parts of AppKit.** The chat, the table of files, menus and settings use AppKit on the Mac, so they are written new.
- **The system.** Passwords are in the Credential Manager or the Secret Service, notifications are those of the system, and servers in the network are found with multicast DNS.
- **The connection.** `libwired`, the C library below everything, now runs on Windows too. It keeps doing TLS on all systems, so there is only one place to get that right.

## The server

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/linux-server-accounts-dark.png"><img src="../screenshots/linux-server-accounts-light.png" alt="The accounts in Wired Classic Server on Linux"></picture>

The server itself is `wired`, the same program as on the Mac, on Linux and in Docker. For Windows it learned what is different there: names that aren't allowed, rights of files, and signals.

A small helper in C starts it, watches it, and goes on when you close the window. On Windows the helper is also the icon beside the clock. The app and the helper talk through a socket on Linux and a named pipe on Windows that only you can open.
