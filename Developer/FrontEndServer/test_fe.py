#!/usr/bin/env python3
"""End-to-end smoke test for the front end server and fe.py.

Launches a fresh front end, exercises the client commands against it, and stops it again. Needs a licensed Wolfram
installation, and on Linux Xvfb (the front end runs on a private display). On Windows the front end opens on the
desktop and the test uses the real mouse and keyboard, so leave the computer alone meanwhile. Takes about two minutes.

    python3 Developer/FrontEndServer/test_fe.py            # launch, test, stop (Windows: python ...)
    python3 Developer/FrontEndServer/test_fe.py -s 2400    # test an already running server (left running)
"""

import argparse
import contextlib
import io
import json
import os
import re
import socket
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
FE = [sys.executable, os.path.join(HERE, "fe.py")]
SELECT_ALL = "cmd+a" if sys.platform == "darwin" else "ctrl+a"

TEST_NOTEBOOK = r'''
Global`fetestPressed = 0; Global`fetestField = "abc";
CreateDocument[{
  Cell["Front end server test", "Title"],
  Cell[BoxData[ButtonBox["\"Press me\"", ButtonFunction :> (Global`fetestPressed += 1), Appearance -> Automatic,
    Evaluator -> Automatic, Method -> "Queued", BoxID -> "fetestButton"]], "Output"],
  Cell[BoxData[InputFieldBox[Dynamic[Global`fetestField], String, BoxID -> "fetestField"]], "Output"],
  Cell["Some searchable text", "Text"]
}, DockedCells -> {Cell[BoxData[ButtonBox["\"Docked\"", ButtonFunction :> (Global`fetestPressed += 10),
    Appearance -> Automatic, Evaluator -> Automatic, Method -> "Queued", BoxID -> "fetestDocked"]], "DockedCell"]},
  WindowTitle -> "FE Server Test", WindowMargins -> {{100, Automatic}, {Automatic, 60}}, WindowSize -> {520, 420}]
'''


class Runner:
    def __init__(self, server):
        self.server = server
        self.failures = []

    def fe(self, *args, check=True, timeout=240, stdin=None):
        cmd = FE + (["-s", str(self.server)] if self.server else []) + list(args)
        proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", timeout=timeout, input=stdin)
        if check and proc.returncode != 0:
            raise AssertionError(f"{' '.join(args)} failed ({proc.returncode}): {proc.stderr.strip() or proc.stdout.strip()}")
        return proc.stdout.strip()

    def fails(self, *args):
        """Run a command that is expected to fail; return its error output."""
        cmd = FE + (["-s", str(self.server)] if self.server else []) + list(args)
        proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", timeout=240)
        if proc.returncode == 0:
            raise AssertionError(f"{' '.join(args)} unexpectedly succeeded: {proc.stdout.strip()}")
        return proc.stderr

    def eval(self, code, *extra):
        return self.fe("eval", code, *extra)

    def test(self, name, func):
        start = time.time()
        try:
            func()
            print(f"ok    {name} ({time.time() - start:.1f}s)")
        except Exception as e:  # noqa: BLE001 - report every failure and keep going
            self.failures.append(name)
            print(f"FAIL  {name}: {e}")


def expect(actual, expected):
    if actual != expected:
        raise AssertionError(f"expected {expected!r}, got {actual!r}")


def click_covered(r):
    """A notebook in front of the target must not receive the click: the target's window is raised first."""
    cover = r.eval('CreateDocument[{}, WindowTitle -> "FE Cover", WindowMargins -> {{100, Automatic}, {Automatic, 60}}, '
                   'WindowSize -> {520, 420}][[1]]', "--form", "String")
    try:
        time.sleep(0.5)
        r.fe("click", "--box", "fetestButton", "--notebook", "FE Server Test")
        time.sleep(0.8)
        expect(r.eval("Global`fetestPressed"), "13")
    finally:
        r.fe("close", cover)


def region_clipped(r):
    """A region that starts left of the screen (whose origin is not 0,0 on every Windows setup) is clipped to it."""
    left, top = json.loads(r.fe("--json", "screenshot", "--screen", "--scale", "0.25"))["origin"]
    shot = json.loads(r.fe("--json", "screenshot", f"--region={left - 10},{top},100,100"))
    expect(round(shot["width"] / shot["downscale"]), 90)  # in points (a Retina screenshot has 2 pixels per point)


def duplicate_titles(r):
    nb = r.eval('CreateDocument[{}, WindowTitle -> "FE Server Test"][[1]]', "--form", "String")
    try:
        expect("AmbiguousNotebook" in r.fails("cells", "FE Server Test"), True)
    finally:
        r.fe("close", nb)


