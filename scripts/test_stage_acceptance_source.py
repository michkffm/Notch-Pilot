"""Tests for preparing only the reviewed Git revision for a local Mac test."""
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest
import unicodedata


SCRIPT = Path(__file__).with_name("stage-acceptance-source.sh")


class StageAcceptanceSourceTests(unittest.TestCase):
    def setUp(self):
        scope = tempfile.TemporaryDirectory(prefix="notch source tests ")
        self.addCleanup(scope.cleanup)
        self.root = Path(scope.name) / "Notch-Pilot checkout"
        self.root.mkdir()
        self.destination = Path(scope.name) / "Output with spaces"
        self.destination.mkdir()
        self.run_git("init", "--quiet")
        (self.root / "scripts").mkdir()
        (self.root / "NotchPilot.xcodeproj").mkdir()
        (self.root / "NotchPilot.xcodeproj/project.pbxproj").write_text("exact project\n")
        build = self.root / "scripts/build-local-app.sh"
        build.write_text("#!/bin/bash\nexit 99\n")
        build.chmod(0o755)
        self.source = self.root / "Prüfung #1 %.swift"
        self.source.write_bytes(b"reviewed code\n")
        self.run_git("add", ".")
        self.run_git("commit", "--quiet", "-m", "Reviewed fixture")
        self.revision = self.run_git("rev-parse", "HEAD").strip()
        self.stager = self.root / "scripts/stage-acceptance-source.sh"
        shutil.copyfile(SCRIPT, self.stager)

    def run_git(self, *args):
        return subprocess.check_output(
            ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
             "-c", f"core.hooksPath={os.devnull}", "-c", "commit.gpgSign=false", *args],
            cwd=self.root, text=True,
        )

    def stage(self, revision, destination=None):
        output = destination if destination is not None else self.destination
        return subprocess.run(
            ["bash", self.stager, revision, output], cwd=self.destination,
            capture_output=True, text=True,
        )

    def test_exact_older_commit_excludes_staged_and_untracked_changes(self):
        self.source.write_bytes(b"newer committed code\n")
        self.run_git("add", self.source.name)
        self.run_git("commit", "--quiet", "-m", "Different HEAD")
        self.source.write_bytes(b"staged alternate code\n")
        self.run_git("add", self.source.name)
        self.source.write_bytes(b"working-copy alternate code\n")
        (self.root / "local-only.txt").write_text("not committed")
        before = self.run_git("status", "--porcelain")
        result = self.stage(self.revision)
        self.assertEqual(result.returncode, 0, result.stderr)
        output = Path(result.stdout.strip())
        self.assertEqual(output.parent, self.destination.resolve())
        self.assertEqual(stat.S_IMODE(output.stat().st_mode), 0o700)
        files = {unicodedata.normalize("NFC", path.relative_to(output).as_posix())
                 for path in output.rglob("*") if path.is_file()}
        self.assertEqual(files, {self.source.name, "scripts/build-local-app.sh",
                                "NotchPilot.xcodeproj/project.pbxproj"})
        # The same bytes must survive decomposed Unicode filenames on macOS.
        exported = next(path for path in output.iterdir() if path.suffix == ".swift")
        self.assertEqual(exported.read_bytes(), b"reviewed code\n")
        self.assertEqual(self.source.read_bytes(), b"working-copy alternate code\n")
        self.assertEqual(self.run_git("status", "--porcelain"), before)

    def test_already_existing_contents_are_preserved(self):
        keep = self.destination / "existing data"
        keep.write_bytes(b"leave alone")
        a, b = self.stage(self.revision), self.stage(self.revision)
        self.assertEqual((a.returncode, b.returncode), (0, 0), (a.stderr, b.stderr))
        self.assertNotEqual(a.stdout, b.stdout)
        self.assertEqual(keep.read_bytes(), b"leave alone")

    def test_invalid_non_commit_and_unknown_revisions_do_not_create_output(self):
        tree = self.run_git("rev-parse", "HEAD^{tree}").strip()
        for revision in ("main", self.revision[:12], "-" + self.revision, tree, "0" * 40):
            with self.subTest(revision=revision):
                result = self.stage(revision)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, "")
                self.assertEqual(list(self.destination.iterdir()), [])

    def test_output_must_be_an_existing_directory_outside_checkout(self):
        existing = self.root / "local data"
        existing.mkdir()
        for destination in (existing, self.destination / "missing"):
            with self.subTest(destination=destination):
                self.assertNotEqual(self.stage(self.revision, destination).returncode, 0)
                self.assertFalse(any(destination.glob("Notch-Pilot-source.*")))

    def test_incomplete_project_removes_only_its_own_staging_folder(self):
        self.run_git("rm", "NotchPilot.xcodeproj/project.pbxproj")
        self.run_git("commit", "--quiet", "-m", "Incomplete source")
        revision = self.run_git("rev-parse", "HEAD").strip()
        keep = self.destination / "existing"
        keep.mkdir()
        result = self.stage(revision)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertEqual(list(self.destination.iterdir()), [keep])

    def test_local_export_rules_cannot_silently_change_the_reviewed_tree(self):
        addendum = self.root / "file-to-export.txt"
        addendum.write_text("reviewed and required")
        self.run_git("add", addendum.name)
        self.run_git("commit", "--quiet", "-m", "Required source file")
        revision = self.run_git("rev-parse", "HEAD").strip()
        (self.root / ".git/info/attributes").write_text("file-to-export.txt export-ignore\n")
        result = self.stage(revision)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("does not match the reviewed Git tree", result.stderr)
        self.assertEqual(list(self.destination.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
