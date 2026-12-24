# Modular RPG Engine

A reusable, offline-first 2D RPG engine for Android, built with Godot 4 and GDScript.

## Status

P0 foundation: a bootable Godot project, versioned game manifests, offline runtime validation, authoring validation and automated tests. The demo currently displays its configured title and startup status; gameplay is not implemented.

## Requirements

- Godot 4.8 stable (standard edition).
- Python 3.12+ and pip for authoring validation/tests.

## Run

Open `project.godot` in Godot and run the project, or launch:

```sh
godot --path .
```

## Test

```sh
python -m pip install -r tools/requirements.txt
python tools/validate_content.py
python -m unittest discover -s tests -p 'test_*.py'
godot --headless --path . --editor --import --quit
godot --headless --path . --script tests/test_manifest.gd
godot --headless --path . --quit-after 5
```

## Repository layout

- `engine/core/`: reusable bootstrap.
- `engine/content/`: configuration loading and runtime validation.
- `games/demo/`: original example content and entry scene.
- `schemas/`: versioned JSON Schema definitions.
- `tests/`: runtime and authoring tests, including alternate content.
- `tools/`: authoring validation.
- `docs/adr/`: architecture decisions.

## Game packages

Create `games/<id>/game.json` using `schemas/game.schema.json`. Set a unique lowercase identifier, display title and supported schema version (currently 1). The optional modules object defaults to an empty object; gameplay modules will be introduced incrementally. Copy or create an entry scene using the engine bootstrap script and point its manifest_path to the new package. Select that scene as the Godot project main scene to run the new game. No changes to the reusable bootstrap or loader are needed.

Manifest JSON is limited to 64 KiB. The runtime supports a documented subset of JSON Schema; the authoring validator checks all bundled manifests against the complete schema and rejects duplicate game IDs. Only trusted bundled schemas are loaded.

## Next milestone

P1: tile-map exploration, movement, collision, touchscreen, NPCs and map transitions. See [AGENTS.md](AGENTS.md) for the roadmap.
