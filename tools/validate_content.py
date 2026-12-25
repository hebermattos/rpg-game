"""Validate every bundled game manifest using JSON Schema Draft 2020-12."""
import json
import math
import re
import sys
from pathlib import Path

from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]


def reject_constant(value):
    raise ValueError(f"Invalid JSON constant: {value}")


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate JSON object key: {key!r}")
        result[key] = value
    return result


def bounded_number(token):
    number = float(token)
    if not math.isfinite(number) or abs(number) > 9007199254740991:
        raise ValueError("JSON number outside supported finite range")
    return number if any(c in token for c in ".eE") else int(token)


def check_json(value, depth=0):
    if depth > 64:
        raise ValueError("JSON nesting limit exceeded")
    if isinstance(value, str):
        if any(ord(c) == 0 or 0xD800 <= ord(c) <= 0xDFFF for c in value):
            raise ValueError("Unsupported Unicode code point")
    elif isinstance(value, dict):
        for key, item in value.items():
            check_json(key, depth)
            check_json(item, depth + 1)
    elif isinstance(value, list):
        for item in value:
            check_json(item, depth + 1)


def read_json(path):
    with path.open("rb") as stream:
        raw = stream.read(65537)
    if len(raw) > 65536:
        raise ValueError("File exceeds 65536 bytes")
    try:
        value = json.loads(raw.decode("utf-8"), parse_constant=reject_constant,
                           object_pairs_hook=unique_object, parse_int=bounded_number,
                           parse_float=bounded_number)
        check_json(value)
        return value
    except RecursionError as error:
        raise ValueError("JSON nesting limit exceeded") from error


MAX_PACKAGE_BYTES = 524288
MAX_PACKAGE_FILES = 64
MAX_PACKAGE_DEPTH = 64
MAX_SPRITES = 512
MAP_ID_PATTERN = re.compile(r"[a-z][a-z0-9_-]{0,63}")
REFERENCE_PATTERN = re.compile(r"[a-z][a-z0-9_-]*(?:/[a-z][a-z0-9_-]*)*[.]json")


def read_package(path, reference_key="$file"):
    """Resolve explicit, package-relative JSON references before schema validation."""
    root = path.parent.resolve()
    seen = set()
    total_bytes = 0

    def load(file, depth):
        nonlocal total_bytes
        if file in seen:
            raise ValueError(f"Repeated or circular content reference: {file}")
        if len(seen) >= MAX_PACKAGE_FILES:
            raise ValueError(f"Package exceeds {MAX_PACKAGE_FILES} JSON files")
        seen.add(file)
        size = file.stat().st_size
        if size > 65536:
            raise ValueError(f"File exceeds 65536 bytes: {file}")
        total_bytes += size
        if total_bytes > MAX_PACKAGE_BYTES:
            raise ValueError(f"Package exceeds {MAX_PACKAGE_BYTES} bytes")
        return expand(read_json(file), depth, file)

    def expand(value, depth, origin):
        if depth > MAX_PACKAGE_DEPTH:
            raise ValueError(f"Package exceeds nesting depth {MAX_PACKAGE_DEPTH}: {origin}")
        if isinstance(value, dict):
            if reference_key in value:
                reference = value[reference_key]
                if (len(value) != 1 or not isinstance(reference, str)
                        or len(reference) > 160 or not REFERENCE_PATTERN.fullmatch(reference)):
                    raise ValueError(f"Invalid content reference in {origin}")
                target = root
                for component in reference.split("/"):
                    target = target / component
                    if target.is_symlink():
                        raise ValueError(f"Symlink content reference is not allowed: {reference}")
                return load(target, depth + 1)
            return {key: expand(item, depth + 1, origin) for key, item in value.items()}
        if isinstance(value, list):
            return [expand(item, depth + 1, origin) for item in value]
        return value

    return load(root / path.name, 0)


