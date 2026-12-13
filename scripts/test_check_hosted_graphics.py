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
