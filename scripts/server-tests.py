#!/usr/bin/env python3
"""Takes the tests of the model over from the Mac app: those of windows and dialogs stay out, as they need AppKit.

Run it before `WIRED_PROGRAM=server swift build --build-tests`. The rest of the tests is beside the folder Shared.
"""

import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TESTS = os.path.join(ROOT, "wired/WiredServer/Tests")
TARGET = os.path.join(ROOT, "tests/WiredServerTests/Shared")
LEFT_OUT = {
    "AccountsTests.swift": ("openWindow(",),
    "ModelTests.swift": ("openWindow(", "AlertPrompter.alert(", "NSColor.", "/// There is no other installation"),
}


def without(text, marks):
    """Leaves out the functions of a class with one of the marks, and the comment above each."""
    pattern = r"\n(?:\t///[^\n]*\n)*\tfunc [^\n]*\{\n(?:(?:\t\t[^\n]*|)\n)*?\t\}\n"
    return re.sub(pattern, lambda match: "" if any(mark in match[0] for mark in marks) else match[0], text)


os.makedirs(TARGET, exist_ok=True)
for name, marks in LEFT_OUT.items():
    with open(os.path.join(TESTS, name), encoding="utf-8") as file:
        text = without(file.read(), marks + ("importInstallation(",))
    text = re.sub(r"^import (AppKit|SwiftUI)\n", "import Foundation\n", text, flags=re.M)
    text = re.sub(r"^private final class Spy.*?^\}\n\n", "", text, flags=re.M | re.S)
    # The text of the log is a list of lines here.
    text = text.replace("model.log.text.string", "model.log.string").replace("model.log.text.length", "model.log.string.count")
    with open(os.path.join(TARGET, name), "w", encoding="utf-8") as file:
        file.write(text)
