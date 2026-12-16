"""Exercise both real helper scripts with simulated macOS build and image tools."""
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parent
TOOLS = r'''
import json, os, shutil, signal, sys
from pathlib import Path

tool = Path(sys.argv[0]).name
args = sys.argv[1:]
root = Path(os.environ["NOTCH_DMG_FIXTURE"])
state_path = root / "disk-state"
state = json.loads(state_path.read_text()) if state_path.exists() else {}
case = os.environ["NOTCH_DMG_CASE"]

def save():
    state_path.write_text(json.dumps(state))

def prepare_publish_target(target):
    if case == "destination-file-arrives":
        target.write_text("existing output")
    elif case == "destination-directory-arrives":
        target.mkdir()
        (target / "unrelated").write_text("keep")
    elif case == "destination-symlink-arrives":
        target.symlink_to(root / "unrelated target", target_is_directory=True)
    elif case == "destination-dangling-symlink-arrives":
        target.symlink_to(root / "missing target")

if tool == "uname":
    print({"-s": "Darwin", "-m": "arm64"}[args[0]])
elif tool == "PlistBuddy":
    print("com.michkffm.notchpilot")
elif tool == "codesign":
    pass
elif tool == "sw_vers":
    print(os.environ["NOTCH_DMG_VERSION"])
elif tool == "ditto":
    shutil.copytree(*args, dirs_exist_ok=True, symlinks=True)
elif tool == "xcodebuild":
    if args != ["-version"]:
        derived = Path(args[args.index("-derivedDataPath") + 1])
        shutil.copytree(root / "Notch-Pilot.app",
                        derived / "Build/Products/Release/Notch-Pilot.app")
elif tool == "ln":
    if args[0] == "-s":
        os.symlink(*args[1:])
    else:
        assert args[:2] == ["-h", "--"], args
        src, dest = map(Path, args[2:])
        prepare_publish_target(dest)
        # BSD ln uses the source basename when the destination is a directory.
        os.link(src, dest / src.name if dest.is_dir() else dest)
elif tool == "perl":
    prepare_publish_target(Path(args[-1]))
    os.execv("/usr/bin/perl", ["/usr/bin/perl", *args])
elif tool == "stat":
    assert args[:2] == ["-f", "%d"], args
    if case == "mount-state-unavailable":
        sys.exit(70)
    print(7 if args[-1] == state.get("mounted") else 5)
elif tool == "diskutil" or (tool == "hdiutil" and args[0] == "create"):
    assert "UDZO" in args
    state.update(stage=args[-2] if tool == "diskutil" else args[args.index("-srcfolder") + 1],
                 creator=tool, detach_attempts=0)
    save()
    Path(args[-1]).write_bytes(b"fixture-only disk image")
elif tool == "hdiutil" and args[0] == "verify":
    assert Path(args[-1]).is_file()
elif tool == "hdiutil" and args[0] == "attach":
    assert "-readonly" in args and "-nobrowse" in args
    if case == "attach-fails-before-mount":
        sys.exit(71)
    mount = args[args.index("-mountpoint") + 1]
    shutil.copytree(state["stage"], mount, dirs_exist_ok=True, symlinks=True)
    state["mounted"] = mount
    save()
    if case in {"interrupt", "terminate", "interrupt-cannot-detach"}:
        os.kill(os.getppid(), signal.SIGTERM if case == "terminate" else signal.SIGINT)
    elif case in {"attach-fails-after-mount", "mount-state-unavailable"}:
        sys.exit(71)
elif tool == "hdiutil" and args[0] == "detach":
    state["detach_attempts"] += 1
    save()
    assert args == ["detach", state.get("mounted")], args
    if case in {"interrupt-cannot-detach", "detach-fails"}:
        sys.exit(75)
    mount = Path(state.pop("mounted"))
    shutil.rmtree(mount / "Notch-Pilot.app")
    (mount / "Applications").unlink()
    save()
else:
    sys.exit(f"Unexpected tool call: {tool} {args}")
'''


