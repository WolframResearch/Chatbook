"""Minimal macOS helpers for driving a Wolfram front end (screenshots, window queries, synthetic input).

The macOS counterpart of fe_x11.py and fe_win32.py, with the same interface. Pure Python standard library: talks to
CoreGraphics, CoreFoundation and the Accessibility API (ApplicationServices) through ctypes. All coordinates are global
display points (top left origin, as for CGWindow bounds and CGEvents); screenshots have the displays' full (e.g. Retina)
resolution, so their images can have more pixels than the captured region has points.

Needs two privacy permissions for the app that runs fe.py (e.g. the terminal): Screen Recording (screenshots and window
titles) and Accessibility (mouse and keyboard input, raising windows).
"""

import ctypes
import ctypes.util
import os
import subprocess
import time
from ctypes import POINTER, Structure, byref, c_bool, c_double, c_int, c_int32, c_long, c_uint16, c_uint32, c_uint64
from ctypes import c_void_p, c_size_t

from fe_image import encode_png


class ScreenError(Exception):
    pass


# ---------------------------------------------------------------------------------------------------------------------
# Library setup
# ---------------------------------------------------------------------------------------------------------------------

def _framework(name):
    return ctypes.CDLL(f"/System/Library/Frameworks/{name}.framework/{name}")


cf = _framework("CoreFoundation")
cg = _framework("CoreGraphics")
ax = _framework("ApplicationServices")
libc = ctypes.CDLL(None)


class CGPoint(Structure):
    _fields_ = [("x", c_double), ("y", c_double)]


class CGSize(Structure):
    _fields_ = [("width", c_double), ("height", c_double)]


class CGRect(Structure):
    _fields_ = [("origin", CGPoint), ("size", CGSize)]


class ProcessSerialNumber(Structure):
    _fields_ = [("high", c_uint32), ("low", c_uint32)]


kCFStringEncodingUTF8 = 0x08000100
kCFNumberDoubleType = 13
kCGWindowListOptionOnScreenOnly, kCGWindowListExcludeDesktopElements = 1 << 0, 1 << 4
kCGWindowListOptionIncludingWindow = 1 << 3
kCGNullWindowID = 0
kCGWindowImageDefault, kCGWindowImageBoundsIgnoreFraming = 0, 1 << 0
kCGImageAlphaNoneSkipLast = 5
kCGEventSourceStateHIDSystemState = 1
kCGHIDEventTap = 0
kCGScrollEventUnitLine = 1
kCGMouseEventClickState = 1
kAXErrorSuccess = 0

# CGEventType values: (down, up, dragged) per button, as numbered by X11 (1 left, 2 middle, 3 right):
MOUSE_EVENTS = {1: (1, 2, 6), 2: (25, 26, 27), 3: (3, 4, 7)}
CG_BUTTONS = {1: 0, 2: 2, 3: 1}
kCGEventMouseMoved = 5

# CGEventFlags of the modifier keys, and their virtual key codes:
FLAGS = {"shift": 0x20000, "ctrl": 0x40000, "alt": 0x80000, "cmd": 0x100000}
MODIFIER_KEYCODES = {"shift": 56, "ctrl": 59, "alt": 58, "cmd": 55}


