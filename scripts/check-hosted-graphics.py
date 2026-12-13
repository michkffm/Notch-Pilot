"""Read-only preflight for a future dashboard smoke check on hosted macOS."""
import ctypes
import os
import platform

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


def hosted_status(env, system, load=ctypes.CDLL):
    if (system != "Darwin" or env.get("GITHUB_ACTIONS") != "true"
            or env.get("RUNNER_ENVIRONMENT") != "github-hosted"):
        return "not a hosted macOS job"
    return native_status(load(CORE_GRAPHICS), load(CORE_FOUNDATION))


if __name__ == "__main__":
    print("Hosted macOS graphics: " + hosted_status(os.environ, platform.system()))
    print("No app launched; dashboard acceptance not tested.")
