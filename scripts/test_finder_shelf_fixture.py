"""Portable file-system tests for the disposable Finder QA fixture."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import unicodedata


SCRIPT = Path(__file__).with_name("finder-shelf-fixture.py")
NAME = "Prüfung #1 %.txt"


class FinderShelfFixtureTests(unittest.TestCase):
    def setUp(self):
        parent = tempfile.TemporaryDirectory(prefix="shelf tests ")
        self.addCleanup(parent.cleanup)
        result = self.run_cli("create", "--parent", parent.name)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.root = Path(result.stdout.strip())
        self.one = self.root / "one" / NAME
        self.two = self.root / "two" / NAME
        self.target = self.root / "destination" / NAME

    def run_cli(self, *args):
        return subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True)

    def verify(self, expected):
        return self.run_cli("verify", self.root, "--expect", expected)

    def test_create_and_verify_empty_destination(self):
        self.assertEqual(self.root.stat().st_mode & 0o777, 0o700)
        self.assertNotEqual(self.one.read_bytes(), self.two.read_bytes())
        self.assertEqual(self.verify("none").returncode, 0)
        self.assertEqual(list((self.root / "destination").iterdir()), [])

    def test_valid_copy_preserves_both_originals(self):
        for expected, source in (("one", self.one), ("two", self.two)):
            self.target.write_bytes(source.read_bytes())
            self.assertEqual(self.verify(expected).returncode, 0)
            self.assertEqual(self.verify(expected).returncode, 0)
            self.assertEqual(source.read_bytes(), self.target.read_bytes())
        self.assertNotEqual(self.one.read_bytes(), self.two.read_bytes())

    def test_wrong_source_and_unexpected_copy_fail_without_writes(self):
        contents = self.two.read_bytes()
        self.target.write_bytes(contents)
        for expected in ("one", "none"):
            failure = self.verify(expected)
            self.assertEqual(failure.returncode, 1)
            self.assertIn("FAIL:", failure.stderr)
        self.assertEqual(self.target.read_bytes(), contents)

    def test_moved_or_modified_original_fails(self):
        self.target.write_bytes(self.one.read_bytes())
        self.one.unlink()
        self.assertEqual(self.verify("one").returncode, 1)
        self.one.write_bytes(b"changed")
        self.assertEqual(self.verify("one").returncode, 1)

    def test_second_copy_or_nonempty_folder_fails(self):
        self.target.write_bytes(self.one.read_bytes())
        extra = self.target.parent / "Prüfung #1 % 2.txt"
        extra.write_bytes(self.one.read_bytes())
        self.assertEqual(self.verify("one").returncode, 1)
        extra.unlink()
        (self.root / "empty-folder" / "unexpected.txt").touch()
        self.assertEqual(self.verify("one").returncode, 1)

    def test_nfd_names_and_finder_view_metadata(self):
        for folder in ("one", "two", "empty-folder", "destination"):
            (self.root / folder / ".DS_Store").touch()
        self.assertEqual(self.verify("none").returncode, 0)
        name = unicodedata.normalize("NFD", NAME)
        self.target.with_name(name).write_bytes(self.one.read_bytes())
        self.assertEqual(self.verify("one").returncode, 0)
        (self.target.parent / ".DS_Store").unlink()
        (self.target.parent / ".DS_Store").symlink_to(self.one)
        self.assertEqual(self.verify("one").returncode, 1)

    def test_hard_link_is_not_an_independent_copy(self):
        os.link(self.one, self.target)
        failure = self.verify("one")
        self.assertEqual(failure.returncode, 1)
        self.assertIn("not a separate copy", failure.stderr)

    def test_check_does_not_treat_a_symlink_as_a_copy(self):
        self.target.symlink_to(self.one)
        failure = self.verify("one")
        self.assertEqual(failure.returncode, 1)
        self.assertIn("expected a regular file", failure.stderr)
        self.assertTrue(self.target.is_symlink())


if __name__ == "__main__":
    unittest.main()