def _signatures():
    for lib, name, args, res in [
        (cf, "CFRelease", [c_void_p], None),
        (cf, "CFRetain", [c_void_p], c_void_p),
        (cf, "CFArrayGetCount", [c_void_p], c_long),
        (cf, "CFArrayGetValueAtIndex", [c_void_p, c_long], c_void_p),
        (cf, "CFDictionaryGetValue", [c_void_p, c_void_p], c_void_p),
        (cf, "CFStringCreateWithCString", [c_void_p, ctypes.c_char_p, c_uint32], c_void_p),
        (cf, "CFStringGetLength", [c_void_p], c_long),
        (cf, "CFStringGetCString", [c_void_p, ctypes.c_char_p, c_long, c_uint32], c_bool),
        (cf, "CFStringGetMaximumSizeForEncoding", [c_long, c_uint32], c_long),
        (cf, "CFNumberGetValue", [c_void_p, c_int, c_void_p], c_bool),
        (cf, "CFGetTypeID", [c_void_p], c_size_t),
        (cf, "CFStringGetTypeID", [], c_size_t),
        (cg, "CGWindowListCopyWindowInfo", [c_uint32, c_uint32], c_void_p),
        (cg, "CGRectMakeWithDictionaryRepresentation", [c_void_p, POINTER(CGRect)], c_bool),
        (cg, "CGWindowListCreateImage", [CGRect, c_uint32, c_uint32, c_uint32], c_void_p),
        (cg, "CGImageGetWidth", [c_void_p], c_size_t),
        (cg, "CGImageGetHeight", [c_void_p], c_size_t),
        (cg, "CGImageRelease", [c_void_p], None),
        (cg, "CGColorSpaceCreateDeviceRGB", [], c_void_p),
        (cg, "CGColorSpaceRelease", [c_void_p], None),
        (cg, "CGBitmapContextCreate", [c_void_p, c_size_t, c_size_t, c_size_t, c_size_t, c_void_p, c_uint32],
         c_void_p),
        (cg, "CGContextDrawImage", [c_void_p, CGRect, c_void_p], None),
        (cg, "CGContextSetInterpolationQuality", [c_void_p, c_int], None),
        (cg, "CGContextRelease", [c_void_p], None),
        (cg, "CGGetActiveDisplayList", [c_uint32, POINTER(c_uint32), POINTER(c_uint32)], c_int32),
        (cg, "CGDisplayBounds", [c_uint32], CGRect),
        (cg, "CGPreflightScreenCaptureAccess", [], c_bool),
        (cg, "CGEventSourceCreate", [c_int32], c_void_p),
        (cg, "CGEventCreate", [c_void_p], c_void_p),
        (cg, "CGEventGetLocation", [c_void_p], CGPoint),
        (cg, "CGEventCreateMouseEvent", [c_void_p, c_uint32, CGPoint, c_uint32], c_void_p),
        (cg, "CGEventCreateKeyboardEvent", [c_void_p, c_uint16, c_bool], c_void_p),
        (cg, "CGEventCreateScrollWheelEvent2", [c_void_p, c_uint32, c_uint32, c_int32, c_int32, c_int32], c_void_p),
        (cg, "CGEventKeyboardSetUnicodeString", [c_void_p, c_long, POINTER(c_uint16)], None),
        (cg, "CGEventSetFlags", [c_void_p, c_uint64], None),
        (cg, "CGEventSetIntegerValueField", [c_void_p, c_uint32, ctypes.c_int64], None),
        (cg, "CGEventPost", [c_uint32, c_void_p], None),
        (ax, "AXIsProcessTrusted", [], c_bool),
        (ax, "AXUIElementCreateApplication", [c_int], c_void_p),
        (ax, "AXUIElementCreateSystemWide", [], c_void_p),
        (ax, "AXUIElementCopyAttributeValue", [c_void_p, c_void_p, POINTER(c_void_p)], c_int32),
        (ax, "AXUIElementSetAttributeValue", [c_void_p, c_void_p, c_void_p], c_int32),
        (ax, "AXUIElementPerformAction", [c_void_p, c_void_p], c_int32),
        (ax, "AXUIElementCopyElementAtPosition", [c_void_p, ctypes.c_float, ctypes.c_float, POINTER(c_void_p)],
         c_int32),
        (ax, "AXUIElementGetPid", [c_void_p, POINTER(c_int)], c_int32),
        (ax, "AXUIElementSetMessagingTimeout", [c_void_p, ctypes.c_float], c_int32),
        (ax, "_AXUIElementGetWindow", [c_void_p, POINTER(c_uint32)], c_int32),
        (ax, "GetFrontProcess", [POINTER(ProcessSerialNumber)], c_int32),
        (ax, "GetProcessPID", [POINTER(ProcessSerialNumber), POINTER(c_int)], c_int32),
    ]:
        f = getattr(lib, name)
        f.argtypes, f.restype = args, res
    libc.proc_pidpath.argtypes = [c_int, ctypes.c_char_p, c_uint32]
    try:  # private, but stable: the process that macOS's privacy permissions (TCC) are checked for
        libc.responsibility_get_pid_responsible_for_pid.argtypes = [c_int]
        libc.responsibility_get_pid_responsible_for_pid.restype = c_int
    except AttributeError:
        pass


_signatures()
kCFBooleanTrue = c_void_p.in_dll(cf, "kCFBooleanTrue")
_strings = {}


def _cfstr(text):
    """A CFString constant (kept for the life of the process)."""
    if text not in _strings:
        _strings[text] = cf.CFStringCreateWithCString(None, text.encode(), kCFStringEncodingUTF8)
    return _strings[text]


def _str(ref):
    if not ref or cf.CFGetTypeID(ref) != cf.CFStringGetTypeID():
        return ""
    size = cf.CFStringGetMaximumSizeForEncoding(cf.CFStringGetLength(ref), kCFStringEncodingUTF8) + 1
    buf = ctypes.create_string_buffer(size)
    return buf.value.decode("utf-8", "replace") if cf.CFStringGetCString(ref, buf, size, kCFStringEncodingUTF8) else ""