def read_external_maps(manifest_path, manifest, schema):
    """Validate each independent map package; no runtime world-wide index exists."""
    adventure = manifest.get("modules", {}).get("adventure", {})
    directory = adventure.get("map_directory")
    if directory is None:
        return []
    if not MAP_ID_PATTERN.fullmatch(directory):
        raise ValueError("Invalid map directory")
    root = manifest_path.parent / directory
    if root.is_symlink():
        raise ValueError(f"Symlink map directory is not allowed: {root}")
    if not root.exists():
        return []
    if not root.is_dir():
        raise ValueError(f"Map directory is not a directory: {root}")
    map_schema = schema["properties"]["modules"]["properties"]["adventure"]["properties"]["maps"]["items"]
    validator = Draft202012Validator(map_schema)
    maps = []
    for folder in sorted(root.iterdir()):
        if folder.is_symlink():
            raise ValueError(f"Symlink map package is not allowed: {folder}")
        if not folder.is_dir():
            continue  # Documentation and other non-package files
        if not MAP_ID_PATTERN.fullmatch(folder.name):
            raise ValueError(f"Invalid map directory ID: {folder}")
        entry = folder / "map.json"
        if entry.is_symlink():
            raise ValueError(f"Symlink map entry is not allowed: {entry}")
        area = read_package(entry)
        error = next(validator.iter_errors(area), None)
        if error is not None:
            raise ValueError(f"{entry}: {error.json_path}: {error.message}")
        if area["id"] != folder.name:
            raise ValueError(f"Map ID does not match directory: {folder}")
        if "zone_level" not in area:
            raise ValueError(f"External map requires zone_level: {entry}")
        maps.append(area)
    return maps


def world_errors(manifest):
    world = manifest.get("modules", {}).get("world")
    if world is None:
        return []
    rows = world["rows"]
    errors = []
    if any(len(row) != len(rows[0]) for row in rows):
        errors.append("World: all rows must have equal length")
    for symbol in "PTE":
        if sum(row.count(symbol) for row in rows) != 1:
            errors.append(f"World: expected exactly one '{symbol}' tile")
    return errors


def party_errors(manifest):
    party = manifest.get("modules", {}).get("party")
    if party is None:
        return []
    errors = []
    attributes = {}
    classes = {}
    if party["front_row_size"] > party["size"]:
        errors.append("Party: front row exceeds party size")
    for attribute in party["attributes"]:
        key = attribute["id"]
        if key in attributes:
            errors.append(f"Party: duplicate attribute ID '{key}'")
        if attribute["minimum"] > attribute["maximum"]:
            errors.append(f"Party: invalid bounds for '{key}'")
        attributes[key] = attribute
    for job in party["classes"]:
        key = job["id"]
        if key in classes:
            errors.append(f"Party: duplicate class ID '{key}'")
        classes[key] = job
        for attribute_id, definition in attributes.items():
            if attribute_id not in job["attributes"]:
                errors.append(f"Party: class '{key}' is missing attribute '{attribute_id}'")
            elif not definition["minimum"] <= job["attributes"][attribute_id] <= definition["maximum"]:
                errors.append(f"Party: class '{key}' attribute '{attribute_id}' is out of bounds")
        for attribute_id in job["attributes"].keys() - attributes.keys():
            errors.append(f"Party: class '{key}' has unknown attribute '{attribute_id}'")
        for skill in job["skills"]:
            if "combat" in skill and skill["combat"]["attribute"] not in attributes:
                errors.append(f"Party: skill '{skill['id']}' has unknown combat attribute")
            combat = skill.get("combat", {})
            if combat.get("kind") in ("buff", "debuff", "damage_over_time") and not combat.get("effects"):
                errors.append("Party: temporary effect skill requires effects")
            for effect in combat.get("effects", []):
                kind, target = effect["type"], effect["target"]
                if kind in ("buff", "debuff"):
                    if not {"stat", "percent", "rounds"} <= effect.keys() or {"attribute", "bonus", "hits", "multiplier", "condition"} & effect.keys():
                        errors.append("Party: modifier requires stat, percent and rounds only")
                    if (kind == "buff" and target not in ("self", "all_allies")) or (kind == "debuff" and target not in ("enemy", "all_enemies")):
                        errors.append("Party: incompatible modifier target")
                else:
                    if effect.get("attribute") not in attributes or "bonus" not in effect:
                        errors.append("Party: missing or unknown effect attribute/bonus")
                    if kind == "damage_over_time":
                        if not {"condition", "rounds"} <= effect.keys() or {"stat", "percent", "hits"} & effect.keys():
                            errors.append("Party: periodic damage requires condition, rounds and power formula")
                        if target not in ("enemy", "all_enemies"):
                            errors.append("Party: incompatible periodic damage target")
                        continue
                    if {"stat", "percent", "rounds", "condition"} & effect.keys():
                        errors.append("Party: unexpected temporary effect fields")
                    if ((kind in ("damage", "true_damage")) != (target == "enemy") or
                            (kind == "revive") != (target == "defeated_ally") or target == "all_enemies"):
                        errors.append("Party: incompatible effect target")
        skill_ids = [skill["id"] for skill in job["skills"]]
        if len(skill_ids) != len(set(skill_ids)):
            errors.append(f"Party: class '{key}' has duplicate skills")
    defaults = party["default_classes"]
    if len(defaults) != party["size"]:
        errors.append("Party: default selection does not match party size")
    for key in defaults:
        if key not in classes:
            errors.append(f"Party: unknown default class '{key}'")
    if not party["allow_duplicates"] and len(defaults) != len(set(defaults)):
        errors.append("Party: duplicate default class")
    return errors


