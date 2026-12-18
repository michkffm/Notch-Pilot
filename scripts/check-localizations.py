#!/usr/bin/env python3
"""Check that Notch-Pilot's shipped labels have complete string translations."""

import json
from pathlib import Path
import re
import sys
import unicodedata


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key!r}")
        result[key] = value
    return result


# The catalog currently uses Foundation's object and signed integer
# substitutions. When a new format is introduced, extend the check rather
# than silently letting a translation drop or change existing arguments.
ARGUMENT = re.compile(r"%(?:(?P<position>[1-9][0-9]*)\$)?(?P<kind>lld|@|%)")


def argument_signature(text, *, formatted=False):
    """Return argument positions and types, independent of display order."""
    arguments = []
    numbered = None
    for match in ARGUMENT.finditer(text):
        position, kind = match.group("position", "kind")
        if kind == "%":
            if position is not None:
                raise ValueError("a literal percent escape cannot be numbered")
            continue
        if numbered is not None and numbered != (position is not None):
            raise ValueError("mixed numbered and unnumbered placeholders")
        numbered = position is not None
        index = int(position) if numbered else len(arguments) + 1
        arguments.append((index, kind))
    # Plain labels may contain a literal percent. Once a format takes
    # arguments, every percent must be a supported token or an escape.
    if (formatted or arguments) and "%" in ARGUMENT.sub("", text):
        raise ValueError("unsupported or unescaped percent; use %% for a literal percent")
    return sorted(arguments)


# Xcode sets both usage descriptions in Debug and Release. Keep the
# localized rows mandatory: one deleted row would otherwise pass this check.
PERMISSION_DESCRIPTION_KEYS = (
    "NSAppleEventsUsageDescription",
    "NSCalendarsFullAccessUsageDescription",
)


def check(path, languages, *, required_keys=()):
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)
    rows = data.get("strings")
    if data.get("sourceLanguage") != "de" or not isinstance(rows, dict) or not rows:
        raise ValueError("expected German source and a nonempty strings object")

    errors = [f"missing required localization key: {key!r}" for key in required_keys if key not in rows]
    for key, row in rows.items():
        translations = row.get("localizations", {})
        try:
            expected = argument_signature(key)
        except ValueError as exc:
            errors.append(f"{key!r} has invalid source placeholders: {exc}")
            continue
        for language in languages:
            unit = translations.get(language, {}).get("stringUnit", {})
            text = unit.get("value")
            if unit.get("state") != "translated" or not isinstance(text, str) or not text.strip():
                errors.append(f"{key!r} has no finished {language!r} translation")
                continue
            try:
                actual = argument_signature(text, formatted=bool(expected))
            except ValueError as exc:
                errors.append(f"{key!r} has invalid {language!r} placeholders: {exc}")
                continue
            if actual != expected:
                errors.append(f"{key!r} has different {language!r} placeholders: expected {expected}, found {actual}")
    return len(rows), errors


def spoken_phrase_key(text):
    """Treat superficial spelling differences as one spoken command."""
    normalized = unicodedata.normalize("NFC", text).casefold()
    return " ".join(normalized.split()).strip(" .!¡?¿")


def valid_shortcut_phrase(text, app_name):
    if not isinstance(text, str) or text.count(app_name) != 1:
        return False
    # This provider defines one interpolation: the app name. Translators
    # must keep something speakable besides it, not another interpolation.
    before, _, after = text.partition(app_name)
    action = before + after
    # In the shipped Latin-script languages, don't glue an app name to a
    # neighboring word. Keep punctuation such as the French apostrophe valid.
    neighbors = before[-1:] + after[:1]
    if any(character.isalnum() or unicodedata.category(character) in ("Mn", "Mc", "Me", "Pc")
           for character in neighbors):
        return False
    if any(unicodedata.category(character) == "Cf" for character in action):
        return False
    return "${" not in action and any(character.isalnum() for character in action)


def check_compiled_shortcuts(rows, compiled, language):
    """Match Xcode's indexed string-set keys and the shipped phrase values."""
    if not rows or not isinstance(compiled, dict):
        raise ValueError(f"{language}: invalid or empty App Shortcuts catalog")
    expected = {}
    for phrase, row in rows.items():
        values = row["localizations"][language]["stringSet"]["values"]
        if not isinstance(values, list) or not values:
            raise ValueError(f"{language}: no phrases for {phrase!r}")
        for index, value in enumerate(values):
            expected[f"#!SET#!_{phrase}[{index}]"] = value
    missing = sorted(expected.keys() - compiled.keys())
    unexpected = sorted(compiled.keys() - expected.keys())
    changed = sorted(key for key in expected.keys() & compiled.keys()
                     if compiled[key] != expected[key])
    if missing or unexpected or changed:
        raise ValueError(
            f"{language}: incorrect compiled App Shortcuts "
            f"(missing: {missing!r}; unexpected: {unexpected!r}; changed: {changed!r})"
        )
    return len(expected)


