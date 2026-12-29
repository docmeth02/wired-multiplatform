"""Tests of the program that runs the server on Linux: agent.py <wired-server-agent> <wired> <source folder of wired>"""

import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest

AGENT, WIRED, SOURCES = map(os.path.abspath, sys.argv[1:4])
sys.path.insert(0, os.path.join(SOURCES, "tests/integration"))
import harness      # noqa: E402


class AgentTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp(prefix="wired-agent-")
        self.addCleanup(shutil.rmtree, self.folder)
        self.port, self.reservation = harness.reserve_ports()
        self.addCleanup(self.reservation.close)
        self.write("wired.conf", "address = 127.0.0.1\nport = %d\nfiles = .\nzeroconf = no\nindex = files.index\n"
                   "register = yes\ntracker = wiredtracker://127.0.0.1:1/\n" % self.port)
        for name in ("users", "groups", "news", "banlist"):
            self.write(name, "")
        self.addCleanup(self.stop)

    def path(self, name):
        return os.path.join(self.folder, name)

    def write(self, name, text):
        with open(self.path(name), "w") as file:
            file.write(text)

    def read(self, name):
        with open(self.path(name)) as file:
            return file.read()

    def start(self, *arguments):
        arguments = arguments or (WIRED, "-D", "-d", self.folder, "-f", self.path("wired.conf"), "-L", self.path("wired.log"))
        return subprocess.run([AGENT, self.folder, *arguments], stderr=subprocess.PIPE, timeout=10)

    def ask(self, letter):
        folder = os.open(self.folder, os.O_PATH)
        try:
            with socket.socket(socket.AF_UNIX) as connection:
                connection.settimeout(5)
                connection.connect("/proc/self/fd/%d/agent" % folder)
                connection.sendall(letter.encode())
                return connection.makefile().read().strip()
        finally:
            os.close(folder)

    def status(self):
        process, port, program = self.ask("?").split()
        information = os.stat(WIRED)
        self.assertEqual("%d:%d" % (information.st_dev, information.st_ino), program)
        return int(process), int(port)

    def stop(self):
        try:
            self.ask("t")
        except OSError:
            return
        self.wait(lambda: not os.path.exists(self.path("agent")))

    def wait(self, condition):
        deadline = time.monotonic() + 20
        while not condition():
            self.assertLess(time.monotonic(), deadline, "timeout")
            time.sleep(0.05)

    def wait_started(self):
        self.wait(lambda: self.status()[1])

    def test_commands(self):
        self.assertEqual(0, self.start().returncode)
        self.wait_started()
        self.assertEqual(self.port, self.status()[1])
        for letter, name in (("h", "HUP"), ("r", "USR1"), ("i", "USR2")):
            self.assertEqual("ok", self.ask(letter))
            self.wait(lambda: "Signal %s received" % name in self.read("wired.log"))
        self.assertEqual("unknown", self.ask("x"))
        self.assertEqual("ok", self.ask("t"))
        self.wait(lambda: not os.path.exists(self.path("agent")))
        self.assertEqual("exit 0\n", self.read("agent.result"))

    def test_only_one(self):
        self.start()
        self.wait_started()
        server = self.status()
        self.assertEqual(1, self.start().returncode)
        self.assertEqual(server, self.status())

    def test_after_a_crash(self):
        self.start()
        self.wait_started()
        os.kill(self.status()[0], signal.SIGKILL)
        self.wait(lambda: os.path.exists(self.path("agent.result")))
        self.assertEqual("signal 9\n", self.read("agent.result"))
        self.wait(lambda: not os.path.exists(self.path("agent")))
        self.write("agent", "")         # what a crash of the agent leaves
        self.assertEqual(0, self.start().returncode)
        self.wait_started()

    def test_server_ends_with_the_agent(self):
        self.start()
        self.wait_started()
        server = self.status()[0]
        with open("/proc/%d/stat" % server) as file:
            os.kill(int(file.read().rpartition(")")[2].split()[1]), signal.SIGKILL)
        self.wait(lambda: not os.path.exists("/proc/%d" % server))

    def test_program_that_is_missing(self):
        self.assertEqual(0, self.start("/missing/wired").returncode)
        self.wait(lambda: os.path.exists(self.path("agent.result")) and self.read("agent.result"))
        self.assertEqual("start 2\n", self.read("agent.result"))

    def test_client_that_says_nothing(self):
        self.start()
        self.wait_started()
        folder = os.open(self.folder, os.O_PATH)
        self.addCleanup(os.close, folder)
        with socket.socket(socket.AF_UNIX) as connection:
            connection.connect("/proc/self/fd/%d/agent" % folder)
            self.assertEqual(self.port, self.status()[1])


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1] + sys.argv[4:])