def adventure_errors(manifest, external_maps=()):
    modules = manifest.get("modules", {})
    adventure = modules.get("adventure")
    if adventure is None:
        return []
    if "party" not in modules:
        return ["Adventure requires a party module"]
    errors = []
    attributes = {attribute["id"] for attribute in modules["party"]["attributes"]}
    for key in [adventure["vitality_attribute"], adventure["defense_attribute"], *adventure["attack_attributes"]]:
        if key not in attributes:
            errors.append(f"Adventure: unknown combat attribute '{key}'")
    inline = adventure.get("maps", [])
    areas = [*inline, *external_maps]
    maps = {area["id"]: area for area in areas}
    if "maps" not in adventure and "map_directory" not in adventure:
        errors.append("Adventure requires inline maps or a map directory")
    enemies = {enemy["id"] for enemy in adventure["enemies"]}
    if len(maps) != len(areas):
        errors.append("Adventure: duplicate map")
    if len(enemies) != len(adventure["enemies"]):
        errors.append("Adventure: duplicate enemy")
    if adventure["start_map"] not in maps:
        errors.append("Adventure: unknown starting map")

    items = {}
    for group in adventure.get("equipment_catalogs", []):
        for item in group:
            if item.get("type") == "consumable":
                errors.append("Adventure: consumables must be in the consumable catalog")
            if item["id"] in items:
                errors.append("Adventure: duplicate inventory item ID")
            items[item["id"]] = item
    for item in adventure.get("consumables", []):
        if item["id"] in items:
            errors.append("Adventure: duplicate inventory item ID")
        items[item["id"]] = item
        effect = item["effect"]
        if item["sell_price"] > item["price"]:
            errors.append("Adventure: consumable resale exceeds price")
        if (effect["type"] == "cleanse" and ("condition" not in effect or "amount" in effect) or
                effect["type"] != "cleanse" and ("amount" not in effect or "condition" in effect)):
            errors.append("Adventure: invalid consumable effect")
    for area in areas:
        for shop in area.get("shops", []):
            for item_id in shop["stock"]:
                if item_id not in items or ((items[item_id].get("type") == "consumable") != (shop.get("kind", "equipment") == "consumables")):
                    errors.append("Adventure: incompatible or unknown shop stock")
    max_zone_level = min(999, adventure.get("progression", {}).get("max_level", 999))

    def valid_zone_level(level):
        return (not isinstance(level, bool) and isinstance(level, (int, float))
                and 1 <= level <= max_zone_level and level % 1 == 0)

    zone_ids = set()
    inline_ids = {area["id"] for area in inline}
    assigned = set()
    for zone in adventure.get("zones", []):
        if zone["id"] in zone_ids:
            errors.append("Adventure: duplicate zone ID")
        zone_ids.add(zone["id"])
        if not valid_zone_level(zone["level"]):
            errors.append(f"Adventure: invalid zone level for {zone['id']} (outside character progression range)")
        for map_id in zone["maps"]:
            if map_id not in inline_ids or map_id in assigned:
                errors.append(f"Adventure: unknown or duplicate zone map {map_id}")
            assigned.add(map_id)
    if "zones" in adventure and assigned != inline_ids:
        errors.append("Adventure: all maps must belong to a zone")

    def tile(rows, x, y):
        return rows[y][x] if 0 <= y < len(rows) and 0 <= x < len(rows[y]) else "#"

    def ground(area, symbol):
        return symbol in ".P" or area.get("terrain", {}).get(symbol, {}).get("walkable", False)

    def can_roam(area, x, y):
        rows = area["rows"]
        if not 0 <= y < len(rows) or not 0 <= x < len(rows[y]):
            return False
        if "edge_exit" in area and (x == 0 or y == 0 or y == len(rows) - 1 or x == len(rows[y]) - 1):
            return False
        symbol = tile(rows, x, y)
        return symbol != "P" and symbol not in "DHMS#" and ground(area, symbol)

    for area in areas:
        if "zone_level" in area and not valid_zone_level(area["zone_level"]):
            errors.append(f"Adventure: invalid map zone level in '{area['id']}'")
        pool_ids = set()
        for entry in area.get("random_encounters", {}).get("pool", []):
            enemy = entry["enemy"]
            if enemy not in enemies:
                errors.append(f"Adventure: unknown random encounter enemy '{enemy}'")
            if enemy in pool_ids:
                errors.append(f"Adventure: duplicate random encounter enemy '{enemy}'")
            pool_ids.add(enemy)
            for ally in entry.get("allies", []):
                if ally not in enemies:
                    errors.append(f"Adventure: unknown random encounter ally '{ally}'")
            if not valid_zone_level(entry.get("min_zone_level", 1)):
                errors.append("Adventure: invalid minimum encounter zone level")
        rows = area["rows"]
        if any(len(row) != len(rows[0]) for row in rows):
            errors.append(f"Adventure: uneven rows in '{area['id']}'")
        if sum(row.count("P") for row in rows) != 1:
            errors.append(f"Adventure: expected one spawn in '{area['id']}'")
        definitions = area.get("terrain", {})
        for symbol, definition in definitions.items():
            if "zone_level" in definition:
                level = definition["zone_level"]
                if not definition["walkable"] or not valid_zone_level(level):
                    errors.append(f"Adventure: invalid terrain zone level in '{area['id']}': {symbol}")
            if not definition["walkable"] and definition.get("encounters", False):
                errors.append(f"Adventure: blocked terrain cannot trigger encounters in '{area['id']}': {symbol}")
        for symbol in sorted(set("".join(rows)) - set(".#PDHMS") - definitions.keys()):
            errors.append(f"Adventure: undefined terrain in '{area['id']}': {symbol}")
        if "edge_exit" in area:
            event = area["edge_exit"]
            target = maps.get(event["target_map"])
            if target is None or not ground(target, tile(target["rows"], int(event["target_x"]), int(event["target_y"]))):
                errors.append("Adventure: invalid edge exit destination")
        npc_ids = set()
        patrol_cells = set()
        for npc in area.get("npcs", []):
            if npc["id"] in npc_ids:
                errors.append(f"Adventure: duplicate NPC ID in '{area['id']}'")
            npc_ids.add(npc["id"])
            if ("spawn" in npc) == ("route" in npc):
                errors.append(f"Adventure: NPC must define exactly one spawn or route in '{area['id']}'")
                continue
            previous = None
            points = [npc["spawn"]] if "spawn" in npc else npc["route"]
            for point in points:
                at = tuple(map(int, point))
                symbol = tile(rows, *at)
                if symbol == "P" or not ground(area, symbol) or at in patrol_cells:
                    errors.append(f"Adventure: invalid or overlapping NPC patrol cell in '{area['id']}'")
                if previous is not None and sum(abs(a - b) for a, b in zip(at, previous)) != 1:
                    errors.append(f"Adventure: non-adjacent NPC patrol cells in '{area['id']}'")
                if "spawn" in npc and (not can_roam(area, *at) or not any(
                        can_roam(area, at[0] + dx, at[1] + dy) for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)))):
                    errors.append(f"Adventure: NPC spawn must have accessible wandering terrain in '{area['id']}'")
                patrol_cells.add(at)
                previous = at
        used = set()
        for collection, symbol in [("portals", "D"), ("healers", "H"), ("encounters", "M"), ("shops", "S")]:
            for event in area.get(collection, []):
                point = (int(event["x"]), int(event["y"]))
                if tile(rows, *point) != symbol or point in used:
                    errors.append(f"Adventure: invalid or duplicate event in '{area['id']}'")
                used.add(point)
                if collection == "portals":
                    target = maps.get(event["target_map"])
                    if target is None or not ground(target, tile(target["rows"], int(event["target_x"]), int(event["target_y"]))):
                        errors.append("Adventure: invalid portal destination")
                elif collection == "encounters" and event["enemy"] not in enemies:
                    errors.append("Adventure: unknown encounter enemy")
        for y, row in enumerate(rows):
            for x, symbol in enumerate(row):
                if symbol in "DHMS" and (x, y) not in used:
                    errors.append("Adventure: event tile without definition")
    return errors