def oversized_request(r):
    """Send more than the server's per-request limit without a newline; it must answer with an error and hang up."""
    sys.path.insert(0, HERE)
    import fe
    info = fe.select_server(str(r.server) if r.server else None)
    with socket.create_connection(("127.0.0.1", info["Port"]), timeout=60) as sock:
        chunk = b"x" * (1 << 20)
        try:
            for _ in range(80):
                sock.sendall(chunk)
        except OSError:
            pass  # the server may close the connection while we are still sending
        data = b""
        try:
            while not data.endswith(b"\n"):
                part = sock.recv(65536)
                if not part:
                    break
                data += part
        except OSError:
            pass
    return json.loads(data.decode().split("\n")[0])["errorType"]


def snooping(r):
    """`snoop` moves the server to a kernel that runs through LinkSnooper; `linklog` shows what a cell evaluation sent.
    A Server object that was used before keeps working: it reconnects when it finds its idle connection closed."""
    sys.path.insert(0, HERE)
    import fe
    server = fe.Server(fe.select_server(str(r.server) if r.server else None))
    try:
        kernel = server.request("info")["KernelPID"]
        r.fe("snoop")
        expect(server.request("info")["KernelPID"] != kernel, True)
    finally:
        server.close()
    info = json.loads(r.fe("--json", "info"))
    expect(info["Evaluator"].startswith("LinkSnooperLog"), True)
    expect(info["FrontEndPID"] not in (None, info.get("SnooperPID")), True)
    r.fe("screenshot", "--scale", "0.25")  # finds the front end's windows by its process
    r.fe("linklog", "--mark")
    r.fe("eval", "--cell", "fetestSnooped = 6 * 7")
    packets = r.fe("linklog", "--hide-server", "--limit", "0", "--width", "0")
    expect('EnterExpressionPacket[MakeExpression[BoxData[RowBox[{"fetestSnooped"' in packets, True)
    expect("pump[]" in packets, False)
    # The activation record (sent to every new kernel) is redacted, so the key never shows up, even when evaluated:
    log = r.fe("linklog", "--path").replace("\\", "/")
    r.fe("eval", "--cell", "$ActivationKey")  # (its output is not printed)
    expect(r.eval(f'With[{{key = $ActivationKey}}, StringQ[key] && StringLength[key] >= 6 && '
                  f'StringContainsQ[ReadString["{log}"], key]]'), "False")
    # All of the record's values are learned and redacted (the password has no shape it could be recognized by):
    with open(log, encoding="utf-8", errors="replace") as f:
        expect(re.search(r'Rule\["(ActivationKey|Password|MachineID)", \{?"(?!<redacted |")', f.read()), None)
    expect("AlreadySnooping" in r.fails("snoop"), True)


def many_requests(r):
    """More requests than the server could take connections: one Server object sends them all over one connection."""
    sys.path.insert(0, HERE)
    import fe
    server = fe.Server(fe.select_server(str(r.server) if r.server else None))
    try:
        for i in range(600):
            if i % 3 == 0:
                server.request("ping")
            else:
                fe.Server.preemptive = i % 3 == 2
                try:
                    expect(server.evaluate(str(i))["result"], str(i))
                finally:
                    fe.Server.preemptive = False
        # A queued request that waits for a busy kernel keeps pinging over the same connection:
        expect(server.evaluate("Pause[3]; 42", timeout=30)["result"], "42")
    finally:
        server.close()
    expect(r.eval("1 + 1"), "2")


