#!/usr/bin/env python3
"""Somebody else on a test server: other-user.py <port> [seconds]

Waits for each Alex, as the windows of the tests call themselves, and after some seconds writes two messages to them, a
broadcast and news. Answers their messages, joins their private chats, and prints what it sees of them."""
import hashlib, socket, ssl, sys, threading, time

FS, EOT = "\34", "\4"
port, delay = int(sys.argv[1]), float(sys.argv[2]) if len(sys.argv) > 2 else 4
context = ssl.create_default_context()
context.check_hostname = False
context.verify_mode = ssl.CERT_NONE
connection = context.wrap_socket(socket.create_connection(("127.0.0.1", port)))
sending = threading.Lock()


def send(command, *arguments):
    with sending:
        connection.sendall((command + (" " + FS.join(arguments) if arguments else "") + EOT).encode())


def write_to(user):
    time.sleep(delay)
    send("MSG", user, "Hello from <b>Bea</b> & others 🐧")
    send("MSG", user, "See https://example.org/message, which is a link in a longer text that needs more than one row in the window")
    time.sleep(1)
    send("BROADCAST", "The server is <i>restarted</i> at 8 & back at 9")
    send("POST", "News from Bea, äöü 🐧")


send("HELLO")
send("NICK", "Bea")
send("USER", "admin")
send("PASS", hashlib.sha1(b"secret").hexdigest())
send("WHO", "1")
rest, known = b"", set()

while data := connection.recv(65536):
    *messages, rest = (rest + data).split(EOT.encode())

    for message in messages:
        code, _, text = message.decode().partition(" ")
        fields = text.split(FS)

        if code in ("302", "310") and fields[5] == "Alex" and fields[1] not in known:
            known.add(fields[1])
            threading.Thread(target=write_to, args=(fields[1],), daemon=True).start()
        elif code == "304" and fields[0] in known:
            print("Bea sees:", fields[4], "|", fields[5], flush=True)
        elif code == "340" and fields[0] in known:
            print("Bea sees a picture of", len(fields[1]), "characters", flush=True)
        elif code == "341":
            print("Bea sees the topic:", fields[5], flush=True)
        elif code == "331":
            send("JOIN", fields[0])
            send("SAY", fields[0], "Just the two of us")
        elif code == "300" and fields[0] != "1" and fields[1] in known:
            print("Bea reads in private:", fields[2], flush=True)
            send("SAY", fields[0], "You said: " + fields[2])
        elif code == "305" and fields[0] in known:
            send("MSG", fields[0], "You wrote: " + fields[1])