def sprite_catalog(visuals):
    errors = []
    palette = visuals["palette"]
    # The schema validates each group before semantic validation. Enforce the
    # original total catalog limit independently of the number of groups.
    sprites = visuals["sprites"].copy()
    for group in visuals.get("sprite_groups", []):
        for sprite_id, rows in group.items():
            if sprite_id in sprites:
                return {}, [f"Visuals: duplicate sprite ID '{sprite_id}'"]
            if len(sprites) >= MAX_SPRITES:
                return {}, [f"Visuals: combined catalog exceeds {MAX_SPRITES} sprites"]
            sprites[sprite_id] = rows
    for symbol in palette:
        if len(symbol) != 1 or symbol == ".":
            errors.append(f"Visuals: invalid palette symbol '{symbol}'")
    for name, rows in sprites.items():
        if any(char != "." and char not in palette for row in rows for char in row):
            errors.append(f"Visuals: unknown palette symbol in '{name}'")
    return sprites, errors


def theme_sprite_refs(theme):
    return [*theme["floor"], *(theme[key] for key in ("wall", "portal", "healer", "battle_floor")),
            *([theme["interior_wall"]] if "interior_wall" in theme else [])]


def map_visual_errors(area, shared_sprites, shared_themes):
    errors = []
    sprites = set(shared_sprites)
    themes = set(shared_themes)
    art = area.get("art")
    if art is not None:
        local, local_errors = sprite_catalog(art)
        errors.extend(local_errors)
        for sprite in local.keys() & sprites:
            errors.append(f"Visuals: local sprite '{sprite}' collides with a shared sprite in '{area['id']}'")
        sprites.update(local)
        for theme, definition in art.get("themes", {}).items():
            if theme in themes:
                errors.append(f"Visuals: local theme '{theme}' collides with a shared theme in '{area['id']}'")
            themes.add(theme)
            for sprite in theme_sprite_refs(definition):
                if sprite not in sprites:
                    errors.append(f"Visuals: unknown local theme sprite '{sprite}' in '{area['id']}'")
    for portal in area["portals"]:
        if "sprite" in portal and portal["sprite"] not in sprites:
            errors.append(f"Visuals: unknown portal sprite '{portal['sprite']}' in '{area['id']}'")
    for npc in area.get("npcs", []):
        if "sprite" in npc and npc["sprite"] not in sprites:
            errors.append(f"Visuals: unknown NPC sprite '{npc['sprite']}' in '{area['id']}'")
    for shop in area.get("shops", []):
        if "sprite" in shop and shop["sprite"] not in sprites:
            errors.append(f"Visuals: unknown shop sprite '{shop['sprite']}' in '{area['id']}'")
    for definition in area.get("terrain", {}).values():
        for sprite in definition.get("sprites", []):
            if sprite not in sprites:
                errors.append(f"Visuals: unknown terrain sprite '{sprite}' in '{area['id']}'")
    for cells in area.get("layers", {}).values():
        occupied = set()
        for cell in cells:
            x, y = int(cell["x"]), int(cell["y"])
            if y >= len(area["rows"]) or x >= len(area["rows"][y]) or (x, y) in occupied:
                errors.append(f"Visuals: invalid or duplicate layer cell in '{area['id']}'")
            occupied.add((x, y))
            if cell["sprite"] not in sprites:
                errors.append(f"Visuals: unknown layer sprite '{cell['sprite']}' in '{area['id']}'")
    if "theme" in area and area["theme"] not in themes:
        errors.append(f"Visuals: unknown theme '{area['theme']}'")
    return errors