class TestPackageCleanup(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="Notch DMG fixture ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.output = self.root / "test output"
        self.output.mkdir()
        (self.output / "unrelated").write_text("keep")
        self.scripts = self.root / "scripts"
        self.scripts.mkdir()
        tools = self.root / "fake tools"
        tools.mkdir()
        for name in ("uname", "PlistBuddy", "codesign", "sw_vers", "ditto", "stat",
                     "hdiutil", "diskutil", "xcodebuild", "ln", "perl"):
            tool = tools / name
            tool.write_text(f"#!{sys.executable}\n" + TOOLS)
            tool.chmod(0o700)
        # Substitute only the absolute macOS tool paths in the two scripts.
        # The bash branches, traps and real operations on temporary files are unchanged.
        absolute = re.compile(r"/usr/(?:bin/|sbin/|libexec/)(PlistBuddy|codesign|sw_vers|ditto|stat|hdiutil|diskutil|perl)\b")
        for path in ("package-test-dmg.sh", "build-local-app.sh"):
            code = (SCRIPTS / path).read_text()
            (self.scripts / path).write_text(absolute.sub(lambda m: f'"{tools / m[1]}"', code))
        self.app = self.root / "Notch-Pilot.app"
        executable = self.app / "Contents/MacOS/Notch-Pilot"
        executable.parent.mkdir(parents=True)
        executable.write_text("synthetic")
        executable.chmod(0o700)
        resources = self.app / "Contents/Resources"
        (resources / "Metadata.appintents").mkdir(parents=True)
        (resources / "ZIPFoundation-LICENSE.txt").write_text("synthetic license")
        project_resources = self.root / "Sources/NotchPilot/Resources"
        project_resources.mkdir(parents=True)
        (project_resources / "ZIPFoundation-LICENSE.txt").write_text("synthetic license")
        self.tmp = self.root / "build scratch"
        self.tmp.mkdir()
        self.target = self.output / "Test.dmg"
        self.env = {**os.environ, "PATH": f"{tools}{os.pathsep}{os.environ['PATH']}",
                    "NOTCH_DMG_FIXTURE": str(self.root), "TMPDIR": str(self.tmp)}

    def run_helper(self, case, *, build=False, hosted=False, version="26.2", target=None):
        script = "build-local-app.sh" if build else "package-test-dmg.sh"
        args = ["--dmg", self.output] if build else [self.app, target if target is not None else self.target]
        command = ["bash", self.scripts / script, *args]
        if hosted:
            workflow = (SCRIPTS.parent / ".github/workflows/macos-checks.yml").read_text()
            step = workflow.split("      - name: Test the local build and DMG without Developer ID\n", 1)[1]
            run = step.split("        run: |\n", 1)[1]
            # Run the real hosted cleanup and build call; later checks need macOS.
            prologue = run.split("\n          set -- ", 1)[0]
            assert 'bash scripts/build-local-app.sh --dmg "$output"' in prologue
            command = ["bash", "-c", prologue]
        result = subprocess.run(command, cwd=self.root,
                                env={**self.env, "NOTCH_DMG_CASE": case, "NOTCH_DMG_VERSION": version,
                                     "RUNNER_TEMP": str(self.output)},
                                capture_output=True, text=True, timeout=15, start_new_session=True)
        self.assertEqual((self.output / "unrelated").read_text(), "keep")
        state = self.root / "disk-state"
        return result, json.loads(state.read_text()) if state.exists() else {}

    def test_output_inside_signed_app_is_rejected_without_writing(self):
        contents = self.app / "Contents"
        alias = self.root / "alias to app contents"
        alias.symlink_to(contents, target_is_directory=True)
        for directory in (self.app, contents, alias):
            with self.subTest(directory=directory):
                result, state = self.run_helper("success", target=directory / "Test.dmg")
                self.assertEqual(result.returncode, 73, result.stderr[-400:])
                self.assertIn("outside the app bundle", result.stderr)
                self.assertEqual(result.stdout, "")
                self.assertEqual(state, {})
                self.assertEqual(sorted(p.name for p in self.app.iterdir()), ["Contents"])
                self.assertEqual(sorted(p.name for p in contents.iterdir()), ["MacOS", "Resources"])

    def test_regular_mount_verifies_detaches_and_publishes_only_requested_file(self):
        for version, tool in (("26.2", "diskutil"), ("15.7", "hdiutil")):
            with self.subTest(version=version):
                result, state = self.run_helper("success", version=version)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(state["creator"], tool)
                self.assertEqual(state["detach_attempts"], 1)
                self.assertNotIn("mounted", state)
                self.assertEqual(sorted(p.name for p in self.output.iterdir()), ["Test.dmg", "unrelated"])
                self.target.unlink()

    def test_output_created_during_publication_is_left_untouched(self):
        for kind in ("file", "directory"):
            with self.subTest(kind=kind):
                target = self.output / f"concurrent {kind}.dmg"
                result, state = self.run_helper(f"destination-{kind}-arrives", target=target)
                self.assertEqual(state["detach_attempts"], 1)
                self.assertNotIn("mounted", state)
                if kind == "file":
                    self.assertEqual(target.read_text(), "existing output")
                else:
                    self.assertEqual([p.name for p in target.iterdir()], ["unrelated"])
                    self.assertEqual((target / "unrelated").read_text(), "keep")
                self.assertEqual(result.returncode, 73, result.stderr)
                self.assertNotIn("Verified local test image", result.stdout)

    def test_symbolic_link_created_during_publication_is_not_followed(self):
        other = self.root / "unrelated target"
        other.mkdir()
        (other / "unrelated").write_text("keep")
        missing = self.root / "missing target"
        for kind, destination in (("symlink", other), ("dangling-symlink", missing)):
            with self.subTest(kind=kind):
                target = self.output / f"concurrent {kind}.dmg"
                result, state = self.run_helper(f"destination-{kind}-arrives", target=target)
                self.assertEqual(result.returncode, 73, result.stderr)
                self.assertTrue(target.is_symlink())
                self.assertEqual(target.readlink(), destination)
                self.assertFalse(missing.exists())
                self.assertEqual([p.name for p in other.iterdir()], ["unrelated"])
                self.assertEqual(state["detach_attempts"], 1)
                self.assertEqual(sorted(p.name for p in self.output.iterdir() if p != target),
                                 ["unrelated"])
                target.unlink()

    def test_mount_is_detached_on_interrupt_or_failed_attach_after_mount(self):
        for case, status in (("interrupt", 130), ("terminate", 143), ("attach-fails-after-mount", 71)):
            with self.subTest(case=case):
                result, state = self.run_helper(case)
                self.assertEqual(result.returncode, status, result.stderr)
                self.assertEqual(state["detach_attempts"], 1)
                self.assertNotIn("mounted", state)
                self.assertEqual(list(self.output.iterdir()), [self.output / "unrelated"])

    def test_failed_attach_without_mount_does_not_try_to_detach(self):
        result, state = self.run_helper("attach-fails-before-mount")
        self.assertEqual(result.returncode, 71, result.stderr)
        self.assertEqual(state["detach_attempts"], 0)
        self.assertEqual(list(self.output.iterdir()), [self.output / "unrelated"])

    def test_build_preserves_mounted_directory_if_detach_fails(self):
        result, state = self.run_helper("detach-fails", build=True)
        self.assertEqual(result.returncode, 74, result.stderr)
        self.assertGreaterEqual(state["detach_attempts"], 1)
        mount = Path(state["mounted"])
        self.assertTrue((mount / "Notch-Pilot.app/Contents/MacOS/Notch-Pilot").is_file())
        self.assertIn(str(mount), result.stderr)
        self.assertFalse(list(self.output.rglob("Notch-Pilot-test.dmg")))
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_hosted_cleanup_preserves_output_if_detach_fails(self):
        result, state = self.run_helper("detach-fails", hosted=True)
        self.assertEqual(result.returncode, 74, result.stderr)
        mount = Path(state["mounted"])
        self.assertTrue((mount / "Notch-Pilot.app/Contents/MacOS/Notch-Pilot").is_file())
        self.assertIn("Leaving hosted test output", result.stderr)
        self.assertFalse(list(self.output.rglob("Notch-Pilot-test.dmg")))
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_hosted_cleanup_removes_output_after_success(self):
        result, state = self.run_helper("success", hosted=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("mounted", state)
        self.assertEqual(list(self.output.iterdir()), [self.output / "unrelated"])
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_unsafe_mount_state_keeps_the_image_without_publishing_it(self):
        for case, status in (("interrupt-cannot-detach", "Unable to detach"),
                             ("mount-state-unavailable", "Unable to confirm")):
            with self.subTest(case=case):
                result, state = self.run_helper(case)
                self.assertEqual(result.returncode, 74, result.stderr)
                self.assertIn(status, result.stderr)
                mount = Path(state["mounted"])
                self.assertTrue((mount / "Applications").is_symlink())
                self.assertFalse(self.target.exists())
