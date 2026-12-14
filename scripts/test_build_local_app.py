"""Check the real local build helper's command and cleanup without running Xcode."""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("build-local-app.sh").resolve()


class LocalBuildAppTests(unittest.TestCase):
    def setUp(self):
        scope = tempfile.TemporaryDirectory(prefix="Notch build helper ")
        self.addCleanup(scope.cleanup)
        self.root = Path(scope.name)
        self.bin = self.root / "tools"
        self.tmp = self.root / "temp with spaces"
        self.output = self.root / "output with spaces"
        for path in (self.bin, self.tmp, self.output):
            path.mkdir()
        (self.tmp / "unrelated").write_text("keep temp")
        (self.output / "unrelated").write_text("keep output")
        self.log = self.root / "xcode arguments.json"
        self.env = {
            **os.environ,
            "PATH": f"{self.bin}{os.pathsep}{os.environ['PATH']}",
            "TMPDIR": str(self.tmp),
            "NOTCH_FIXTURE_LOG": str(self.log),
            "NOTCH_FIXTURE_INTERRUPT": "",
            "SWIFTPM_MODULECACHE_OVERRIDE": str(self.root / "do not use"),
        }
        self.write_tool("uname", '#!/bin/bash\ncase "$1" in -s) echo Darwin;; -m) echo arm64;; *) exit 2;; esac\n')
        self.write_tool("xcodebuild", f"""#!/bin/bash
exec "{sys.executable}" - "$@" <<'PYTHON'
import json
import os
from pathlib import Path
import sys

args = sys.argv[1:]
if args == ["-version"]:
    sys.exit(0)
paths = {{flag: args[args.index(flag) + 1] for flag in (
    "-derivedDataPath", "-resultBundlePath", "-clonedSourcePackagesDirPath", "-packageCachePath"
)}}
paths["manifest"] = os.environ["SWIFTPM_MODULECACHE_OVERRIDE"]
for name, path in paths.items():
    folder = Path(path)
    folder.mkdir(exist_ok=True)
    (folder / "test-generated-file").write_text(name)
Path(os.environ["NOTCH_FIXTURE_LOG"]).write_text(json.dumps({{"args": args, "paths": paths}}))
if interruption := os.environ.get("NOTCH_FIXTURE_INTERRUPT"):
    # The helper is the leader of this test's new session and process group.
    assert os.getpgrp() == os.getppid()
    os.killpg(os.getpgrp(), int(interruption))
sys.exit(73)
PYTHON
""")

    def write_tool(self, name, content):
        path = self.bin / name
        path.write_text(content)
        path.chmod(0o700)

    def test_failed_xcode_build_cleans_all_package_paths_without_touching_unrelated_files(self):
        result = subprocess.run(
            ["bash", SCRIPT, "--dmg", self.output], env=self.env, cwd=self.root,
            capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(result.returncode, 73, result.stderr)
        self.assertIn("No test app was prepared", result.stderr)
        self.assertEqual(result.stdout, "")
        request = json.loads(self.log.read_text())
        self.assertIn("CODE_SIGNING_ALLOWED=NO", request["args"])
        self.assertEqual(request["args"][-1], "build")
        paths = {key: Path(path).resolve() for key, path in request["paths"].items()}
        self.assertEqual(len(set(paths.values())), 5)
        parents = {path.parent for path in paths.values()}
        self.assertEqual(len(parents), 1)
        scratch = parents.pop()
        self.assertEqual(scratch.parent, self.tmp.resolve())
        self.assertTrue(scratch.name.startswith("notch-pilot-local."))
        self.assertFalse(scratch.exists())
        self.assertFalse((self.root / "do not use").exists())
        self.assertEqual({entry.name: entry.read_text() for entry in self.tmp.iterdir()},
                         {"unrelated": "keep temp"})
        self.assertEqual({entry.name: entry.read_text() for entry in self.output.iterdir()},
                         {"unrelated": "keep output"})

    def test_interrupted_build_cleans_workspace_without_touching_unrelated_files(self):
        for interruption in (signal.SIGINT, signal.SIGTERM):
            with self.subTest(interruption=interruption):
                result = subprocess.run(
                    ["bash", SCRIPT, "--dmg", self.output],
                    env={**self.env, "NOTCH_FIXTURE_INTERRUPT": str(int(interruption))},
                    cwd=self.root, capture_output=True, text=True, timeout=15, start_new_session=True,
                )
                request = json.loads(self.log.read_text())
                self.assertIn("manifest", request["paths"])
                self.assertEqual(list(self.tmp.iterdir()), [self.tmp / "unrelated"])
                self.assertEqual((self.tmp / "unrelated").read_text(), "keep temp")
                self.assertEqual(list(self.output.iterdir()), [self.output / "unrelated"])
                self.assertEqual((self.output / "unrelated").read_text(), "keep output")
                self.assertIn(result.returncode, (-int(interruption), 128 + int(interruption)), result.stderr)
                self.assertEqual(result.stdout, "")


if __name__ == "__main__":
    unittest.main()