def _number(ref, default=0):
    value = c_double()
    return value.value if ref and cf.CFNumberGetValue(ref, kCFNumberDoubleType, byref(value)) else default


# ---------------------------------------------------------------------------------------------------------------------
# Permissions
# ---------------------------------------------------------------------------------------------------------------------

def _process_path(pid):
    buf = ctypes.create_string_buffer(4096)
    return buf.value.decode("utf-8", "replace") if libc.proc_pidpath(pid, buf, 4096) > 0 else None


def _parent_pid(pid):
    try:
        out = subprocess.run(["ps", "-o", "ppid=", "-p", str(pid)], capture_output=True, text=True, timeout=5).stdout
        return int(out.strip() or 0)
    except (OSError, ValueError, subprocess.SubprocessError):
        return 0


def responsible_app():
    """The program that macOS asks the user to grant privacy permissions to on behalf of this process: the app bundle
    of the nearest app among its responsible process and that process's ancestors (e.g. Terminal.app), else the
    responsible process's executable."""
    try:
        pid = libc.responsibility_get_pid_responsible_for_pid(os.getpid())
    except AttributeError:
        pid = -1
    pid = pid if pid > 0 else os.getpid()
    first = _process_path(pid) or "this program"
    for _ in range(20):
        path = _process_path(pid) or ""
        if ".app/" in path:
            return path.split(".app/")[0] + ".app"
        pid = _parent_pid(pid)
        if pid <= 1:
            break
    return f"{first} (or the app that started it, such as your terminal, editor or agent app)"


def require_permission(kind):
    """Fail with an explanation when a privacy permission is missing: without Screen Recording, captures only show the
    desktop and window titles are empty; without Accessibility, synthetic input is silently dropped."""
    if kind == "Screen Recording":
        granted = cg.CGPreflightScreenCaptureAccess()
        needed = "screenshots and window titles"
    else:
        granted = ax.AXIsProcessTrusted()
        needed = "synthetic mouse and keyboard input and raising windows"
    if not granted:
        raise ScreenError(f"macOS has not given this process the {kind} permission, which {needed} need. Allow "
                          f"{responsible_app()} in System Settings > Privacy & Security > {kind}, then quit and "
                          f"reopen it. Commands that need no screen access still work: eval, press, cells, "
                          f"screenshot --fe.")


# ---------------------------------------------------------------------------------------------------------------------
# Accessibility helpers
# ---------------------------------------------------------------------------------------------------------------------

def _ax_value(element, attribute):
    """An attribute's value (a CF object the caller must release), or None."""
    value = c_void_p()
    if ax.AXUIElementCopyAttributeValue(element, _cfstr(attribute), byref(value)) != kAXErrorSuccess:
        return None
    return value.value


def _ax_window_id(element):
    wid = c_uint32()
    return wid.value if ax._AXUIElementGetWindow(element, byref(wid)) == kAXErrorSuccess else None


def _ax_app(pid):
    app = ax.AXUIElementCreateApplication(pid)
    ax.AXUIElementSetMessagingTimeout(app, 2.0)  # don't hang on a busy application
    return app


# ---------------------------------------------------------------------------------------------------------------------
# Display
# ---------------------------------------------------------------------------------------------------------------------

