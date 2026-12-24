import json
import unittest
from pathlib import Path

from jsonschema import Draft202012Validator
from tools.validate_content import party_errors, adventure_errors, visual_errors

ROOT = Path(__file__).resolve().parents[1]


class ManifestSchemaTest(unittest.TestCase):
    def setUp(self):
        schema = json.loads((ROOT / "schemas/game.schema.json").read_text())
        Draft202012Validator.check_schema(schema)
        self.validator = Draft202012Validator(schema)

    def test_demo_and_alternate(self):
        for path in ["games/demo/game.json", "tests/fixtures/alternate.json"]:
            with self.subTest(path=path):
                self.assertTrue(self.validator.is_valid(json.loads((ROOT / path).read_text())))

    def test_invalid_fixture(self):
        value = json.loads((ROOT / "tests/fixtures/invalid.json").read_text())
        self.assertEqual(4, len(list(self.validator.iter_errors(value))))

    def test_boolean_version(self):
        self.assertFalse(self.validator.is_valid({"schema_version": True, "id": "demo", "title": "Demo"}))

    def test_party_schema_and_semantics(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        self.assertEqual([], party_errors(demo))
        party = demo["modules"]["party"]
        party["classes"][0]["attributes"]["strength"] = 11
        self.assertTrue(self.validator.is_valid(demo))
        self.assertTrue(party_errors(demo))
        party["size"] = 0
        self.assertFalse(self.validator.is_valid(demo))

    def test_party_unknown_class_and_formation(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        party = demo["modules"]["party"]
        party["default_classes"][0] = "unknown"
        party["front_row_size"] = 5
        self.assertEqual(2, len(party_errors(demo)))

    def test_adventure_references(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        self.assertEqual([], adventure_errors(demo))
        demo["modules"]["adventure"]["maps"][0]["portals"][0]["target_map"] = "missing"
        demo["modules"]["adventure"]["maps"][2]["random_encounters"]["pool"][0]["enemy"] = "missing"
        self.assertEqual(2, len(adventure_errors(demo)))

    def test_random_encounter_schema(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        table = demo["modules"]["adventure"]["maps"][2]["random_encounters"]
        self.assertTrue(self.validator.is_valid(demo))
        table["pool"][0]["weight"] = 0
        self.assertFalse(self.validator.is_valid(demo))
        table["pool"][0]["weight"] = 50
        table["pool"][1]["enemy"] = table["pool"][0]["enemy"]
        self.assertTrue(adventure_errors(demo))

    def test_visual_assets(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        self.assertEqual([], visual_errors(demo))
        demo["modules"]["adventure"]["visuals"]["hero_sprites"]["warrior"] = "missing"
        demo["modules"]["adventure"]["maps"][0]["theme"] = "missing"
        self.assertEqual(2, len(visual_errors(demo)))

    def test_animation_schema_and_references(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        visuals = demo["modules"]["adventure"]["visuals"]
        animation = visuals["animation"]
        self.assertTrue(self.validator.is_valid(demo))
        animation["clips"]["walk"]["duration_ms"] = 0
        self.assertFalse(self.validator.is_valid(demo))
        animation["clips"]["walk"]["duration_ms"] = 160
        animation["walk_frames"]["warrior"][0] = "missing"
        self.assertTrue(visual_errors(demo))
        del visuals["animation"]
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], visual_errors(demo))

    def test_skill_and_effect_validation(self):
        demo = json.loads((ROOT / "games/demo/game.json").read_text())
        job = demo["modules"]["party"]["classes"][0]
        combat = next(skill["combat"] for skill in job["skills"] if "combat" in skill)
        combat["uses"] = 0
        self.assertFalse(self.validator.is_valid(demo))
        combat["uses"] = 2
        combat["attribute"] = "unknown"
        self.assertTrue(party_errors(demo))
        visuals = demo["modules"]["adventure"]["visuals"]
        visuals["effects"]["skills"]["heal"] = "missing"
        self.assertTrue(visual_errors(demo))
        visuals["effects"]["skills"]["heal"] = "fx_heal"
        visuals["effects"]["definitions"]["fx_heal"]["frames"][0] = "missing"
        self.assertTrue(visual_errors(demo))

    def test_unknown_module(self):
        self.assertFalse(self.validator.is_valid({
            "schema_version": 1, "id": "demo", "title": "Demo", "modules": {"combat": True}
        }))


if __name__ == "__main__":
    unittest.main()
