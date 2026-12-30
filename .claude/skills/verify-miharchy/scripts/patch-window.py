#!/usr/bin/env python3
# Turns a copy of window/ into one a verify run drives:
#   patch-window.py <window dir> <steps.js> <evidence dir> [WIDTHxHEIGHT]
# Setup probes the real machine (systemd unit, Java, ...) and jumps to Setup
# when a step is due; the one-time offer also writes meta. Verification wants
# the view it drives, so both jumps are off. The driver (driver.qml.part, with
# the steps) goes at the end of the window's entry file: Main.qml, or shell.qml in a tree from before the thin
# Quickshell root (shell/).
import os, sys
win, steps, ev, *size = sys.argv[1:]
part = os.path.join(os.path.dirname(os.path.abspath(__file__)), "driver.qml.part")

def patch(path, old, new):
    s = open(path).read()
    assert old in s, f"{os.path.basename(path)} no longer holds {old!r}; update patch-window.py"
    open(path, "w").write(s.replace(old, new, 1))

patch(f"{win}/SetupView.qml", "  function offer() {\n", "  function offer() {\n    return\n")
main = f"{win}/Main.qml" if os.path.exists(f"{win}/Main.qml") else f"{win}/shell.qml"
patch(main, 'onNeeded: if (root.view === "library") root.view = "setup"', "onNeeded: {}")
# The driver's click(), dblclick() and wheel() send real mouse events through QtTest's TestEvent.
patch(main, "import QtQuick\n", "import QtQuick\nimport QtTest\n")
if size:
    width, height = map(int, size[0].split("x"))
    patch(main, "implicitWidth: 1280\n", f"implicitWidth: {width}\n")
    patch(main, "implicitHeight: 800\n", f"implicitHeight: {height}\n")
s = open(main).read()
d = open(part).read().replace("@EVIDENCE@", ev).replace("@STEPS@", open(steps).read())
i = s.rindex("}")
open(main, "w").write(s[:i] + d + s[i:])
