"""Regression tests for translated Foundation format placeholders."""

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


if __name__ == "__main__":
    unittest.main()
