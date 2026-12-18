"""Regression tests for localization coverage and Foundation format placeholders."""

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


spec = importlib.util.spec_from_file_location(
    "check_localizations", Path(__file__).with_name("check-localizations.py")
)
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)


class LocalizationTests(unittest.TestCase):
    def errors_for(self, source, value):
        data = {
            "sourceLanguage": "de",
            "strings": {
                source: {
                    "localizations": {"fr": {"stringUnit": {"state": "translated", "value": value}}}
                }
            },
        }
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, "Localizable.xcstrings")
            path.write_text(json.dumps(data), encoding="utf-8")
            return checker.check(path, ("fr",))[1]

    def test_numbering_allows_translators_to_reorder_arguments(self):
        self.assertEqual([], self.errors_for("Runde %lld: %@", "%2$@ (tour %1$lld)"))

    def test_missing_duplicate_or_changed_argument_reports_language(self):
        for invalid in ("Tour %lld", "Tour %1$lld : %1$lld", "Tour %@ : %@"):
            with self.subTest(translation=invalid):
                errors = self.errors_for("Runde %lld: %@", invalid)
                self.assertEqual(1, len(errors))
                self.assertIn("different 'fr' placeholders", errors[0])

    def test_mixed_numbering_is_invalid(self):
        errors = self.errors_for("Runde %lld: %@", "Tour %1$lld : %@")
        self.assertIn("mixed numbered and unnumbered placeholders", errors[0])

    def test_percent_escape_is_not_an_argument(self):
        self.assertEqual([], self.errors_for("%% ausgefüllt: %lld", "Rempli à %lld %%"))
        self.assertEqual([], self.errors_for("100 %", "100 %"))

    def test_unsupported_percent_in_format_translation_is_rejected(self):
        for value in ("Tour %lld : %d", "Tour %lld : %2$u", "Tour %lld : %", "Tour %lld à 90 %"):
            with self.subTest(translation=value):
                errors = self.errors_for("Runde %lld", value)
                self.assertEqual(1, len(errors))
                self.assertIn("invalid 'fr' placeholders", errors[0])
                self.assertIn("unsupported or unescaped percent", errors[0])

    def test_unsupported_percent_in_format_source_is_rejected(self):
        errors = self.errors_for("Runde %lld: %d", "Tour %lld")
        self.assertEqual(1, len(errors))
        self.assertIn("invalid source placeholders", errors[0])

    def test_escape_and_plain_text_percent_remain_valid(self):
        self.assertEqual([], self.errors_for("Runde %lld: 100 %%", "Tour %lld : 100 %%"))
        self.assertEqual([], self.errors_for("100 % erreicht", "Terminé à 100 %"))


class PermissionDescriptionTests(unittest.TestCase):
    def check_sample(self, omitted=None):
        keys = (
            "NSAppleEventsUsageDescription",
            "NSCalendarsFullAccessUsageDescription",
        )
        languages = ("de", "en", "fr", "es")
        data = {
            "sourceLanguage": "de",
            "strings": {
                key: {"localizations": {
                    lang: {"stringUnit": {"state": "translated", "value": "Synthetic reason"}}
                    for lang in languages
                }}
                for key in keys if key != omitted
            },
        }
        with tempfile.TemporaryDirectory() as folder:
            catalog = Path(folder, "InfoPlist.xcstrings")
            catalog.write_text(json.dumps(data), encoding="utf-8")
            return checker.check(catalog, languages, required_keys=checker.PERMISSION_DESCRIPTION_KEYS)

    def test_both_permission_descriptions_are_accepted(self):
        self.assertEqual((2, []), self.check_sample())

    def test_missing_permission_description_reports_the_exact_key(self):
        for key in ("NSAppleEventsUsageDescription", "NSCalendarsFullAccessUsageDescription"):
            with self.subTest(key=key):
                self.assertEqual(
                    (1, [f"missing required localization key: {key!r}"]),
                    self.check_sample(omitted=key),
                )


