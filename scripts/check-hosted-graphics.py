"""Compare explicit dashboard and plain launches of the disposable CI build."""
import argparse
import ctypes
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import time

CORE_GRAPHICS = "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
CORE_FOUNDATION = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"


def native_status(graphics, foundation):
    session = graphics.CGSessionCopyCurrentDictionary
    session.argtypes, session.restype = [], ctypes.c_void_p
    main_display = graphics.CGMainDisplayID
    main_display.argtypes, main_display.restype = [], ctypes.c_uint32
    active = graphics.CGDisplayIsActive
    active.argtypes, active.restype = [ctypes.c_uint32], ctypes.c_uint32
    windows = graphics.CGWindowListCopyWindowInfo
    windows.argtypes, windows.restype = [ctypes.c_uint32, ctypes.c_uint32], ctypes.c_void_p
    release = foundation.CFRelease
    release.argtypes, release.restype = [ctypes.c_void_p], None

    token = session()
    if not token:
        return "no Quartz session"
    release(token)
    display = main_display()
    if not display or not active(display):
        return "no active display"
    # On-screen windows and the null reference window. Don't read or log
    # any window information. This only tests for an available response.
    token = windows(1, 0)
    if not token:
        return "no window server response"
    release(token)
    return "available"


def is_hosted(env, system):
    return (system == "Darwin" and env.get("GITHUB_ACTIONS") == "true"
            and env.get("RUNNER_ENVIRONMENT") == "github-hosted")


def hosted_status(env, system, load=ctypes.CDLL):
    if not is_hosted(env, system):
        return "not a hosted macOS job"
    return native_status(load(CORE_GRAPHICS), load(CORE_FOUNDATION))


def bind(library, name, args, result):
    function = getattr(library, name)
    function.argtypes, function.restype = args, result
    return function


class Rect(ctypes.Structure):
    _fields_ = [(name, ctypes.c_double) for name in ("x", "y", "width", "height")]


def dashboard_observer(graphics, foundation):
    ptr, idx = ctypes.c_void_p, ctypes.c_ssize_t
    copy = bind(graphics, "CGWindowListCopyWindowInfo", [ctypes.c_uint32, ctypes.c_uint32], ptr)
    count = bind(foundation, "CFArrayGetCount", [ptr], idx)
    row_at = bind(foundation, "CFArrayGetValueAtIndex", [ptr, idx], ptr)
    value = bind(foundation, "CFDictionaryGetValue", [ptr, ptr], ptr)
    number = bind(foundation, "CFNumberGetValue", [ptr, idx, ptr], ctypes.c_ubyte)
    rect = bind(graphics, "CGRectMakeWithDictionaryRepresentation", [ptr, ctypes.POINTER(Rect)], ctypes.c_bool)
    release = bind(foundation, "CFRelease", [ptr], None)
    owner_key, layer_key, bounds_key = (
        ptr.in_dll(graphics, "kCGWindow" + key).value
        for key in ("OwnerPID", "Layer", "Bounds")
    )

    def integer(row, key):
        source = value(row, key)
        result = ctypes.c_int32()
        return result.value if source and number(source, 3, ctypes.byref(result)) else None  # kCFNumberSInt32Type

    def has_dashboard(pid):
        rows = copy(1 | 16, 0)  # On-screen only, excluding desktop elements.
        if not rows:
            return None  # Unavailable observation is not proof of an empty desktop.
        try:
            for index in range(count(rows)):
                row = row_at(rows, index)
                if not row or integer(row, owner_key) != pid or integer(row, layer_key) != 0:
                    continue
                bounds = value(row, bounds_key)
                size = Rect()
                if bounds and rect(bounds, ctypes.byref(size)) and size.width >= 300 and size.height >= 150:
                    return True
            return False
        finally:
            release(rows)

    return has_dashboard


def scratch_executable(bundle, runner_temp):
    root, app = Path(runner_temp).resolve(strict=True), Path(bundle).resolve(strict=True)
    if not runner_temp or not root.is_dir() or app.name != "Notch-Pilot.app" or not app.is_relative_to(root):
        raise ValueError("the app must be the job-owned bundle inside RUNNER_TEMP")
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    if (info.get("CFBundleIdentifier"), info.get("CFBundleExecutable")) != ("com.michkffm.notchpilot", "Notch-Pilot"):
        raise ValueError("unexpected bundle identity")
    executable = app / "Contents/MacOS/Notch-Pilot"
    if executable.resolve(strict=True) != executable or not executable.is_file() or not os.access(executable, os.X_OK):
        raise ValueError("invalid test executable")
    return executable


def observe_launch(executable, has_normal_window, *, plain=False,
                   popen=subprocess.Popen, now=time.monotonic, sleep=time.sleep):
    args = [str(executable)] if plain else [str(executable), "--dashboard"]
    process = popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        until = now() + (4 if plain else 12)
        while True:
            if process.poll() is not None:
                return "app exited during plain launch" if plain else "app exited before showing a dashboard"
            observed = has_normal_window(process.pid)
            if observed is None:
                return "normal window observation became unavailable"
            if observed:
                return ("plain launch unexpectedly showed a large normal window" if plain
                        else "on-screen dashboard window observed")
            if now() >= until:
                return ("plain launch stayed alive without a large normal window" if plain
                        else "app ran but its dashboard window was not observed")
            sleep(0.20)
    finally:
        if process.poll() is None:
            process.terminate()
        try:
            process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=3)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dashboard", type=Path, help="job-owned temporary application bundle")
    args = parser.parse_args()
    env = os.environ
    if not is_hosted(env, platform.system()):
        print("Hosted macOS graphics: not a hosted macOS job")
        print("No app launched; dashboard acceptance not tested.")
        return 0
    graphics, foundation = ctypes.CDLL(CORE_GRAPHICS), ctypes.CDLL(CORE_FOUNDATION)
    status = native_status(graphics, foundation)
    print("Hosted macOS graphics: " + status)
    if not args.dashboard or status != "available":
        print("No app launched; dashboard acceptance not tested.")
        return 0
    executable = scratch_executable(args.dashboard, env.get("RUNNER_TEMP", ""))
    window = dashboard_observer(graphics, foundation)
    outcome = observe_launch(executable, window)
    print("Hosted dashboard: " + outcome)
    print("The CI test process has exited.")
    if outcome != "on-screen dashboard window observed":
        return 1
    # The explicit launch above is the positive control for window detection.
    plain = observe_launch(executable, window, plain=True)
    print("Hosted plain launch: " + plain)
    print("The CI test process has exited.")
    return 0 if plain == "plain launch stayed alive without a large normal window" else 1


if __name__ == "__main__":
    raise SystemExit(main())
