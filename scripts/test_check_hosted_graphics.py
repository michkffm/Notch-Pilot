"""Exercise the hosted-only guard and fail-closed Quartz availability states."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import Mock

spec = importlib.util.spec_from_file_location(
    "hosted_graphics", Path(__file__).with_name("check-hosted-graphics.py")
)
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)

HOSTED = {"GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "github-hosted"}


class HostedGraphicsTests(unittest.TestCase):
    def test_only_hosted_macos_can_load_native_frameworks(self):
        for env, system in [({}, "Darwin"), (HOSTED, "Linux"), ({**HOSTED, "RUNNER_ENVIRONMENT": "self-hosted"}, "Darwin")]:
            load = Mock(side_effect=AssertionError("must not load a framework"))
            self.assertEqual(probe.hosted_status(env, system, load), "not a hosted macOS job")
            load.assert_not_called()

    def test_releases_owned_results_without_inspecting_them(self):
        for session, display, active, windows, status, releases in [
            (0, 3, 1, 2, "no Quartz session", []),
            (1, 0, 1, 2, "no active display", [1]),
            (1, 3, 0, 2, "no active display", [1]),
            (1, 3, 1, 0, "no window server response", [1]),
            (1, 3, 1, 2, "available", [1, 2]),
        ]:
            with self.subTest(status=status):
                graphics, foundation = Mock(), Mock()
                graphics.CGSessionCopyCurrentDictionary.return_value = session
                graphics.CGMainDisplayID.return_value = display
                graphics.CGDisplayIsActive.return_value = active
                graphics.CGWindowListCopyWindowInfo.return_value = windows
                load = Mock(side_effect=[graphics, foundation])
                self.assertEqual(probe.hosted_status(HOSTED, "Darwin", load), status)
                self.assertEqual([call.args[0] for call in foundation.CFRelease.call_args_list], releases)
                if session and display and active:
                    graphics.CGWindowListCopyWindowInfo.assert_called_once_with(1, 0)
                else:
                    graphics.CGWindowListCopyWindowInfo.assert_not_called()

    def test_only_the_expected_job_owned_executable_is_accepted(self):
        import plistlib
        from tempfile import TemporaryDirectory
        with TemporaryDirectory() as work, TemporaryDirectory() as other:
            app = Path(work) / "Notch-Pilot.app"
            contents = app / "Contents"
            (contents / "MacOS").mkdir(parents=True)
            executable = contents / "MacOS/Notch-Pilot"
            executable.touch(mode=0o700)
            info = contents / "Info.plist"
            info.write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "com.michkffm.notchpilot",
                "CFBundleExecutable": "Notch-Pilot",
            }))
            self.assertEqual(probe.scratch_executable(app, work), executable.resolve())
            with self.assertRaisesRegex(ValueError, "RUNNER_TEMP"):
                probe.scratch_executable(app, other)
            info.write_bytes(plistlib.dumps({"CFBundleIdentifier": "wrong.app"}))
            with self.assertRaisesRegex(ValueError, "identity"):
                probe.scratch_executable(app, work)

    def test_launch_observes_only_its_child_and_reaps_on_each_outcome(self):
        from subprocess import TimeoutExpired
        for visible, exits, wait_times_out, message in [
            (True, False, False, "on-screen dashboard window observed"),
            (False, True, False, "app exited before showing a dashboard"),
            (False, False, True, "app ran but its dashboard window was not observed"),
        ]:
            with self.subTest(message=message):
                process = Mock(pid=1234)
                process.poll.return_value = 2 if exits else None
                if wait_times_out:
                    process.wait.side_effect = [TimeoutExpired("fixture", 3), -9]
                launch, window = Mock(return_value=process), Mock(return_value=visible)
                clock = 0.0

                def sleep(seconds):
                    nonlocal clock
                    clock += seconds

                result = probe.observe_launch("/fixture", window, popen=launch, now=lambda: clock, sleep=sleep)
                self.assertEqual(result, message)
                self.assertEqual(launch.call_args.args[0], ["/fixture", "--dashboard"])
                self.assertTrue(all(call.args == (1234,) for call in window.call_args_list))
                self.assertEqual(process.terminate.call_count, 0 if exits else 1)
                self.assertEqual(process.kill.call_count, int(wait_times_out))
                self.assertEqual(process.wait.call_count, 2 if wait_times_out else 1)
                self.assertLess(clock, 13)

    def test_native_window_match_ignores_other_processes_menus_and_small_windows(self):
        from ctypes import c_int32
        from types import SimpleNamespace
        from unittest.mock import patch
        graphics, foundation = Mock(), Mock()
        graphics.CGWindowListCopyWindowInfo.return_value = 10
        foundation.CFArrayGetCount.return_value = 4
        foundation.CFArrayGetValueAtIndex.side_effect = [11, 12, 13, 14]
        foundation.CFDictionaryGetValue.side_effect = lambda row, key: row * 10 + key
        values = {111: 99, 121: 1234, 122: 24, 131: 1234, 132: 0, 141: 1234, 142: 0}

        def number(source, kind, output):
            self.assertEqual(kind, 3)
            self.assertIsInstance(output._obj, c_int32)
            output._obj.value = values[source]
            return True

        def rect(source, output):
            output._obj.width = 75 if source == 133 else 364
            output._obj.height = 200
            return True

        foundation.CFNumberGetValue.side_effect = number
        graphics.CGRectMakeWithDictionaryRepresentation.side_effect = rect
        with patch.object(probe.ctypes.c_void_p, "in_dll", side_effect=[
            SimpleNamespace(value=key) for key in (1, 2, 3)
        ]):
            self.assertTrue(probe.dashboard_observer(graphics, foundation)(1234))
        foundation.CFRelease.assert_called_once_with(10)
        graphics.CGWindowListCopyWindowInfo.assert_called_once_with(17, 0)
        self.assertEqual([call.args[0] for call in graphics.CGRectMakeWithDictionaryRepresentation.call_args_list], [133, 143])

    def test_plain_launch_stays_alive_without_opening_a_large_window(self):
        for exits, appears, expected in [
            (False, False, "plain launch stayed alive without a large normal window"),
            (True, False, "app exited during plain launch"),
            (False, True, "plain launch unexpectedly showed a large normal window"),
            (False, None, "normal window observation became unavailable"),
        ]:
            with self.subTest(expected=expected):
                process = Mock(pid=1234)
                process.poll.return_value = 1 if exits else None
                launch = Mock(return_value=process)
                clock = 0.0

                def sleep(seconds):
                    nonlocal clock
                    clock += seconds

                def window(pid):
                    self.assertEqual(pid, 1234)
                    return False if clock < 3 else appears

                result = probe.observe_launch("/fixture", window, plain=True, popen=launch,
                                              now=lambda: clock, sleep=sleep)
                self.assertEqual(result, expected)
                self.assertEqual(launch.call_args.args[0], ["/fixture"])
                self.assertEqual(process.terminate.call_count, 0 if exits else 1)
                process.wait.assert_called_once_with(timeout=3)
                if result == "plain launch stayed alive without a large normal window":
                    self.assertGreaterEqual(clock, 4)