def windows_input_block_detection():
    """On Windows, synthetic input is silently discarded while a window of a more privileged process is in front
    (seen with the GameInputSvc system service). fe_win32 detects it with SetCursorPos, which fails then, and fails
    with an explanation instead of reporting a click or keys that never arrived. Simulated by making SetCursorPos
    fail, without sending real input."""
    sys.path.insert(0, HERE)
    import fe
    import fe_win32
    d = fe_win32.Display()

    # foreground_description names the window's process, which the errors rely on. Given a known window: the actual
    # foreground window can be none for a moment while the activation changes.
    window = next(w for w in reversed(d.windows()) if w["pid"])
    original_foreground = fe_win32.user32.GetForegroundWindow
    try:
        fe_win32.user32.GetForegroundWindow = lambda: window["id"]
        expect(f"(pid {window['pid']}, " in d.foreground_description(), True)
        d.window_pid = lambda hwnd: None  # as when the window was destroyed meanwhile
        expect(d.foreground_description().endswith(" of an unknown program"), True)
        del d.window_pid
    finally:
        fe_win32.user32.GetForegroundWindow = original_foreground
    # This process's own name and integrity level are readable, and the level is a known one:
    expect(fe_win32._process_name(os.getpid()).lower().endswith(".exe"), True)
    expect(fe_win32._integrity_level(os.getpid()) in ("system", "high", "medium", "low", "untrusted"), True)
    # A UIAccess program (e.g. the Sticky Keys prompt) is above medium, which is why it discards our input:
    expect([fe_win32._integrity_name(rid) for rid in (0x2000, 0x2010, 0x3000)], ["medium", "medium+0x10", "high"])
    expect(fe.win_process_table().get(os.getpid()), os.getppid())  # shares fe_win32's process snapshot

    def blocked(action, message):
        try:
            action()
        except fe_win32.InputBlockedError as e:
            expect(message in str(e), True)
            expect("press" in str(e), True)  # points at the commands that still work
            expect(e.error_type, "InputBlocked")  # its errorType with --json
        else:
            raise AssertionError(f"the discarded input was not detected ({message})")

    sent = []
    original = fe_win32.user32.SetCursorPos
    try:
        fe_win32.user32.SetCursorPos = lambda x, y: 0  # as when Windows discards the input
        d._send = lambda inputs, what: sent.append(what)  # no real input
        target = (d.left + 10, d.top + 10)
        d.pointer = lambda: (-999, -999)  # the pointer never reaches the target
        blocked(lambda: d.move(*target), "discarded the synthetic pointer input")
        d.pointer = lambda: target  # already there, as for a second click at the same point
        blocked(lambda: d.click(*target), "discarded the synthetic pointer input")
        # Keys are refused before any are sent, also where fe.py skips the focus check (--force):
        sent.clear()
        blocked(lambda: d.key("Return"), "no keyboard input was sent")
        blocked(lambda: d.type_text("x"), "no keyboard input was sent")
        # Without --force, the focus check says why focus could not be taken, rather than only where it is:
        d.focused_window = lambda: 0
        blocked(lambda: fe.ensure_front_end_focus(None, d), "no keyboard input was sent")
        expect(sent, [])

        # fe.py --json reports it as errorType InputBlocked, so that it can be told from other screen errors:
        class Server:
            def __init__(self, port):
                pass

            @contextlib.contextmanager
            def screen(self):
                yield d

        servers = fe.Server, fe.select_server
        fe.Server, fe.select_server = Server, lambda server: None
        try:
            with contextlib.redirect_stdout(io.StringIO()) as out:
                expect(fe.main(["--json", "key", "--force", "Return"]), 1)
            expect(json.loads(out.getvalue())["errorType"], "InputBlocked")
        finally:
            fe.Server, fe.select_server = servers
    finally:
        fe_win32.user32.SetCursorPos = original


def macos_permissions_and_keys():
    """Without macOS's Screen Recording or Accessibility permission, captures show only the desktop and synthetic input
    is dropped silently; fe_macos must refuse instead and say which permission to grant to which app. Simulated by
    making the permission checks fail, without sending real input."""
    sys.path.insert(0, HERE)
    import fe
    import fe_macos
    d = fe_macos.Display()
    app = fe_macos.responsible_app()
    expect(bool(app), True)
    checks = fe_macos.cg.CGPreflightScreenCaptureAccess, fe_macos.ax.AXIsProcessTrusted
    try:
        fe_macos.cg.CGPreflightScreenCaptureAccess = lambda: False
        fe_macos.ax.AXIsProcessTrusted = lambda: False
        for action, permission in [(lambda: d.capture(0, 0, 10, 10), "Screen Recording"), (d.windows, "Screen Recording"),
                                   (lambda: d.click(d.left + 10, d.top + 10), "Accessibility"),
                                   (lambda: d.key("Return"), "Accessibility"), (lambda: d.type_text("x"), "Accessibility")]:
            try:
                action()
            except fe_macos.ScreenError as e:
                expect((f"Privacy & Security > {permission}" in str(e), app in str(e)), (True, True))
            else:
                raise AssertionError(f"no error without the {permission} permission")
        expect(d.focused_window(), 0)  # rather than failing: the focus checks then report where the focus is
    finally:
        fe_macos.cg.CGPreflightScreenCaptureAccess, fe_macos.ax.AXIsProcessTrusted = checks
    # Key names as on Linux and Windows; cmd is the Command key, alt/meta/option are Option:
    expect(d.parse_key("cmd+shift+Return"), (["cmd", "shift"], (36, False)))
    expect(d.parse_key("ctrl++"), (["ctrl"], (24, True)))
    expect([d.keysym(k) for k in ("A", "enter", "comma", "F5", "\n")], [(0, True), (36, False), (43, False), (96, False),
                                                                       (36, False)])
    expect("Unknown modifier" in str(fe_macos_error(lambda: d.parse_key("hyper+a"))), True)
    expect(fe.screen_backend(), fe_macos)


