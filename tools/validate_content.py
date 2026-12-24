"""Validate every bundled game manifest using JSON Schema Draft 2020-12."""
import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]


def reject_constant(value):
    raise ValueError(f"Invalid JSON constant: {value}")


def read_json(path):
    if path.stat().st_size > 65536:
        raise ValueError("File exceeds 65536 bytes")
    return json.loads(path.read_text(encoding="utf-8"), parse_constant=reject_constant)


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


def main():
    try:
        schema = read_json(ROOT / "schemas/game.schema.json")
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
            manifest = read_json(path)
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
        semantic_errors = world_errors(manifest)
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