def visual_errors(manifest, external_maps=()):
    adventure = manifest.get("modules", {}).get("adventure", {})
    visuals = adventure.get("visuals")
    errors = []
    sprites = {}
    themes = {}
    if visuals is not None:
        sprites, errors = sprite_catalog(visuals)
        if not sprites and errors:
            return errors
        themes = visuals["themes"]
        refs = [visuals["default_hero"], visuals["default_enemy"],
                *visuals["hero_sprites"].values(), *visuals["enemy_sprites"].values()]
        for theme in visuals["themes"].values():
            refs.extend(theme["floor"])
            refs.extend(theme[key] for key in ("wall", "portal", "healer", "battle_floor"))
            if "interior_wall" in theme:
                refs.append(theme["interior_wall"])
        for base, frames in visuals.get("animation", {}).get("walk_frames", {}).items():
            refs.extend([base, *frames])
        for base, directions in visuals.get("animation", {}).get("directional_sprites", {}).items():
            refs.extend([base, *directions.values()])
        effects = visuals.get("effects", {})
        definitions = effects.get("definitions", {})
        for effect in definitions.values():
            refs.extend(effect["frames"])
        for mapping in ("attacks", "skills", "enemies"):
            for ref in effects.get(mapping, {}).values():
                if ref not in definitions:
                    errors.append(f"Visuals: missing effect '{ref}'")
        classes = {job["id"] for job in manifest.get("modules", {}).get("party", {}).get("classes", [])}
        skills = {skill["id"] for job in manifest.get("modules", {}).get("party", {}).get("classes", []) for skill in job["skills"]}
        appearances = {enemy.get("appearance", "slime") for enemy in adventure["enemies"]}
        for mapping, known in ((visuals["hero_sprites"], classes), (visuals["enemy_sprites"], appearances),
                               (effects.get("attacks", {}), classes), (effects.get("skills", {}), skills),
                               (effects.get("enemies", {}), appearances)):
            for key in mapping.keys() - known:
                errors.append(f"Visuals: unknown binding '{key}'")
        for ref in refs:
            if ref not in sprites:
                errors.append(f"Visuals: missing sprite '{ref}'")
    for area in [*adventure.get("maps", []), *external_maps]:
        errors.extend(map_visual_errors(area, sprites, themes))
    return errors