def fe_macos_error(action):
    import fe_macos
    try:
        action()
    except fe_macos.ScreenError as e:
        return e
    raise AssertionError("no error")


def unattributed_error(r):
    """An error that the server sends without a request id (here for invalid JSON) fails the request in flight at once,
    and the Server object stays usable."""
    sys.path.insert(0, HERE)
    import fe
    server = fe.Server(fe.select_server(str(r.server) if r.server else None))
    try:
        try:
            server.request("ping", {"x": float("nan")}, timeout=30)  # json.dumps writes NaN, which is not JSON
        except fe.ServerError as e:
            expect(e.response.get("errorType"), "InvalidJSON")
        else:
            raise AssertionError("a request with invalid JSON succeeded")
        expect(server.evaluate("1 + 1")["result"], "2")
    finally:
        server.close()


def run_tests(r, launched=False):
    r.test("ping and info", lambda: json.loads(r.fe("--json", "info"))["Port"])
    r.test("evaluate", lambda: expect(r.eval("1 + 1"), "2"))
    r.test("multi-statement code", lambda: expect(r.eval("a = 2;\nb = 3;\na b"), "6"))
    r.test("main-link evaluation", lambda: expect(r.eval("First[$FrontEnd] === $ParentLink"), "True"))
    r.test("preemptive evaluation", lambda: expect(r.fe("--preemptive", "eval", "First[$FrontEnd] === $ParentLink"), "False"))
    r.test("messages and prints", lambda: expect(
        r.eval('Print["hi"]; 1/0; 3').splitlines(),
        ["3", "[message] Power::infy: Infinite expression 0^(-1) encountered.", "[print] hi"]))
    r.test("unicode", lambda: expect(r.eval('StringJoin["∫ αβ", " 😀"]', "--form", "String"), "∫ αβ 😀"))
    r.test("large request", lambda: expect(r.fe("eval", "-", stdin='StringLength["' + "x" * 3000000 + '"]'), "3000000"))
    r.test("large response", lambda: expect(len(r.eval('StringRepeat["ab", 500000]', "--form", "String",
                                                         "--max", "2000000")), 1000000))
    r.test("abort is contained", lambda: (expect("Interrupted" in r.fails("eval", "Abort[]"), True),
                                          expect(r.eval("1 + 1"), "2")))
    r.test("syntax error", lambda: expect("SyntaxError" in r.fails("eval", "1+"), True))
    r.test("Return in code", lambda: expect(r.eval('If[True, Return["early"]]; "late"'), '"early"'))
    r.test("JSON form", lambda: expect(json.loads(r.eval("<|\"a\" -> {1, 2}|>", "--form", "JSON")), {"a": [1, 2]}))
    r.test("packages stay loaded", lambda: (
        r.eval('BeginPackage["FETestPkg`"]\nfetestPkgFn::usage = ""\nBegin["`P`"]\nfetestPkgFn[x_] := x + 1\nEnd[]\n'
               'EndPackage[]'),
        expect(r.eval("{fetestPkgFn[1], Context[fetestPkgFn]}"), '{2, "FETestPkg`"}')))
    r.test("evaluate as a cell", lambda: expect(r.fe("eval", "--cell", "Range[3]").split("] ", 1)[1], "{1, 2, 3}"))
    r.test("cell syntax error", lambda: expect("SyntaxError" in r.fails("eval", "--cell", "Plot[x, {x, 0, 1}"), True))
    r.test("cell message text", lambda: expect("Infinite expression" in r.fe("eval", "--cell", "1/0"), True))
    r.test("missing code file", lambda: expect("File not found" in r.fails("eval", "@/nonexistent/code.wl"), True))
    r.test("JSON errors", lambda: expect(json.loads(subprocess.run(
        FE + (["-s", str(r.server)] if r.server else []) + ["--json", "cells", "No Such Notebook"],
        capture_output=True, text=True, encoding="utf-8").stdout)["errorType"], "NotebookNotFound"))
    r.test("unknown key", lambda: expect("Unknown key name" in r.fails("key", "ctrl+NoSuchKey"), True))
    r.test("wait for idle", lambda: (r.fe("eval", "--cell", "--no-wait", "Pause[2]"), r.fe("wait")))
    r.test("many requests on one connection", lambda: many_requests(r))
    r.test("errors without a request id", lambda: unattributed_error(r))
    if sys.platform.startswith("win"):
        r.test("Windows input-block detection", windows_input_block_detection)
    if sys.platform == "darwin":
        r.test("macOS permission errors and key names", macos_permissions_and_keys)

    r.eval(TEST_NOTEBOOK)
    time.sleep(1)
    r.test("notebooks", lambda: expect("FE Server Test" in r.fe("nbs"), True))
    r.test("cells", lambda: expect(len(r.fe("cells", "FE Server Test").splitlines()), 4))
    r.test("screenshot", lambda: expect(os.path.exists(r.fe("screenshot", "FE Server Test").split(" (")[0]), True))
    r.test("locate box", lambda: r.fe("locate", "--box", "fetestButton", "--notebook", "FE Server Test"))
    r.test("click box", lambda: (r.fe("click", "--box", "fetestButton", "--notebook", "FE Server Test"),
                                 time.sleep(0.8), expect(r.eval("Global`fetestPressed"), "1")))
    r.test("press box", lambda: (r.fe("press", "fetestButton", "--notebook", "FE Server Test"), time.sleep(0.8),
                                 expect(r.eval("Global`fetestPressed"), "2")))
    r.test("click docked box", lambda: (r.fe("click", "--box", "fetestDocked", "--notebook", "FE Server Test"),
                                        time.sleep(0.8), expect(r.eval("Global`fetestPressed"), "12")))
    r.test("click a box in a covered window", lambda: click_covered(r))
    r.test("type into field", lambda: (
        r.fe("click", "--box", "fetestField", "--notebook", "FE Server Test"), r.fe("key", SELECT_ALL),
        r.fe("type", 'Hello, World! {"q"} ~`@#$%^&*()_+'), r.fe("key", "Return"), time.sleep(0.8),
        expect(r.eval("Global`fetestField", "--form", "String"), 'Hello, World! {"q"} ~`@#$%^&*()_+')))
    r.test("locate text in a text cell", lambda: r.fe("locate", "--text", "searchable", "--notebook", "FE Server Test"))
    r.test("type into a cell", lambda: (
        r.fe("type", " more", "--cell", json.loads(r.fe("--json", "cells", "FE Server Test"))[3]["id"]),
        expect(r.fe("cells", "FE Server Test").splitlines()[3].endswith("Some searchable text more"), True)))
    r.test("docked cells are listed", lambda: expect(
        any(c["style"] == "DockedCell" for c in json.loads(r.fe("--json", "cells", "FE Server Test", "--attached"))), True))
    r.test("duplicate titles are ambiguous", lambda: duplicate_titles(r))
    r.test("region clipped to the screen", lambda: region_clipped(r))
    r.test("oversized request is refused", lambda: expect(oversized_request(r), "RequestTooLarge"))
    r.test("read an attached cell", lambda: r.fe(
        "read", json.loads(r.fe("--json", "cells", "FE Server Test", "--attached"))[0]["ref"]))
    r.test("click image point", lambda: (r.fe("screenshot", "FE Server Test"), r.fe("click", "--image", "10,10")))
    r.test("messages window", lambda: r.fe("messages", "--clear"))
    r.test("click outside the screen", lambda: expect("outside the screen" in r.fails("click", "99999,99999"), True))
    r.test("ambiguous notebook", lambda: (
        r.eval('CreateDocument[{}, WindowTitle -> "FE Server Test 2"]'),
        expect("AmbiguousNotebook" in r.fails("cells", "Server Test"), True),
        r.fe("close", "FE Server Test 2")))
    r.test("close notebook", lambda: (r.fe("close", "FE Server Test"),
                                      expect("FE Server Test" in r.fe("nbs"), False)))
    if launched:  # last: the kernel is replaced (only possible in a front end that fe.py launched)
        r.test("MathLink logging", lambda: snooping(r))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("-s", "--server", help="test this running server instead of launching one")
    args = parser.parse_args()

    launched = None
    if not args.server:
        out = subprocess.run(FE + ["--json", "launch"], capture_output=True, text=True, encoding="utf-8", timeout=300)
        if out.returncode != 0:
            print("launch failed:", out.stderr or out.stdout)
            return 1
        launched = json.loads(out.stdout)["port"]
        print(f"launched front end server on port {launched}")
    runner = Runner(args.server or launched)
    try:
        run_tests(runner, launched=bool(launched))
    finally:
        if launched:
            subprocess.run(FE + ["-s", str(launched), "stop"], capture_output=True, text=True, encoding="utf-8", timeout=60)
    print(f"\n{'FAILED: ' + ', '.join(runner.failures) if runner.failures else 'all tests passed'}")
    return 1 if runner.failures else 0


if __name__ == "__main__":
    sys.exit(main())
