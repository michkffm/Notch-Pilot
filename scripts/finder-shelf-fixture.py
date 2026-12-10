#!/usr/bin/env python3
"""Create or read back disposable files for the macOS Finder shelf test."""

import argparse
from pathlib import Path
import tempfile
import unicodedata


PREFIX = "notch-pilot-finder."
NAME = "Prüfung #1 %.txt"
SAMPLES = {"one": b"Notch-Pilot Finder fixture: one\n",
           "two": b"Notch-Pilot Finder fixture: two\n"}
DIRECTORIES = (*SAMPLES, "empty-folder", "destination")


def create(parent=None):
    root = Path(tempfile.mkdtemp(prefix=PREFIX, dir=parent)).resolve()
    for name in DIRECTORIES:
        (root / name).mkdir()
    for name, content in SAMPLES.items():
        (root / name / NAME).write_bytes(content)
    return root


def check_contents(path, expected):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"{path.parent.name}/{path.name}: expected a regular file")
    with path.open("rb") as source:
        if source.read(len(expected) + 1) != expected:
            raise ValueError(f"{path.parent.name}/{path.name}: unexpected file contents")


def entries(directory):
    # Finder may add this unrelated view-settings file when opening a folder.
    return [path for path in directory.iterdir()
            if path.name != ".DS_Store" or path.is_symlink() or not path.is_file()]


def expected_file(directory, problem):
    files = entries(directory)
    # Filesystems can return decomposed Unicode; still reject two entries.
    if len(files) != 1 or unicodedata.normalize("NFC", files[0].name) != NAME:
        raise ValueError(f"{directory.name}: {problem}")
    return files[0]


def verify(root, expected):
    if not root.name.startswith(PREFIX) or root.is_symlink() or not root.is_dir():
        raise ValueError("use the test directory printed by create")
    for name in DIRECTORIES:
        directory = root / name
        if directory.is_symlink() or not directory.is_dir():
            raise ValueError(f"{name}: expected an ordinary test folder")
    originals = {}
    for name, contents in SAMPLES.items():
        original = expected_file(root / name, "expected exactly one original")
        check_contents(original, contents)
        originals[name] = original
    if entries(root / "empty-folder"):
        raise ValueError("empty-folder must still be empty")
    destination = root / "destination"
    if expected == "none":
        if entries(destination):
            raise ValueError("destination should still be empty")
        return
    copy = expected_file(destination, "expected exactly one copy with the original name")
    check_contents(copy, SAMPLES[expected])
    if copy.samefile(originals[expected]):
        raise ValueError("destination is linked to the original, not a separate copy")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    create_command = commands.add_parser("create", help="create files in a new private test folder")
    create_command.add_argument("--parent", type=Path, help="existing output folder; default: system temp")
    verify_command = commands.add_parser("verify", help="read only; verify original files and destination")
    verify_command.add_argument("folder", type=Path, help="path printed by create")
    verify_command.add_argument("--expect", choices=("none", *SAMPLES), required=True)
    args = parser.parse_args()
    try:
        if args.command == "create":
            print(create(args.parent))
            return
        verify(args.folder, args.expect)
    except (OSError, ValueError) as error:
        parser.exit(1, f"FAIL: {error}\n")
    print("PASS: Expected files and contents verified. Finder interactions must be observed separately.")


if __name__ == "__main__":
    main()