class Display:
    """The macOS desktop (all displays). `name` is accepted for compatibility with fe_x11.Display and ignored."""

    def __init__(self, name=None):
        self.name = name or "desktop"
        count, ids = c_uint32(), (c_uint32 * 16)()
        cg.CGGetActiveDisplayList(16, ids, byref(count))
        bounds = [cg.CGDisplayBounds(ids[i]) for i in range(count.value)]
        if not bounds:
            raise ScreenError("No active display")
        left = min(b.origin.x for b in bounds)
        top = min(b.origin.y for b in bounds)
        self.left, self.top = int(left), int(top)
        self.width = int(max(b.origin.x + b.size.width for b in bounds) - left)
        self.height = int(max(b.origin.y + b.size.height for b in bounds) - top)
        self._source = None

    def close(self):
        if self._source:
            cf.CFRelease(self._source)
            self._source = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()

    # --- windows -----------------------------------------------------------------------------------------------------

    def _window_info(self, option, window=kCGNullWindowID):
        """[{id, name, owner, pid, layer, alpha, bounds}] from CGWindowListCopyWindowInfo, front to back."""
        array = cg.CGWindowListCopyWindowInfo(option, window)
        if not array:
            return []
        found = []
        try:
            for i in range(cf.CFArrayGetCount(array)):
                info = cf.CFArrayGetValueAtIndex(array, i)
                get = lambda key: cf.CFDictionaryGetValue(info, _cfstr(key))  # noqa: E731
                rect = CGRect()
                if not cg.CGRectMakeWithDictionaryRepresentation(get("kCGWindowBounds"), byref(rect)):
                    continue
                found.append({
                    "id": int(_number(get("kCGWindowNumber"))), "name": _str(get("kCGWindowName")),
                    "owner": _str(get("kCGWindowOwnerName")), "pid": int(_number(get("kCGWindowOwnerPID"))) or None,
                    "layer": int(_number(get("kCGWindowLayer"))), "alpha": _number(get("kCGWindowAlpha"), 1),
                    "onscreen": bool(_number(get("kCGWindowIsOnscreen"))),
                    "bounds": (int(round(rect.origin.x)), int(round(rect.origin.y)), int(round(rect.size.width)),
                               int(round(rect.size.height))),
                })
        finally:
            cf.CFRelease(array)
        return found

    def windows(self, only_viewable=True):
        """List windows in stacking order, bottom to top. x, y, width and height are the window's content area (below
        the title bar, i.e. what a notebook's WindowSize measures); `frame` is the whole window. Windows above the
        normal level (menus, tooltips, popups) are flagged as override_redirect, like X11 popups."""
        require_permission("Screen Recording")  # window titles are empty without it
        option = kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements if only_viewable else 0
        found = []
        for w in reversed(self._window_info(option)):
            x, y, width, height = w["bounds"]
            popup = w["layer"] != 0
            title = 0 if popup or not w["name"] else self._title_bar(w)
            found.append({
                "id": w["id"], "name": w["name"], "class": w["owner"], "instance": w["owner"], "pid": w["pid"],
                "x": x, "y": y + title, "width": width, "height": height - title, "frame": [x, y, width, height],
                "outer": [x, y], "viewable": w["onscreen"], "override_redirect": popup, "layer": w["layer"],
            })
        return found

    TITLE_BAR = 28  # points: the title bar of a standard macOS window (macOS 11 and later)

    def _title_bar(self, w):
        return self.TITLE_BAR if w["bounds"][3] > self.TITLE_BAR else 0

    def geometry(self, window):
        """Return (x, y, width, height, viewable, popup) of a window's whole rectangle, or None."""
        info = next((w for w in self._window_info(kCGWindowListOptionIncludingWindow, window) if w["id"] == window),
                    None)
        if not info:
            return None
        return tuple(info["bounds"]) + (info["onscreen"], info["layer"] != 0)

    def window_pid(self, window):
        info = next((w for w in self._window_info(kCGWindowListOptionIncludingWindow, window) if w["id"] == window),
                    None)
        return info["pid"] if info else None

    def toplevel_frame(self, window):
        return window

    @staticmethod
    def dpi():
        """Front end points are display points on macOS."""
        return 72

    def window_at(self, x, y):
        """The window that would receive a click at a screen point (by the Accessibility API's hit testing), or
        None. A window of another process is reported by the frontmost window of that process at the point."""
        require_permission("Accessibility")
        system = ax.AXUIElementCreateSystemWide()
        element = c_void_p()
        try:
            if ax.AXUIElementCopyElementAtPosition(system, float(x), float(y), byref(element)) != kAXErrorSuccess:
                return None
            pid = c_int()
            ax.AXUIElementGetPid(element, byref(pid))
            cf.CFRelease(element)
        finally:
            cf.CFRelease(system)
        for w in self._window_info(kCGWindowListOptionOnScreenOnly):  # front to back
            bx, by, bw, bh = w["bounds"]
            if w["pid"] == pid.value and bx <= x < bx + bw and by <= y < by + bh:
                return w["id"]
        return None

    @staticmethod
    def selection_color():
        """The front end highlights selections in the system's text highlight color (System Settings > Appearance)."""
        try:
            out = subprocess.run(["defaults", "read", "-g", "AppleHighlightColor"], capture_output=True, text=True,
                                 timeout=5).stdout.split()
            if len(out) >= 3:
                return tuple(round(float(v) * 255) for v in out[:3])
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
        return 179, 215, 255  # the default (blue)

    def close_window(self, window):
        """Close a window as its close button would."""
        element = self._ax_window(window)
        if element:
            try:
                button = _ax_value(element, "AXCloseButton")
                if button:
                    ax.AXUIElementPerformAction(button, _cfstr("AXPress"))
                    cf.CFRelease(button)
            finally:
                cf.CFRelease(element)

    def _ax_window(self, window):
        """The Accessibility element of a window (to release), or None."""
        require_permission("Accessibility")
        pid = self.window_pid(window)
        if not pid:
            return None
        app = _ax_app(pid)
        try:
            windows = _ax_value(app, "AXWindows")
            if not windows:
                return None
            try:
                for i in range(cf.CFArrayGetCount(windows)):
                    element = cf.CFArrayGetValueAtIndex(windows, i)
                    if _ax_window_id(element) == window:
                        return cf.CFRetain(element)
            finally:
                cf.CFRelease(windows)
        finally:
            cf.CFRelease(app)
        return None

    # --- screenshots -------------------------------------------------------------------------------------------------

    @staticmethod
    def _pixels(image, width, height):
        """Draw a CGImage into an RGB buffer of the given size. Returns (width, height, packed RGB bytes)."""
        space = cg.CGColorSpaceCreateDeviceRGB()
        buf = ctypes.create_string_buffer(width * height * 4)
        context = cg.CGBitmapContextCreate(buf, width, height, 8, width * 4, space, kCGImageAlphaNoneSkipLast)
        cg.CGColorSpaceRelease(space)
        if not context:
            raise ScreenError("CGBitmapContextCreate failed")
        try:
            cg.CGContextSetInterpolationQuality(context, 3)  # high: area averaging when scaling down
            cg.CGContextDrawImage(context, CGRect(CGPoint(0, 0), CGSize(width, height)), image)
        finally:
            cg.CGContextRelease(context)
        rgbx = buf.raw
        rgb = bytearray(width * height * 3)
        rgb[0::3], rgb[1::3], rgb[2::3] = rgbx[0::4], rgbx[1::4], rgbx[2::4]
        return width, height, rgb

    def _image(self, x, y, width, height, window=None):
        require_permission("Screen Recording")
        if window is None:
            image = cg.CGWindowListCreateImage(CGRect(CGPoint(x, y), CGSize(width, height)),
                                               kCGWindowListOptionOnScreenOnly, kCGNullWindowID, kCGWindowImageDefault)
        else:
            image = cg.CGWindowListCreateImage(CGRect(CGPoint(0, 0), CGSize(0, 0)), kCGWindowListOptionIncludingWindow,
                                               window, kCGWindowImageBoundsIgnoreFraming)
        if not image:
            raise ScreenError("CGWindowListCreateImage failed")
        return image

    def _clip(self, x, y, width, height):
        width = self.left + self.width - x if width is None else width
        height = self.top + self.height - y if height is None else height
        x0, y0 = max(self.left, x), max(self.top, y)
        x1, y1 = min(self.left + self.width, x + width), min(self.top + self.height, y + height)
        if x1 <= x0 or y1 <= y0:
            raise ScreenError(f"Capture region {x},{y} {width}x{height} lies outside the screen")
        return x0, y0, x1 - x0, y1 - y0

    def capture(self, x=0, y=0, width=None, height=None):
        """Capture a region of the screen at one pixel per point. Returns (width, height, packed RGB bytes).

        The region is clipped to the screen. This shows exactly what is visible, including popup menus and
        overlapping windows.
        """
        x, y, w, h = self._clip(x, y, width, height)
        image = self._image(x, y, w, h)
        try:
            return self._pixels(image, int(w), int(h))
        finally:
            cg.CGImageRelease(image)

    def screenshot(self, path, x=0, y=0, width=None, height=None, scale=1.0):
        """Save a region at the displays' full resolution (times `scale`)."""
        x, y, w, h = self._clip(x, y, width, height)
        image = self._image(x, y, w, h)
        try:
            pw, ph = cg.CGImageGetWidth(image), cg.CGImageGetHeight(image)
            return self._save(path, *self._pixels(image, max(1, round(pw * scale)), max(1, round(ph * scale))))
        finally:
            cg.CGImageRelease(image)

    def screenshot_window(self, path, window, scale=1.0):
        """Screenshot a window's own content, also where other windows cover it, without raising it (popup menus are
        separate windows and are not included). Also returns the window's screen position."""
        geo = self.geometry(window)
        if not geo:
            raise ScreenError(f"No such window {window}")
        image = self._image(0, 0, 0, 0, window=window)
        try:
            pw, ph = cg.CGImageGetWidth(image), cg.CGImageGetHeight(image)
            shot = self._save(path, *self._pixels(image, max(1, round(pw * scale)), max(1, round(ph * scale))))
        finally:
            cg.CGImageRelease(image)
        return dict(shot, x=geo[0], y=geo[1], capturedWidth=geo[2], capturedHeight=geo[3])

    @staticmethod
    def _save(path, w, h, rgb):
        with open(path, "wb") as f:
            f.write(encode_png(w, h, rgb))
        return {"path": path, "width": w, "height": h}

    # --- focus -------------------------------------------------------------------------------------------------------

    def activate(self, window):
        """Bring a window to the front, make its application the active one, and give it the keyboard focus."""
        element = self._ax_window(window)
        if not element:
            raise ScreenError(f"Cannot find window {window} through the Accessibility API")
        pid = self.window_pid(window)
        app = _ax_app(pid)
        try:
            ax.AXUIElementSetAttributeValue(app, _cfstr("AXFrontmost"), kCFBooleanTrue)
            ax.AXUIElementSetAttributeValue(element, _cfstr("AXMain"), kCFBooleanTrue)
            ax.AXUIElementPerformAction(element, _cfstr("AXRaise"))
        finally:
            cf.CFRelease(app)
            cf.CFRelease(element)
        for _ in range(20):
            if self.focused_window() == window:
                return True
            time.sleep(0.05)
        return False

    def focused_window(self):
        """The window that has the keyboard focus (the focused window of the active application), or 0."""
        pid = self.frontmost_pid()
        if not pid or not ax.AXIsProcessTrusted():
            return 0
        # (The system-wide element's AXFocusedApplication often fails with kAXErrorCannotComplete.)
        app = _ax_app(pid)
        try:
            window = _ax_value(app, "AXFocusedWindow")
            if not window:
                return 0
            try:
                return _ax_window_id(window) or 0
            finally:
                cf.CFRelease(window)
        finally:
            cf.CFRelease(app)

    @staticmethod
    def frontmost_pid():
        """The process id of the active application, or None."""
        psn, pid = ProcessSerialNumber(), c_int()
        if ax.GetFrontProcess(byref(psn)) != 0 or ax.GetProcessPID(byref(psn), byref(pid)) != 0:
            return None
        return pid.value or None

    def foreground_description(self):
        window = self.focused_window()
        info = next((w for w in self._window_info(kCGWindowListOptionIncludingWindow, window) if w["id"] == window),
                    None) if window else None
        if not info:
            return "no window"
        return f"the window {info['name']!r} of {info['owner'] or 'an unknown program'} (pid {info['pid']})"

    # --- pointer -----------------------------------------------------------------------------------------------------

    def pointer(self):
        event = cg.CGEventCreate(None)
        try:
            p = cg.CGEventGetLocation(event)
        finally:
            cf.CFRelease(event)
        return p.x, p.y

    def _post(self, event, flags=0):
        if not event:
            raise ScreenError("Could not create a synthetic event")
        try:
            if flags is not None:
                cg.CGEventSetFlags(event, flags)
            cg.CGEventPost(kCGHIDEventTap, event)
        finally:
            cf.CFRelease(event)

    def _event_source(self):
        require_permission("Accessibility")  # events are dropped without it
        if not self._source:
            self._source = cg.CGEventSourceCreate(kCGEventSourceStateHIDSystemState)
        return self._source

    _flags = 0  # modifier flags of the keys held by _press_modifiers
    _held_button = None

    def move(self, x, y):
        source = self._event_source()
        point = CGPoint(float(x), float(y))
        if self._held_button:
            event = cg.CGEventCreateMouseEvent(source, MOUSE_EVENTS[self._held_button][2], point,
                                               CG_BUTTONS[self._held_button])
        else:
            event = cg.CGEventCreateMouseEvent(source, kCGEventMouseMoved, point, 0)
        self._post(event, self._flags)

    def button(self, button, press, count=1):
        if button in (4, 5, 6, 7):  # X11 wheel buttons
            if press:
                self._wheel(-1 if button in (5, 7) else 1, horizontal=button in (6, 7))
            return
        source = self._event_source()
        x, y = self.pointer()
        event = cg.CGEventCreateMouseEvent(source, MOUSE_EVENTS[button][0 if press else 1], CGPoint(x, y),
                                           CG_BUTTONS[button])
        if event:
            cg.CGEventSetIntegerValueField(event, kCGMouseEventClickState, count)
        self._held_button = button if press else None
        self._post(event, self._flags)

    def _wheel(self, lines, horizontal=False):
        # Positive deltas scroll up (vertical) or left (horizontal):
        event = cg.CGEventCreateScrollWheelEvent2(self._event_source(), kCGScrollEventUnitLine, 2,
                                                  0 if horizontal else lines, lines if horizontal else 0, 0)
        self._post(event, self._flags)

    def click(self, x, y, button=1, count=1, modifiers=(), delay=0.05):
        self.move(x, y)
        time.sleep(delay)
        held = self._press_modifiers(modifiers)
        try:
            for i in range(count):
                # Each click of a double click carries its number, as macOS counts clicks itself:
                self.button(button, True, count=i + 1)
                try:
                    time.sleep(0.01)
                finally:
                    self.button(button, False, count=i + 1)  # never leave the button held (e.g. on Ctrl-C)
                time.sleep(0.06 if count > 1 else delay)
        finally:
            self._release_modifiers(held)

    def drag(self, x0, y0, x1, y1, button=1, steps=12, delay=0.02):
        self.move(x0, y0)
        time.sleep(delay)
        self.button(button, True)
        try:
            for i in range(1, steps + 1):
                self.move(x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps)
                time.sleep(delay)
        finally:
            self.button(button, False)

    def scroll(self, x, y, clicks=3, horizontal=False):
        """Scroll at (x, y). Positive clicks scroll down/right, negative up/left."""
        self.move(x, y)
        time.sleep(0.03)
        for _ in range(abs(int(clicks))):
            self._wheel(-1 if clicks > 0 else 1, horizontal=horizontal)
            time.sleep(0.02)

    # --- keyboard ----------------------------------------------------------------------------------------------------

    # Modifier names as in fe_x11 ("meta" is Alt, i.e. Option, as on Linux and Windows; "cmd", "super" and "win" are
    # the Command key). Front end shortcuts that use Ctrl on Linux and Windows use Command on macOS: `cmd+a`.
    _MODIFIERS = {
        "ctrl": "ctrl", "control": "ctrl", "shift": "shift", "alt": "alt", "meta": "alt", "option": "alt",
        "super": "cmd", "win": "cmd", "cmd": "cmd", "command": "cmd",
    }

    # X11 keysym names (as accepted by fe_x11), so that key names work the same on all platforms:
    _KEY_ALIASES = {
        "enter": "Return", "return": "Return", "esc": "Escape", "escape": "Escape", "tab": "Tab",
        "backspace": "BackSpace", "bs": "BackSpace", "delete": "Delete", "del": "Delete", "space": "space",
        "up": "Up", "down": "Down", "left": "Left", "right": "Right", "home": "Home", "end": "End",
        "pageup": "Prior", "pgup": "Prior", "pagedown": "Next", "pgdn": "Next", "page_up": "Prior",
        "page_down": "Next", "kp_enter": "KP_Enter", "insert": "Help",
    }

    # macOS virtual key codes (kVK_*):
    _KEYCODES = {
        "Return": 36, "KP_Enter": 76, "Tab": 48, "space": 49, "BackSpace": 51, "Escape": 53, "Delete": 117,
        "Help": 114, "Home": 115, "End": 119, "Prior": 116, "Next": 121, "Left": 123, "Right": 124, "Down": 125,
        "Up": 126, "Shift_L": 56, "Shift_R": 60, "Control_L": 59, "Control_R": 62, "Alt_L": 58, "Alt_R": 61,
        "Super_L": 55, "Super_R": 54, "Caps_Lock": 57, "KP_Add": 69, "KP_Subtract": 78, "KP_Multiply": 67,
        "KP_Divide": 75, "KP_Decimal": 65, "KP_Equal": 81, "Clear": 71,
        **dict(zip((f"KP_{n}" for n in range(10)), (82, 83, 84, 85, 86, 87, 88, 89, 91, 92))),
        **dict(zip((f"F{n}" for n in range(1, 21)), (122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105,
                                                       107, 113, 106, 64, 79, 80, 90))),
    }

    # Characters on the US (ANSI) keyboard: (key code, shift needed):
    _ANSI = "asdfhgzxcv\0bqweryt123465=97-80]ou[ip\0lj'k;\\,/nm.\0\0`"
    _ANSI_SHIFTED = 'ASDFHGZXCV\0BQWERYT!@#$^%+(&_*)}OU{IP\0LJ"K:|<?NM>\0\0~'
    _CHARS = {**{c: (i, False) for i, c in enumerate(_ANSI) if c != "\0"},
              **{c: (i, True) for i, c in enumerate(_ANSI_SHIFTED) if c != "\0"}, " ": (49, False)}

    _CHAR_NAMES = {
        "exclam": "!", "quotedbl": '"', "numbersign": "#", "dollar": "$", "percent": "%", "ampersand": "&",
        "apostrophe": "'", "parenleft": "(", "parenright": ")", "asterisk": "*", "plus": "+", "comma": ",",
        "minus": "-", "period": ".", "slash": "/", "colon": ":", "semicolon": ";", "less": "<", "equal": "=",
        "greater": ">", "question": "?", "at": "@", "bracketleft": "[", "backslash": "\\", "bracketright": "]",
        "asciicircum": "^", "underscore": "_", "grave": "`", "braceleft": "{", "bar": "|", "braceright": "}",
        "asciitilde": "~",
    }

    _CONTROL_CHARACTERS = {"\n": "Return", "\r": "Return", "\t": "Tab", "\b": "BackSpace", "\x1b": "Escape",
                           "\x7f": "Delete"}

    def keysym(self, name):
        """Resolve a key name ('Return', 'a', 'F5', an alias like 'enter', or an X11 name like 'comma') or a single
        character to (key code, shift needed)."""
        if len(name) == 1 and name in self._CONTROL_CHARACTERS:
            name = self._CONTROL_CHARACTERS[name]
        if len(name) > 1:
            name = self._CHAR_NAMES.get(name, name)
        if len(name) > 1:
            code = self._KEYCODES.get(self._KEY_ALIASES.get(name.lower(), name))
            if code is None:
                raise ScreenError(f"Unknown key name: {name!r}")
            return code, False
        if name not in self._CHARS:
            raise ScreenError(f"The key {name!r} is not on the US keyboard layout; type it with `type` instead")
        return self._CHARS[name]

    def _key_event(self, code, press, flags=None):
        self._post(cg.CGEventCreateKeyboardEvent(self._event_source(), code, press),
                   self._flags if flags is None else flags)

    def _press_modifiers(self, modifiers):
        """Press modifier keys; returns their names for _release_modifiers."""
        held = []
        try:
            for mod in modifiers:
                name = self._MODIFIERS.get(mod.lower())
                if not name:
                    raise ScreenError(f"Unknown modifier: {mod!r} (use cmd, ctrl, shift, alt, or meta)")
                held.append(name)
                self._flags |= FLAGS[name]
                self._key_event(MODIFIER_KEYCODES[name], True)
        except BaseException:
            self._release_modifiers(held)
            raise
        return held

    def _release_modifiers(self, held):
        for name in reversed(held):
            self._flags &= ~FLAGS[name]
            self._key_event(MODIFIER_KEYCODES[name], False)

    def _tap(self, code, shift=False, text=None):
        """Press and release a key. `text` overrides the characters the key types (see type_text)."""
        flags = self._flags | (FLAGS["shift"] if shift else 0)
        for press in (True, False):
            event = cg.CGEventCreateKeyboardEvent(self._event_source(), code, press)
            if event and text is not None:
                units = text.encode("utf-16-le")
                array = (c_uint16 * (len(units) // 2)).from_buffer_copy(units)
                cg.CGEventKeyboardSetUnicodeString(event, len(array), array)
            self._post(event, flags)
            if press:
                time.sleep(0.005)

    def parse_key(self, combo):
        """Split a key combination like 'cmd+shift+Return' into (modifiers, (key code, shift needed)), checking every
        name."""
        parts = combo.split("+") if combo != "+" else ["+"]
        if parts[-1] == "" and len(parts) > 1:  # e.g. "cmd++"
            parts = parts[:-2] + ["+"]
        *mods, main = parts
        for mod in mods:
            if mod.lower() not in self._MODIFIERS:
                raise ScreenError(f"Unknown modifier: {mod!r} (use cmd, ctrl, shift, alt, or meta)")
        return mods, self.keysym(main)

    def key(self, combo, repeat=1, delay=0.03):
        """Press a key combination such as 'cmd+shift+Return', 'Escape', 'shift+Return', 'cmd+a'."""
        mods, (code, shift) = self.parse_key(combo)
        shift = shift and "shift" not in [m.lower() for m in mods]
        for _ in range(repeat):
            held = self._press_modifiers(mods)
            try:
                self._tap(code, shift)
            finally:
                self._release_modifiers(held)
            time.sleep(delay)

    def type_text(self, text, delay=0.012):
        """Type literal text (newlines become Return, tabs become Tab). Characters are sent as Unicode text, so they
        don't depend on the keyboard layout."""
        text = text.replace("\r\n", "\n")
        for ch in text:  # fail before typing anything
            if ch not in self._CONTROL_CHARACTERS and (ord(ch) < 0x20 or 0x7F <= ord(ch) < 0xA0):
                raise ScreenError(f"Cannot type control character {ch!r}")
        self._event_source()
        for ch in text:
            if ch in self._CONTROL_CHARACTERS:
                self._tap(*self.keysym(ch))
            else:
                # The key code of the character where the US layout has it (some applications look at it), else A's:
                code, shift = self._CHARS.get(ch, (0, False))
                self._tap(code, shift, text=ch)
            time.sleep(delay)
