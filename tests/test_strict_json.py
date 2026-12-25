import tempfile
import unittest
from pathlib import Path

from jsonschema import Draft202012Validator
from tools.validate_content import read_json, read_package

ROOT = Path(__file__).resolve().parents[1]


class StrictJsonTest(unittest.TestCase):
    def test_malformed_inputs(self):
        invalid = [
            b'{"a":1,"a":2}', br'{"a":1,"\u0061":2}', b'[1,]', b'{"a":1,}',
            b'"bad\nline"', br'"\u0000"', br'"\uD800"', br'"\uDC00"', br'"\u+123"',
            b'9007199254740992', b'1e309', b'01', b'1.', b'1e+', b'NaN',
            b'true false', b'[' * 66 + b'0' + b']' * 66, b'"\xff"',
            b' ' * 65537,
        ]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "test.json"
            for source in invalid:
                with self.subTest(source=source[:80]):
                    path.write_bytes(source)
                    with self.assertRaises(ValueError):
                        read_json(path)

    def test_valid_inputs(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "test.json"
            path.write_bytes(br'{"unicode":"\uD83D\uDE00","num":-1.25e2,"list":[true,false,null]}')
            result = read_json(path)
            self.assertEqual(result["unicode"], "😀")
            self.assertEqual(result["num"], -125)

    def test_exact_integer_boundaries(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "test.json"
            path.write_bytes(b"[9007199254740991,-9007199254740991]")
            self.assertEqual(read_json(path), [9007199254740991, -9007199254740991])
            path.write_bytes(b"-9007199254740992")
            with self.assertRaises(ValueError):
                read_json(path)

    def test_schema_limits(self):
        validator = Draft202012Validator(read_package(ROOT / "schemas/game.schema.json", "$ref"))
        demo = read_package(ROOT / "games/demo/game.json")
        demo["id"] = "demo\n"
        self.assertFalse(validator.is_valid(demo))
        demo["id"] = "demo"
        demo["modules"]["presentation"]["colors"] = {f"color_{i}": "#ffffff" for i in range(65)}
        self.assertFalse(validator.is_valid(demo))
