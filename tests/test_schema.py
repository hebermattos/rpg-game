import json
import unittest
import tempfile
from pathlib import Path

from jsonschema import Draft202012Validator
from tools.validate_content import party_errors, adventure_errors, visual_errors, read_package, read_external_maps, presentation_errors

ROOT = Path(__file__).resolve().parents[1]


class ManifestSchemaTest(unittest.TestCase):
    def setUp(self):
        schema = read_package(ROOT / "schemas/game.schema.json", "$ref")
        Draft202012Validator.check_schema(schema)
        self.validator = Draft202012Validator(schema)

    def test_demo_and_alternate(self):
        for path in ["games/demo/game.json", "tests/fixtures/alternate.json", "tests/fixtures/reuse.json"]:
            with self.subTest(path=path):
                self.assertTrue(self.validator.is_valid(read_package(ROOT / path)))

    def test_independent_world_map_packages(self):
        manifest = read_package(ROOT / "tests/fixtures/reuse.json")
        adventure = manifest["modules"]["adventure"]
        adventure.pop("maps")
        adventure["map_directory"] = "areas"
        adventure["start_map"] = "city_000"
        self.assertTrue(self.validator.is_valid(manifest))
        schema = self.validator.schema
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            entry = root / "game.json"
            entry.write_text(json.dumps(manifest))
            for n in range(128):
                id_ = f"city_{n:03}"
                folder = root / "areas" / id_
                folder.mkdir(parents=True)
                area = {
                    "id": id_, "name": id_, "zone_level": 2,
                    "rows": {"$file": "rows.json"},
                    "portals": [{"x": 2, "y": 1, "target_map": f"city_{(n+1)%128:03}",
                                 "target_x": 1, "target_y": 1}],
                    "healers": [], "encounters": [],
                    "translations": {"test": {f"map.{id_}.name": "Local name"}}
                }
                (folder / "rows.json").write_text(json.dumps(["#####", "#PD.#", "#####"]))
                (folder / "map.json").write_text(json.dumps(area) + " " * 5000)
            areas = read_external_maps(entry, manifest, schema)
            self.assertEqual(128, len(areas))
            self.assertEqual([], adventure_errors(manifest, areas))
            self.assertEqual([], presentation_errors(manifest, areas))
            areas[-1]["portals"][0]["target_map"] = "missing"
            self.assertTrue(any("invalid portal destination" in error for error in adventure_errors(manifest, areas)))
            areas[-1]["portals"][0]["target_map"] = "city_000"
            areas[-1]["translations"]["test"]["npc.unknown.name"] = "Unknown"
            self.assertTrue(any("unknown map text" in error for error in presentation_errors(manifest, areas)))
            adventure["maps"] = [areas[0]]
            self.assertIn("Adventure: duplicate map", adventure_errors(manifest, areas))
            adventure.pop("maps")
            last = root / "areas/city_127/map.json"
            invalid = json.loads(last.read_text())
            invalid["id"] = "wrong"
            last.write_text(json.dumps(invalid))
            with self.assertRaisesRegex(ValueError, "ID does not match"):
                read_external_maps(entry, manifest, schema)
            invalid["id"] = "city_127"
            last.write_text(json.dumps(invalid))
            last.unlink()
            last.symlink_to(root / "areas/city_000/map.json")
            with self.assertRaisesRegex(ValueError, "Symlink"):
                read_external_maps(entry, manifest, schema)

    def test_grouped_sprite_catalog(self):
        demo = read_package(ROOT / "games/demo/game.json")
        visuals = demo["modules"]["adventure"]["visuals"]
        self.assertEqual([], visual_errors(demo))
        groups = visuals.pop("sprite_groups")
        self.assertGreater(len(groups), 0)
        base = visuals["sprites"].copy()
        for group in groups:
            visuals["sprites"].update(group)
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], visual_errors(demo))  # Legacy flat representation
        visuals["sprites"] = base
        visuals["sprite_groups"] = groups
        groups.append({"grass": base["grass"]})
        self.assertTrue(self.validator.is_valid(demo))
        self.assertIn("duplicate sprite ID 'grass'", visual_errors(demo)[0])
        groups.pop()
        groups.append({"warrior": groups[0]["warrior"]})
        self.assertIn("duplicate sprite ID 'warrior'", visual_errors(demo)[0])
        groups.pop()
        rows = base["grass"]
        count = len(base) + sum(len(group) for group in groups)
        groups.append({f"extra_{i}": rows for i in range(512 - count)})
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], visual_errors(demo))
        groups[-1]["one_more"] = rows
        self.assertTrue(self.validator.is_valid(demo))
        self.assertIn("combined catalog exceeds 512", visual_errors(demo)[0])
        groups.pop()
        groups.append({"broken": ["short"]})
        self.assertFalse(self.validator.is_valid(demo))
        groups.pop()
        groups.append({"bad_palette": ["?" * 16] * 16})
        self.assertTrue(self.validator.is_valid(demo))
        self.assertTrue(any("unknown palette symbol" in error for error in visual_errors(demo)))
        groups.pop()
        groups.extend({} for _ in range(9 - len(groups)))
        self.assertFalse(self.validator.is_valid(demo))

    def test_map_local_art_scope_and_bounds(self):
        demo = read_package(ROOT / "games/demo/game.json")
        adventure = demo["modules"]["adventure"]
        area = next(area for area in adventure["maps"] if area["id"] == "village")
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], visual_errors(demo))
        self.assertIn("potion_sign", area["art"]["sprites"])
        self.assertNotIn("potion_sign", adventure["visuals"]["sprites"])
        area["art"]["sprite_groups"] = [{"grass": ["." * 16] * 16}]
        self.assertTrue(self.validator.is_valid(demo))
        self.assertTrue(any("collides with a shared sprite" in error for error in visual_errors(demo)))
        area["art"]["sprite_groups"] = [{"potion_sign": ["." * 16] * 16}]
        self.assertTrue(any("duplicate sprite ID" in error for error in visual_errors(demo)))
        area["art"]["sprite_groups"] = [{"extra_%d" % i: ["." * 16] * 16 for i in range(512)}]
        self.assertTrue(self.validator.is_valid(demo))
        self.assertTrue(any("combined catalog exceeds" in error for error in visual_errors(demo)))
        area["art"]["sprite_groups"] = [{"local": ["?" * 16] * 16}]
        self.assertTrue(any("unknown palette symbol" in error for error in visual_errors(demo)))
        area["art"]["sprite_groups"] = []
        area["art"]["themes"] = {
            "local": {"floor": ["potion_sign"], "wall": "grass", "portal": "potion_sign",
                      "healer": "doctor", "battle_floor": "missing"}
        }
        self.assertTrue(any("unknown local theme sprite" in error for error in visual_errors(demo)))
        area["art"]["themes"]["local"]["battle_floor"] = "grass"
        self.assertEqual([], visual_errors(demo))
        area["theme"] = "local"
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], visual_errors(demo))

    def test_game_language_choices_and_content(self):
        demo = read_package(ROOT / "games/demo/game.json")
        config = demo["modules"]["presentation"]
        self.assertEqual({"en", "pt_br"}, set(config["language_choices"]))
        self.assertEqual([], presentation_errors(demo))
        for job in demo["modules"]["party"]["classes"]:
            self.assertIn(f"class.{job['id']}.name", config["content_locales"]["pt_br"])
            for skill in job["skills"]:
                self.assertIn(f"skill.{job['id']}.{skill['id']}.name", config["content_locales"]["pt_br"])
        config["language_choices"]["invalid"] = "Unsupported"
        config["content_locales"]["pt_br"]["class.unknown.name"] = "Unknown"
        self.assertEqual(2, len(presentation_errors(demo)))

    def test_invalid_fixture(self):
        value = json.loads((ROOT / "tests/fixtures/invalid.json").read_text())
        self.assertEqual(4, len(list(self.validator.iter_errors(value))))

    def test_boolean_version(self):
        self.assertFalse(self.validator.is_valid({"schema_version": True, "id": "demo", "title": "Demo"}))

    def test_party_schema_and_semantics(self):
        demo = read_package(ROOT / "games/demo/game.json")
        self.assertEqual([], party_errors(demo))
        party = demo["modules"]["party"]
        strength = next(attribute for attribute in party["attributes"] if attribute["id"] == "strength")
        party["classes"][0]["attributes"]["strength"] = strength["maximum"]
        self.assertEqual([], party_errors(demo))
        party["classes"][0]["attributes"]["strength"] = strength["maximum"] + 1
        self.assertTrue(self.validator.is_valid(demo))
        self.assertTrue(any("out of bounds" in error and "strength" in error for error in party_errors(demo)))
        party["size"] = 0
        self.assertFalse(self.validator.is_valid(demo))

    def test_party_unknown_class_and_formation(self):
        demo = read_package(ROOT / "games/demo/game.json")
        party = demo["modules"]["party"]
        party["default_classes"][0] = "unknown"
        party["front_row_size"] = 5
        self.assertEqual(2, len(party_errors(demo)))

    def test_adventure_references(self):
        demo = read_package(ROOT / "games/demo/game.json")
        self.assertEqual([], adventure_errors(demo))
        demo["modules"]["adventure"]["maps"][0]["portals"][0]["target_map"] = "missing"
        demo["modules"]["adventure"]["maps"][2]["random_encounters"]["pool"][0]["enemy"] = "missing"
        self.assertEqual(2, len(adventure_errors(demo)))

    def test_island_terrain_schema_and_references(self):
        demo = read_package(ROOT / "games/demo/game.json")
        adventure = demo["modules"]["adventure"]
        island = next(area for area in adventure["maps"] if area["id"] == "island")
        self.assertEqual("starter_village", adventure["start_map"])
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], adventure_errors(demo))
        original = island["rows"][0]
        island["rows"][0] = "z" + original[1:]
        self.assertTrue(any("undefined terrain" in error for error in adventure_errors(demo)))
        island["rows"][0] = original
        island["terrain"]["w"]["encounters"] = True
        self.assertTrue(any("blocked terrain" in error for error in adventure_errors(demo)))
        island["terrain"]["w"]["encounters"] = False
        island["terrain"]["w"]["sprites"] = ["unknown"]
        self.assertTrue(any("unknown terrain sprite" in error for error in visual_errors(demo)))
        island["terrain"]["w"]["sprites"] = ["island_ocean"]
        island["terrain"]["#"] = {"walkable": True, "color": "#000000"}
        self.assertFalse(self.validator.is_valid(demo))
        del island["terrain"]["#"]
        island["rows"][0] = "w" * 49
        self.assertFalse(self.validator.is_valid(demo))

    def test_settlement_icons(self):
        demo = read_package(ROOT / "games/demo/game.json")
        adventure = demo["modules"]["adventure"]
        island = next(area for area in adventure["maps"] if area["id"] == "island")
        self.assertEqual({"city_icon", "town_icon"}, {event["sprite"] for event in island["portals"]})
        self.assertEqual({"village", "starter_village"}, {event["target_map"] for event in island["portals"]})
        self.assertEqual([], visual_errors(demo))
        island["portals"][0]["sprite"] = "missing"
        self.assertTrue(any("unknown portal sprite" in e for e in visual_errors(demo)))
        island["portals"][0]["sprite"] = "../invalid"
        self.assertFalse(self.validator.is_valid(demo))

    def test_terrain_zone_levels(self):
        demo = read_package(ROOT / "games/demo/game.json")
        island = next(area for area in demo["modules"]["adventure"]["maps"] if area["id"] == "island")
        terrain = island["terrain"]
        self.assertEqual([1, 2, 3], [terrain[s]["zone_level"] for s in "fph"])
        for level in [0, 1.5, True, 1000]:
            terrain["f"]["zone_level"] = level
            self.assertFalse(self.validator.is_valid(demo))
        terrain["f"]["zone_level"] = 51
        self.assertTrue(self.validator.is_valid(demo))
        self.assertTrue(any("invalid terrain zone level" in error for error in adventure_errors(demo)))
        terrain["f"]["zone_level"] = 1
        terrain["w"]["zone_level"] = 3
        self.assertTrue(any("invalid terrain zone level" in error for error in adventure_errors(demo)))

    def test_zone_range_matches_character_progression(self):
        demo = read_package(ROOT / "games/demo/game.json")
        adventure = demo["modules"]["adventure"]
        self.assertEqual(50, adventure["progression"]["max_level"])
        zone = adventure["zones"][0]
        terrain = next(area for area in adventure["maps"] if area["id"] == "island")["terrain"]["f"]
        for level in range(1, 51):
            zone["level"] = level
            terrain["zone_level"] = level
            self.assertEqual([], adventure_errors(demo), level)
        for level in [0, 51, 1.5, True]:
            zone["level"] = level
            terrain["zone_level"] = level
            errors = adventure_errors(demo)
            self.assertTrue(any("invalid zone level" in e for e in errors))
            self.assertTrue(any("invalid terrain zone level" in e for e in errors))
        # A different game's progression cap changes both zone ranges.
        adventure["progression"]["max_level"] = 80
        zone["level"] = terrain["zone_level"] = 80
        self.assertEqual([], adventure_errors(demo))
        zone["level"] = terrain["zone_level"] = 81
        self.assertEqual(2, len(adventure_errors(demo)))

    def test_random_encounter_schema(self):
        demo = read_package(ROOT / "games/demo/game.json")
        table = demo["modules"]["adventure"]["maps"][2]["random_encounters"]
        self.assertTrue(self.validator.is_valid(demo))
        table["pool"][0]["weight"] = 0
        self.assertFalse(self.validator.is_valid(demo))
        table["pool"][0]["weight"] = 50
        table["pool"][1]["enemy"] = table["pool"][0]["enemy"]
        self.assertTrue(adventure_errors(demo))

    def test_group_encounter_schema_and_references(self):
        demo = read_package(ROOT / "games/demo/game.json")
        adventure = demo["modules"]["adventure"]
        entry = next(entry for entry in next(area for area in adventure["maps"] if area["id"] == "island")["random_encounters"]["pool"] if entry["enemy"] == "glow_mite")
        self.assertTrue(self.validator.is_valid(demo))
        entry["allies"].append("glow_mite")
        self.assertFalse(self.validator.is_valid(demo))
        entry["allies"].pop()
        entry["allies"][0] = "missing"
        self.assertTrue(any("unknown random encounter ally" in e for e in adventure_errors(demo)))
        entry["allies"][0] = "glow_mite"
        entry["min_zone_level"] = 51
        self.assertTrue(any("invalid minimum encounter zone level" in e for e in adventure_errors(demo)))
        entry["min_zone_level"] = 3
        next(enemy for enemy in adventure["enemies"] if enemy["id"] == "glow_mite")["level_offset"] = 1
        self.assertFalse(self.validator.is_valid(demo))

    def test_roaming_npc_spawns_and_legacy_routes(self):
        demo = read_package(ROOT / "games/demo/game.json")
        area = next(area for area in demo["modules"]["adventure"]["maps"] if area["id"] == "starter_village")
        first, second = area["npcs"]
        self.assertEqual([], adventure_errors(demo))
        self.assertEqual([], visual_errors(demo))
        self.assertEqual([], presentation_errors(demo))
        first["spawn"] = [3, 3]
        self.assertTrue(any("NPC spawn" in error for error in adventure_errors(demo)))
        first["spawn"] = second["spawn"]
        self.assertTrue(any("invalid or overlapping NPC" in error for error in adventure_errors(demo)))
        first["spawn"] = [5, 4]
        first["route"] = [[5, 4], [6, 4]]
        self.assertTrue(any("exactly one spawn or route" in error for error in adventure_errors(demo)))
        del first["spawn"]
        self.assertEqual([], adventure_errors(demo))
        first["route"] = [[5, 4], [7, 4]]
        self.assertTrue(any("non-adjacent NPC" in error for error in adventure_errors(demo)))
        first["route"] = [[7, 5], [7, 6]]
        self.assertTrue(any("invalid or overlapping NPC" in error for error in adventure_errors(demo)))
        first["route"] = [second["spawn"], [9, 3]]
        self.assertTrue(any("invalid or overlapping NPC" in error for error in adventure_errors(demo)))
        first["sprite"] = "missing"
        self.assertTrue(any("unknown NPC sprite" in error for error in visual_errors(demo)))
        first["route"] = [[5, 4]]
        self.assertFalse(self.validator.is_valid(demo))

    def test_shop_npc_content(self):
        demo = read_package(ROOT / "games/demo/game.json")
        area = next(area for area in demo["modules"]["adventure"]["maps"] if area["id"] == "equipment_shop")
        shop = area["shops"][0]
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], visual_errors(demo))
        self.assertEqual([], presentation_errors(demo))
        shop["sprite"] = "missing"
        self.assertTrue(any("unknown shop sprite" in error for error in visual_errors(demo)))
        shop["sprite"] = "../invalid"
        self.assertFalse(self.validator.is_valid(demo))
        shop.pop("sprite")
        shop["greeting"] = "a" * 81
        self.assertFalse(self.validator.is_valid(demo))
        shop.pop("greeting")
        demo["modules"]["presentation"]["content_locales"]["pt_br"].pop("shop.equipment_shop.3.2.greeting")
        self.assertTrue(self.validator.is_valid(demo))

    def test_visual_assets(self):
        demo = read_package(ROOT / "games/demo/game.json")
        self.assertEqual([], visual_errors(demo))
        demo["modules"]["adventure"]["visuals"]["hero_sprites"]["warrior"] = "missing"
        demo["modules"]["adventure"]["maps"][0]["theme"] = "missing"
        self.assertEqual(2, len(visual_errors(demo)))

    def test_animation_schema_and_references(self):
        demo = read_package(ROOT / "games/demo/game.json")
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
        demo = read_package(ROOT / "games/demo/game.json")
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

    def test_modifier_effect_validation(self):
        demo = read_package(ROOT / "games/demo/game.json")
        combat = demo["modules"]["party"]["classes"][0]["skills"][0]["combat"]
        mod = {"type": "buff", "target": "self", "stat": "attack", "percent": 25, "rounds": 3}
        combat["effects"] = [mod]
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], party_errors(demo))
        mod["percent"] = 76
        self.assertFalse(self.validator.is_valid(demo))
        mod["percent"] = 25
        mod["target"] = "enemy"
        self.assertTrue(party_errors(demo))
        mod["target"] = "self"
        del mod["rounds"]
        self.assertTrue(party_errors(demo))
        mod["rounds"] = 3
        mod["type"] = "damage"
        self.assertTrue(party_errors(demo))

    def test_consumable_shop_and_validation(self):
        demo = read_package(ROOT / "games/demo/game.json")
        adventure = demo["modules"]["adventure"]
        maps = {area["id"]: area for area in adventure["maps"]}
        city, village, potion_shop = maps["village"], maps["starter_village"], maps["potion_shop"]
        self.assertTrue(any(portal["target_map"] == "potion_shop" for portal in city["portals"]))
        self.assertFalse(any(portal["target_map"] == "potion_shop" for portal in village["portals"]))
        self.assertEqual({"heal", "restore_mp", "revive", "cleanse"}, {item["effect"]["type"] for item in adventure["consumables"]})
        self.assertEqual([], adventure_errors(demo))
        shop = potion_shop["shops"][0]
        self.assertEqual("consumables", shop["kind"])
        shop["stock"].append("iron_sword")
        self.assertTrue(adventure_errors(demo))
        shop["stock"].pop()
        item = adventure["consumables"][0]
        item["price"] = 0
        self.assertFalse(self.validator.is_valid(demo))
        item["price"] = 12
        item["sell_price"] = 13
        self.assertTrue(adventure_errors(demo))
        item["sell_price"] = 6
        amount = item["effect"].pop("amount")
        self.assertTrue(adventure_errors(demo))
        item["effect"]["amount"] = amount
        item["id"] = "iron_sword"
        self.assertTrue(adventure_errors(demo))

    def test_periodic_damage_validation(self):
        demo = read_package(ROOT / "games/demo/game.json")
        combat = demo["modules"]["party"]["classes"][0]["skills"][0]["combat"]
        effect = {"type": "damage_over_time", "target": "enemy", "condition": "poison",
                  "attribute": combat["attribute"], "bonus": 3, "rounds": 3, "multiplier": 0.5}
        combat["effects"] = [effect]
        self.assertTrue(self.validator.is_valid(demo))
        self.assertEqual([], party_errors(demo))
        effect["rounds"] = 0
        self.assertFalse(self.validator.is_valid(demo))
        effect["rounds"] = 3
        effect["target"] = "all_enemies"
        self.assertEqual([], party_errors(demo))
        effect["target"] = "self"
        self.assertTrue(party_errors(demo))
        effect["target"] = "enemy"
        del effect["condition"]
        self.assertTrue(party_errors(demo))
        effect["condition"] = "poison"
        effect["hits"] = 2
        self.assertTrue(party_errors(demo))
        del effect["hits"]
        enemy = demo["modules"]["adventure"]["enemies"][0]
        enemy["on_hit_damage_over_time"] = {"condition": "poison", "attack_percent": 20, "rounds": 2}
        self.assertTrue(self.validator.is_valid(demo))
        enemy["on_hit_damage_over_time"]["attack_percent"] = 101
        self.assertFalse(self.validator.is_valid(demo))

    def test_package_references(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            manifest = root / "game.json"
            (root / "nested").mkdir()
            (root / "nested" / "data.json").write_text('{"rows": {"$file": "rows.json"}}')
            (root / "rows.json").write_text('["PTE"]')
            manifest.write_text('{"modules": {"world": {"$file": "nested/data.json"}}}')
            self.assertEqual({"modules": {"world": {"rows": ["PTE"]}}}, read_package(manifest))

            for value in [
                {"$file": "../outside.json"}, {"$file": "/etc/passwd"},
                {"$file": "res://secret.json"}, {"$file": "rows.json", "rows": []},
                {"$file": "game.json"}, {"$file": 12}, {"$file": "rows.json\n"},
                [{"$file": "rows.json"}, {"$file": "rows.json"}],
            ]:
                with self.subTest(value=value):
                    manifest.write_text(json.dumps(value))
                    with self.assertRaises(ValueError):
                        read_package(manifest)

            manifest.write_text('{"$file": "missing.json"}')
            with self.assertRaises(OSError):
                read_package(manifest)
            (root / "large.json").write_text(" " * 65537)
            manifest.write_text('{"$file": "large.json"}')
            with self.assertRaises(ValueError):
                read_package(manifest)
            (root / "link.json").symlink_to(root / "rows.json")
            manifest.write_text('{"$file": "link.json"}')
            with self.assertRaises(ValueError):
                read_package(manifest)
            manifest.write_text(json.dumps([{"$file": f"part_{i}.json"} for i in range(64)]))
            for i in range(64):
                (root / f"part_{i}.json").write_text("[]")
            with self.assertRaises(ValueError):
                read_package(manifest)

    def test_directional_sprites_and_visual_bindings(self):
        demo = read_package(ROOT / "games/demo/game.json")
        visuals = demo["modules"]["adventure"]["visuals"]
        self.assertTrue(self.validator.is_valid(demo))
        visuals["animation"]["directional_sprites"]["warrior"]["up"] = "missing"
        self.assertTrue(visual_errors(demo))
        visuals["animation"]["directional_sprites"]["warrior"]["up"] = "warrior_up"
        visuals["effects"]["attacks"]["unknown_class"] = "fx_warrior"
        self.assertTrue(visual_errors(demo))

    def test_presentation_configuration(self):
        demo = read_package(ROOT / "games/demo/game.json")
        self.assertEqual([], presentation_errors(demo))
        presentation = demo["modules"]["presentation"]
        presentation["locale"] = "unknown"
        self.assertTrue(presentation_errors(demo))
        presentation["locale"] = "pt_br"
        presentation["locales"]["pt_br"]["enemy_hit"] = "{0} {1}"
        self.assertTrue(presentation_errors(demo))
        presentation["layout"]["map"] = [600, 40, 400, 250]
        self.assertTrue(presentation_errors(demo))

    def test_unknown_module(self):
        self.assertFalse(self.validator.is_valid({
            "schema_version": 1, "id": "demo", "title": "Demo", "modules": {"combat": True}
        }))


if __name__ == "__main__":
    unittest.main()
