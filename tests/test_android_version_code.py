import unittest

from tools.android_version_code import update_version_code


class AndroidVersionCodeTest(unittest.TestCase):
    def test_increasing_workflow_runs(self):
        source = '[preset.0.options]\nversion/code=1\nversion/name=""\n'
        self.assertIn("version/code=2\n", update_version_code(source, "1"))
        self.assertIn("version/code=13\n", update_version_code(source, "12"))
        self.assertIn('version/name=""', update_version_code(source, "12"))

    def test_invalid_run_numbers(self):
        for run in ["", "-1", "0", "1;echo", "2100000000"]:
            with self.subTest(run=run), self.assertRaises(ValueError):
                update_version_code("version/code=1\n", run)

    def test_missing_or_duplicate_code(self):
        for source in ["version/name=\"\"\n", "version/code=1\nversion/code=2\n"]:
            with self.subTest(source=source), self.assertRaises(ValueError):
                update_version_code(source, "1")
