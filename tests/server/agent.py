"""Tests of the program that runs the server: agent.py <wired-server-agent> <wired> <source folder of wired>"""

import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest

WINDOWS = sys.platform == "win32"
AGENT, WIRED, SOURCES = map(os.path.abspath, sys.argv[1:4])
sys.path.insert(0, os.path.join(SOURCES, "tests/integration"))
import harness      # noqa: E402
import system       # noqa: E402


class AgentTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp(prefix="wired-agent-")
        self.addCleanup(self.remove_folder)
        self.agents = []
        self.addCleanup(lambda: [agent.wait(10) for agent in self.agents])
        self.port, self.reservation = harness.reserve_ports()
        self.addCleanup(self.reservation.close)
        self.write("wired.conf", "address = 127.0.0.1\nport = %d\nfiles = .\nzeroconf = no\nindex = files.index\n"
                   "register = yes\ntracker = wiredtracker://127.0.0.1:1/\n" % self.port)
        for name in ("users", "groups", "news", "banlist"):
            self.write(name, "")
        self.addCleanup(self.stop)

    def remove_folder(self):
        if WINDOWS:
            system.patiently(shutil.rmtree, self.folder)
        else:
            shutil.rmtree(self.folder)

    def path(self, name):
        return os.path.join(self.folder, name)

    def write(self, name, text):
        with open(self.path(name), "w") as file:
            file.write(text)

    def read(self, name):
        with open(self.path(name)) as file:
            return file.read()

    def start(self, *arguments):
        """Return whether the agent started. On Windows it does not go to the background, but closes its standard error."""
        arguments = arguments or (WIRED, "-D", "-d", self.folder, "-f", self.path("wired.conf"), "-L", self.path("wired.log"))
        process = subprocess.Popen([AGENT, self.folder, *arguments], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                   stderr=subprocess.PIPE)
        with process.stderr:
            errors = process.stderr.read()
        if WINDOWS:
            self.agents.append(process)
        else:
            self.assertEqual(errors != b"", process.wait(10) != 0)
        return errors == b""

    def connect(self):
        """Return a file that is connected to the agent."""
        if WINDOWS:
            information = os.stat(self.folder)
            name = r"\\.\pipe\wired-server-agent-%d:%d" % (information.st_dev & 0xffffffff, information.st_ino)
            deadline = time.monotonic() + 5
            while True:
                try:
                    return open(name, "r+b", buffering=0)
                except FileNotFoundError:
                    raise
                except OSError:                 # somebody else is connected
                    if time.monotonic() > deadline:
                        raise
                    time.sleep(0.02)
        folder = os.open(self.folder, os.O_PATH)
        try:
            with socket.socket(socket.AF_UNIX) as connection:
                connection.settimeout(5)
                connection.connect("/proc/self/fd/%d/agent" % folder)
                return connection.makefile("rwb", buffering=0)
        finally:
            os.close(folder)

    def ask(self, letter):
        with self.connect() as connection:
            connection.write(letter.encode())
            return connection.readline().decode().strip()

    @property
    def is_there(self):
        try:
            self.connect().close()
        except (FileNotFoundError, ConnectionRefusedError):
            return False
        return True

    def status(self):
        process, port, program = self.ask("?").split()
        information = os.stat(WIRED)
        device = information.st_dev & 0xffffffff if WINDOWS else information.st_dev
        self.assertEqual("%d:%d" % (device, information.st_ino), program)
        return int(process), int(port)

    def stop(self):
        try:
            self.ask("t")
        except OSError:
            return
        self.wait(lambda: not self.is_there)

    def wait(self, condition):
        deadline = time.monotonic() + 20
        while not condition():
            self.assertLess(time.monotonic(), deadline, "timeout")
            time.sleep(0.05)

    def wait_started(self):
        self.wait(lambda: self.status()[1])

    def test_commands(self):
        self.assertTrue(self.start())
        self.wait_started()
        self.assertEqual(self.port, self.status()[1])
        for letter, name in (("h", "HUP"), ("r", "USR1"), ("i", "USR2")):
            self.assertEqual("ok", self.ask(letter))
            self.wait(lambda: "Signal %s received" % name in self.read("wired.log"))
        self.assertEqual("unknown", self.ask("x"))
        self.assertEqual("ok", self.ask("t"))
        self.wait(lambda: not self.is_there)
        self.assertEqual("exit 0\n", self.read("agent.result"))

    def test_only_one(self):
        self.start()
        self.wait_started()
        server = self.status()
        self.assertFalse(self.start())
        self.assertEqual(server, self.status())

    def test_after_a_crash(self):
        self.start()
        self.wait_started()
        if WINDOWS:
            system.kernel32.OpenProcess.restype = system.ctypes.c_void_p
            server = system.ctypes.c_void_p(system.kernel32.OpenProcess(1, False, self.status()[0]))
            system.kernel32.TerminateProcess(server, system.ctypes.c_uint32(0xC0000005))
            system.kernel32.CloseHandle(server)
        else:
            os.kill(self.status()[0], signal.SIGKILL)
        self.wait(lambda: not self.is_there)
        self.assertEqual("crash 3221225477\n" if WINDOWS else "signal 9\n", self.read("agent.result"))
        if not WINDOWS:
            self.write("agent", "")     # what a crash of the agent leaves
        self.assertTrue(self.start())
        self.wait_started()

    def test_server_ends_with_the_agent(self):
        self.start()
        self.wait_started()
        server = self.status()[0]
        if WINDOWS:
            self.agents[0].kill()
            self.wait(lambda: '"%d"' % server not in subprocess.run(["tasklist", "/fo", "csv", "/nh"], capture_output=True, check=True,
                                                                    text=True, errors="replace").stdout)
        else:
            with open("/proc/%d/stat" % server) as file:
                os.kill(int(file.read().rpartition(")")[2].split()[1]), signal.SIGKILL)
            self.wait(lambda: not os.path.exists("/proc/%d" % server))

    def test_program_that_is_missing(self):
        self.assertTrue(self.start("/missing/wired"))
        self.wait(lambda: os.path.exists(self.path("agent.result")) and self.read("agent.result"))
        self.assertEqual("start 3\n" if WINDOWS else "start 2\n", self.read("agent.result"))

    def test_client_that_says_nothing(self):
        self.start()
        self.wait_started()
        with self.connect():
            self.assertEqual(self.port, self.status()[1])


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1] + sys.argv[4:])