def check_shortcut_phrases(path, source):
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)
    rows = data["strings"]
    app_name = "${applicationName}"
    literals = re.findall(r'phrases: \["([^"]+)"\]', source.read_text(encoding="utf-8"))
    expected = [phrase.replace(r"\(.applicationName)", app_name) for phrase in literals]
    if data.get("sourceLanguage") != "de" or not expected or len(set(expected)) != len(expected) or set(rows) != set(expected):
        raise ValueError("App Shortcuts catalog does not match the timer provider")
    seen = {language: {} for language in ("de", "en", "fr", "es")}
    for phrase, row in rows.items():
        if not valid_shortcut_phrase(phrase, app_name):
            raise ValueError(f"invalid source shortcut {phrase!r}")
        for language, phrase_keys in seen.items():
            entry = row.get("localizations", {}).get(language, {}).get("stringSet", {})
            values = entry.get("values")
            if (entry.get("state") != "translated" or not isinstance(values, list) or not values
                    or any(not valid_shortcut_phrase(text, app_name) for text in values)
                    or (language == "de" and values != [phrase])):
                raise ValueError(f"missing or invalid {language} shortcut for {phrase!r}")
            for text in values:
                key = spoken_phrase_key(text)
                if key in phrase_keys:
                    raise ValueError(
                        f"duplicate {language} shortcut {text!r} in {phrase_keys[key]!r} and {phrase!r}"
                    )
                phrase_keys[key] = phrase
    return len(rows)


# TimeIntents.swift uses simple literals at these call sites. Referencing the
# catalog alone cannot catch a deleted entry or a newly added German dialog.
# The Summary parameter DSL is extracted separately by the App Intents tool.
TIMER_INTENT_TEXT = re.compile(
    r'\.result\(\s*dialog:\s*|\brestTimeResult\(\s*(?=")|'
    r'\bstatic let title:\s*LocalizedStringResource\s*=\s*|'
    r'@Parameter\(\s*title:\s*|\bIntentDescription\(\s*|\bshortTitle:\s*'
)
SWIFT_LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"(?=[ \t]*(?:[,)]|$))', re.MULTILINE)
TIMER_INTEGER = re.compile(r'\\\((?:minutes|seconds)\)')


def check_timer_intent_keys(path, source):
    rows = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)["strings"]
    code = source.read_text(encoding="utf-8")
    keys = set()
    for call in TIMER_INTENT_TEXT.finditer(code):
        literal = SWIFT_LITERAL.match(code, call.end())
        key = TIMER_INTEGER.sub("%lld", literal[1]) if literal else ""
        if not key or "\\" in key:
            line = code.count("\n", 0, call.start()) + 1
            raise ValueError(f"{source.name}:{line}: unsupported timer intent text syntax")
        keys.add(key)
    if not keys:
        raise ValueError("no timer intent text found")
    missing = sorted(keys - rows.keys())
    if missing:
        raise ValueError(f"missing timer intent localization keys: {', '.join(map(repr, missing))}")
    return len(keys)


def main():
    root = Path(__file__).resolve().parents[1] / "Sources" / "NotchPilot" / "Resources"
    catalogs = {
        "Localizable.xcstrings": (("en", "fr", "es"), ()),
        "InfoPlist.xcstrings": (("de", "en", "fr", "es"), PERMISSION_DESCRIPTION_KEYS),
    }
    failed = False
    for name, (languages, required_keys) in catalogs.items():
        try:
            count, errors = check(root / name, languages, required_keys=required_keys)
        except (OSError, AttributeError, ValueError) as exc:
            errors = [str(exc)]
        if errors:
            failed = True
            for error in errors:
                print(f"{name}: {error}", file=sys.stderr)
        else:
            print(f"{name}: {count} complete entries ({', '.join(languages)})")
    try:
        count = check_shortcut_phrases(root / "AppShortcuts.xcstrings", root.parent / "TimeIntents.swift")
    except (OSError, AttributeError, KeyError, ValueError) as exc:
        print(f"AppShortcuts.xcstrings: {exc}", file=sys.stderr)
        failed = True
    else:
        print(f"AppShortcuts.xcstrings: {count} phrases (de, en, fr, es)")
    try:
        count = check_timer_intent_keys(root / "Localizable.xcstrings", root.parent / "TimeIntents.swift")
    except (OSError, AttributeError, KeyError, ValueError) as exc:
        print(f"TimeIntents.swift: {exc}", file=sys.stderr)
        failed = True
    else:
        print(f"TimeIntents.swift: {count} title, description, parameter, and dialogue keys present")
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
