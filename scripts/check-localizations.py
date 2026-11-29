#!/usr/bin/env python3
"""Check that Notch-Pilot's shipped labels have complete string translations."""

import json
from pathlib import Path
import sys


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key!r}")
        result[key] = value
    return result


def check(path, languages):
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)
    rows = data.get("strings")
    if data.get("sourceLanguage") != "de" or not isinstance(rows, dict) or not rows:
        raise ValueError("expected German source and a nonempty strings object")

    errors = []
    for key, row in rows.items():
        translations = row.get("localizations", {})
        for language in languages:
            unit = translations.get(language, {}).get("stringUnit", {})
            text = unit.get("value")
            if unit.get("state") != "translated" or not isinstance(text, str) or not text.strip():
                errors.append(f"{key!r} has no finished {language!r} translation")
    return len(rows), errors


def main():
    root = Path(__file__).resolve().parents[1] / "Sources" / "NotchPilot" / "Resources"
    catalogs = {
        "Localizable.xcstrings": ("en", "fr", "es"),
        "InfoPlist.xcstrings": ("de", "en", "fr", "es"),
    }
    failed = False
    for name, languages in catalogs.items():
        try:
            count, errors = check(root / name, languages)
        except (OSError, AttributeError, ValueError) as exc:
            errors = [str(exc)]
        if errors:
            failed = True
            for error in errors:
                print(f"{name}: {error}", file=sys.stderr)
        else:
            print(f"{name}: {count} complete entries ({', '.join(languages)})")
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