def map_text_fields(area):
    fields = {f"map.{area['id']}.name"}
    for npc in area.get("npcs", []):
        fields.update(f"npc.{area['id']}.{npc['id']}.{key}" for key in ("name", "dialogue"))
    for shop in area.get("shops", []):
        prefix = f"shop.{area['id']}.{int(shop['x'])}.{int(shop['y'])}"
        fields.update(f"{prefix}.{key}" for key in ("name", "greeting") if key in shop)
    return fields


def map_translation_errors(manifest, external_maps):
    modules = manifest.get("modules", {})
    adventure = modules.get("adventure", {})
    available = {"en", *modules.get("presentation", {}).get("locales", {}).keys()}
    errors = []
    for area in [*adventure.get("maps", []), *external_maps]:
        fields = map_text_fields(area)
        for locale, translations in area.get("translations", {}).items():
            if locale not in available:
                errors.append(f"Presentation: unavailable map locale '{locale}'")
            for key in translations.keys() - fields:
                errors.append(f"Presentation: unknown map text '{key}'")
    return errors


def presentation_errors(manifest, external_maps=()):
    config = manifest.get("modules", {}).get("presentation")
    errors = map_translation_errors(manifest, external_maps)
    if config is None:
        return errors
    defaults = read_json(ROOT / "engine/presentation/ui_defaults.json")
    strings = read_json(ROOT / "engine/content/strings.json")
    locales = config.get("locales", {})
    locale = config.get("locale", "en")
    if locale != "en" and locale not in locales:
        errors.append(f"Presentation: unknown locale '{locale}'")
    available = {"en", *locales.keys()}
    modules = manifest.get("modules", {})
    party = modules.get("party", {})
    adventure = modules.get("adventure", {})
    fields = {f"attribute.{attribute['id']}.label" for attribute in party.get("attributes", [])}
    for job in party.get("classes", []):
        fields.update(f"class.{job['id']}.{key}" for key in ("name", "role"))
        fields.update(f"skill.{job['id']}.{skill['id']}.name" for skill in job["skills"])
    fields.update(f"enemy.{enemy['id']}.name" for enemy in adventure.get("enemies", []))
    for area in adventure.get("maps", []):
        fields.update(map_text_fields(area))
    fields.update(f"item.{item['id']}.name" for group in adventure.get("equipment_catalogs", []) for item in group)
    fields.update(f"item.{item['id']}.name" for item in adventure.get("consumables", []))
    for language in config.get("language_choices", {}):
        if language not in available:
            errors.append(f"Presentation: unavailable language choice '{language}'")
    for language, translations in config.get("content_locales", {}).items():
        if language not in available:
            errors.append(f"Presentation: unavailable content locale '{language}'")
        for key in translations:
            if key not in fields and not key.startswith("term."):
                errors.append(f"Presentation: unknown content text '{key}'")
    for language, translations in locales.items():
        for key, value in translations.items():
            if key not in strings:
                errors.append(f"Presentation: unknown text key '{key}'")
            elif sorted(re.findall(r"\{[0-9]+\}", value)) != sorted(re.findall(r"\{[0-9]+\}", strings[key])):
                errors.append(f"Presentation: placeholder mismatch for '{key}' in '{language}'")
    for category in ("colors", "font_sizes", "layout", "metrics"):
        for key in config.get(category, {}).keys() - defaults[category].keys():
            errors.append(f"Presentation: unknown {category} key '{key}'")
    regions = defaults["layout"] | config.get("layout", {})
    for key, (x, y, w, h) in regions.items():
        if w < 1 or h < 1 or x + w > 640 or y + h > 360:
            errors.append(f"Presentation: layout region '{key}' exceeds logical canvas")
    if regions["canvas"] != [0, 0, 640, 360]:
        errors.append("Presentation: logical canvas must be 640x360")
    return errors