class ShortcutPhraseTests(unittest.TestCase):
    def test_compiled_phrases_detect_wrong_key_value_and_missing_alias(self):
        phrase = "Timer in ${applicationName} starten"
        first, second = "Start in ${applicationName}", "Begin in ${applicationName}"
        rows = {phrase: {"localizations": {"en": {"stringSet": {"values": [first, second]}}}}}
        key = f"#!SET#!_{phrase}"
        valid = {f"{key}[0]": first, f"{key}[1]": second}
        self.assertEqual(2, checker.check_compiled_shortcuts(rows, valid, "en"))
        for invalid, problem in (
            ({f"{key}[0]": first, f"{key}[2]": second}, "unexpected"),
            ({f"{key}[0]": first, f"{key}[1]": "Wrong locale"}, "changed"),
            ({f"{key}[0]": first}, "missing"),
        ):
            with self.subTest(problem=problem):
                with self.assertRaisesRegex(ValueError, rf"en: incorrect compiled App Shortcuts .*{problem}: \['"):
                    checker.check_compiled_shortcuts(rows, invalid, "en")

    def test_compiled_phrases_refuse_invalid_input(self):
        for rows, compiled in (({}, {}), ({"key": {}}, [])):
            with self.subTest(compiled=compiled):
                with self.assertRaisesRegex(ValueError, "es: invalid or empty"):
                    checker.check_compiled_shortcuts(rows, compiled, "es")

    def check_sample(self, **replacements):
        app = "${applicationName}"
        phrases = (f"Timer in {app} starten", f"Timer in {app} abbrechen")
        strings = {}
        for index, phrase in enumerate(phrases):
            values = {
                "de": [phrase],
                "en": [f"{'Start' if index == 0 else 'Cancel'} the timer in {app}"],
                "fr": [f"{'Démarre' if index == 0 else 'Annule'} le minuteur dans {app}"],
                "es": [f"{'Inicia' if index == 0 else 'Cancela'} el temporizador en {app}"],
            }
            for language in values:
                key = f"{language}{index}"
                if key in replacements:
                    values[language] = replacements[key]
            strings[phrase] = {
                "localizations": {
                    language: {"stringSet": {"state": "translated", "values": variants}}
                    for language, variants in values.items()
                }
            }
        source_app_name = r"\(.applicationName)"
        source = "\n".join(
            f'phrases: ["{phrase.replace(app, source_app_name)}"],' for phrase in phrases
        )
        with tempfile.TemporaryDirectory() as folder:
            catalog = Path(folder, "AppShortcuts.xcstrings")
            catalog.write_text(json.dumps({"sourceLanguage": "de", "strings": strings}), encoding="utf-8")
            swift = Path(folder, "TimeIntents.swift")
            swift.write_text(source, encoding="utf-8")
            return checker.check_shortcut_phrases(catalog, swift)

    def test_voice_phrase_collision_between_actions_is_rejected(self):
        for language, phrase in (
            ("en", "  START   the timer in ${applicationName}! "),
            ("fr", "De\u0301marre le minuteur dans ${applicationName}."),
            ("es", "¡Inicia el temporizador en ${applicationName}!"),
        ):
            with self.subTest(language=language):
                with self.assertRaisesRegex(ValueError, rf"duplicate {language} shortcut"):
                    self.check_sample(**{f"{language}1": [phrase]})

    def test_voice_alias_duplicate_in_one_action_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "duplicate en shortcut"):
            self.check_sample(en0=[
                "Start the timer in ${applicationName}",
                "Start the timer in ${applicationName}?",
            ])

    def test_only_the_app_name_or_punctuation_is_not_a_command(self):
        for phrase in ("${applicationName}", "¡ ${applicationName} !", "\u200b${applicationName}…"):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "missing or invalid es shortcut"):
                    self.check_sample(es0=[phrase])

    def test_unsupported_or_unclosed_interpolations_are_rejected(self):
        for phrase in ("Start ${duration} in ${applicationName}", "${applicationName}: start ${"):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "missing or invalid en shortcut"):
                    self.check_sample(en0=[phrase])

    def test_action_and_app_name_can_be_in_either_order(self):
        self.assertEqual(2, self.check_sample(
            fr0=["${applicationName}, démarre le minuteur"],
            es0=["¡Inicia 25/5 con ${applicationName}!"],
        ))

    def test_voice_phrase_requires_separate_app_name_token(self):
        for phrase in ("Start in${applicationName}", "${applicationName}start the timer",
                       "Start in ${applicationName}_now", "Start in \u200b${applicationName}"):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "missing or invalid en shortcut"):
                    self.check_sample(en0=[phrase])
        self.assertEqual(2, self.check_sample(fr0=["Démarre le minuteur de l’${applicationName}"]))
        self.assertEqual(2, self.check_sample(en0=["${applicationName}: start the timer"]))

    def test_phrase_uniqueness_is_scoped_to_each_language(self):
        self.assertEqual(2, self.check_sample(en0=[
            "Démarre le minuteur dans ${applicationName}",
            "Begin a timer with ${applicationName}",
        ]))

class TimerIntentCoverageTests(unittest.TestCase):
    def check_sample(self, source, keys):
        with tempfile.TemporaryDirectory() as folder:
            catalog = Path(folder, "Localizable.xcstrings")
            catalog.write_text(json.dumps({
                "strings": {key: {} for key in keys}
            }), encoding="utf-8")
            swift = Path(folder, "TimeIntents.swift")
            swift.write_text(source, encoding="utf-8")
            return checker.check_timer_intent_keys(catalog, swift)

    def test_timer_intent_literals_resolve_to_catalog_keys(self):
        source = r"""
            static let title: LocalizedStringResource = "Restzeit"
            static let description = IntentDescription("Laufenden Timer abfragen")
            @Parameter(title: "Minuten") var minutes: Int
            Summary("Timer für \(\.$minutes) Minuten")
            return .result(
                dialog: "Noch \(minutes) Minuten und \(seconds) Sekunden."
            )
            shortTitle: "Restzeit",
        """
        self.assertEqual(4, self.check_sample(source, (
            "Restzeit", "Laufenden Timer abfragen", "Minuten",
            "Noch %lld Minuten und %lld Sekunden.",
        )))

    def test_remaining_time_result_text_must_be_in_the_catalog(self):
        source = r'return restTimeResult("Noch \(seconds) Sekunden.")'
        self.assertEqual(1, self.check_sample(source, ("Noch %lld Sekunden.",)))
        with self.assertRaisesRegex(ValueError, "Noch %lld Sekunden"):
            self.check_sample(source, ())

    def test_absent_response_key_reports_the_missing_catalog_row(self):
        with self.assertRaisesRegex(ValueError, "Pausiert"):
            self.check_sample('return .result(dialog: "Pausiert")', ("Minuten",))

    def test_unrecognized_dialog_syntax_is_not_silently_skipped(self):
        for expression in (r'"Noch \(value) Sekunden."', 'message', '"Timer " + message'):
            with self.subTest(expression=expression):
                with self.assertRaisesRegex(ValueError, "unsupported timer intent"):
                    self.check_sample(f'return .result(dialog: {expression})', ("Minuten",))


if __name__ == "__main__":
    unittest.main()
