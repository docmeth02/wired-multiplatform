# Your own server

[← Back to the README](../README.md)

Wired Classic Server runs a server on the PC that you already have, on Windows and on Linux.

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/windows-server-dark.png"><img src="../screenshots/windows-server-light.png" alt="Wired Classic Server on Windows with a running server"></picture>

## Set it up

1. Open Wired Classic Server. It asks for a password for the account `admin`. The server doesn't start without one.
2. Press "Start".
3. Put something into the shared files: "Show Data Folder" on the page "System" opens the folder, they are in `files`.
4. Connect with Wired Classic. In the same network a server on Windows appears by itself; for one on Linux, enter its address.

**The server keeps running when you close the window.** On Windows an icon beside the clock, behind the small arrow at first, shows that; with it you can open the app and stop the server. On Linux, open the app again to stop it.

On the page "System" you can also let the server start when you log in, and keep the computer awake while it runs. Both are off at first.

## Look after it from anywhere

Name, limits, chat, boards and most other settings can also be changed in Wired Classic, on the page "Server Settings", when you are logged in as `admin`. There you also find who is online, the event log, invitation codes and the accounts.

People need an invitation code from you to create an account of their own, unless you open the server to everybody. What the server stores and for how long is in [New in 2.1](https://github.com/docmeth02/wired/blob/v2.1-beta2/docs/wired-2.1.md#what-is-stored).

## Share folders that are somewhere else

"Add Folder…" on the page "System" shows a folder beside the shared files, without copying it. Whoever may change files on your server can also change those in it. Network folders of Windows (`\\server\share`) can't be shared.

## Who may do what

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/linux-server-accounts-dark.png"><img src="../screenshots/linux-server-accounts-light.png" alt="The accounts in Wired Classic Server on Linux"></picture>

Everybody gets an account, or a group with the same privileges for several people. The account `guest` lets anyone in without a password, so look at its privileges first, or delete it.

## Let people in from outside

At home your router keeps the server hidden. Forward two ports to your PC: **2000 and 2001**, both TCP. If you choose another port on the page "General", it is that one and the next. Then give people your address.

**On Windows** the firewall asks at the first start whether "wired" may use the network. Choose "Allow", otherwise nobody can connect from another computer. That needs an administrator. If you chose "Cancel", open "Allow an app through the firewall" in Windows and turn on `wired.exe`.

The server is always encrypted. When somebody connects for the first time, their client keeps the fingerprint of your certificate and warns them if it ever changes.

## Back it up

"Back Up Server…" on the page "System" writes the whole server into a folder whose name ends with `.wiredbackup`: settings, accounts, chat, boards, news, pictures, bans and the certificate, and the shared files as well if you want. The server keeps running meanwhile.

**Keep the backup in a safe place.** It has the password hashes of all accounts and the private key of the server, and it isn't encrypted.

"Restore from Backup…" makes the server the one of the backup. You see what is in it before anything changes. The server is only off for a moment, and nothing is deleted: what the server had before goes to the folder `Replaced Files` in the data folder. If the app or the computer stops in the middle of it, open the app again, and it puts everything back.

This is also how you move a server to another computer. It can be a Mac as well, in both directions.

## Start again

Three buttons under "Reset" on the same page go back to a new server, wholly or in part: only the settings, only the accounts and permissions, or everything. The shared files are never touched, and here too, what is replaced goes to `Replaced Files`.

## Good to know

- The server runs with your rights, not as an administrator.
- On Windows, a folder can't be renamed by a client while somebody downloads a file from it.
- Names that Windows doesn't allow, such as `a:b`, work anyway: the server stores them with similar characters.