def main():
    try:
        schema = read_package(ROOT / "schemas/game.schema.json", "$ref")
        Draft202012Validator.check_schema(schema)
    except (OSError, ValueError) as error:
        print(f"Schema error: {error}", file=sys.stderr)
        return 1
    validator = Draft202012Validator(schema)
    paths = sorted((ROOT / "games").glob("*/game.json"))
    if not paths:
        print("No game manifests found", file=sys.stderr)
        return 1
    seen = set()
    failed = False
    for path in paths:
        relative = path.relative_to(ROOT)
        try:
            manifest = read_package(path)
        except (OSError, ValueError) as error:
            print(f"{relative}: {error}", file=sys.stderr)
            failed = True
            continue
        errors = list(validator.iter_errors(manifest))
        for error in errors:
            print(f"{relative}: {error.json_path}: {error.message}", file=sys.stderr)
        if errors:
            failed = True
            continue
        try:
            external_maps = read_external_maps(path, manifest, schema)
        except (OSError, ValueError) as error:
            print(f"{relative}: {error}", file=sys.stderr)
            failed = True
            continue
        semantic_errors = (world_errors(manifest) + party_errors(manifest)
                           + adventure_errors(manifest, external_maps)
                           + visual_errors(manifest, external_maps)
                           + presentation_errors(manifest, external_maps))
        if semantic_errors:
            for error in semantic_errors:
                print(f"{relative}: {error}", file=sys.stderr)
            failed = True
            continue
        if manifest["id"] in seen:
            print(f"{relative}: duplicate game id {manifest['id']}", file=sys.stderr)
            failed = True
            continue
        seen.add(manifest["id"])
        print(f"Valid: {relative}")
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
