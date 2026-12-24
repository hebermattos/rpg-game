import hashlib
import tempfile
import unittest
from pathlib import Path

from tools.verify_godot import PINS, verify


class GodotVerificationTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        root = Path(self.directory.name)
        self.archive = root / "archive.zip"
        self.archive.write_bytes(b"trusted archive")
        self.sums = root / "SHA512-SUMS.txt"
        self.expected = hashlib.sha512(self.archive.read_bytes()).hexdigest()
        self.pins = {self.archive.name: self.expected}
        self.sums.write_text(f"{self.expected}  {self.archive.name}\n")

    def test_matching_pin(self):
        verify(self.archive, self.sums, self.pins)

    def test_binary_checksum_format(self):
        self.sums.write_text(f"{self.expected} *{self.archive.name}\n")
        verify(self.archive, self.sums, self.pins)

    def test_modified_archive(self):
        self.archive.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            verify(self.archive, self.sums, self.pins)

    def test_unknown_archive(self):
        with self.assertRaises(ValueError):
            verify(self.archive, self.sums, {})

    def test_wrong_or_duplicate_upstream_checksum(self):
        for value in ["", f"{'0' * 128}  {self.archive.name}\n",
                      self.sums.read_text() * 2]:
            with self.subTest(value=value):
                self.sums.write_text(value)
                with self.assertRaises(ValueError):
                    verify(self.archive, self.sums, self.pins)

    def test_release_pin_format(self):
        self.assertEqual(2, len(PINS))
        for digest in PINS.values():
            self.assertRegex(digest, r"^[0-9a-f]{128}$")
