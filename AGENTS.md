# AGENTS.md

## Mission

Build a reusable, modular, data-driven 2D RPG engine for Android, inspired by classic 16-bit JRPG mechanics (notably Final Fantasy IV). Create original characters, narrative, visuals, maps and assets. The engine must support different games without significant changes to its core.

## Technology

- Godot 4 and GDScript.
- JSON content and JSON Schema validation.
- GitHub and GitHub Actions for version control, testing and builds.
- Android SDK for distribution; SQLite only when structured persistence warrants it.
- Prefer free, open-source tools and offline runtime operation. Avoid mandatory external services.

## Architecture

Apply clean code, SOLID where useful, high cohesion, low coupling, separation of concerns and composition over inheritance. Separate engine from game content. Use explicit contracts and events and documented extension points for modules/plugins. Version configurations and preserve compatibility. Avoid premature abstraction.

Modules must be independently configurable, enableable, disableable or extensible where applicable:

- World exploration, movement, collision and transitions.
- Turn-based combat and Active Time Battle (ATB).
- Characters, parties, races, classes and attributes.
- Skills, magic, effects, conditions, enemy AI.
- Inventory, equipment, experience and progression.
- NPCs, dialogue, quests and events.
- Economy, commerce, save/load.
- UI, controls, animation, audio and localization.

Keep gameplay logic independent of rendering/platform APIs and game-specific definitions. Never hard-code campaign rules, characters, story or setting in the engine.

## Configuration

Externalize combat formulas, progression, attributes and limits, damage types/resistances, abilities/effects, characters/enemies, equipment, AI, rewards, maps/encounters, dialogue/quests, currencies/prices, UI, controls, difficulty and visual/audio assets. Validate configurations, document schema versions, provide defaults and actionable errors. Use stable IDs and validate references. Do not execute arbitrary code from imported content. Keep game configuration split by domain in package-relative JSON files (party, skills, maps, combat, visuals and other modules). The root game.json is an entry manifest; use the documented single-key $file reference syntax and validate the fully resolved configuration. Preserve compatibility with inline manifests and do not introduce external or unbounded includes. Keep schemas modular with local, bounded references; externalize UI text and configurable styling in the presentation package. Keep rendering components separate from gameplay state, and test reuse with alternate content fixtures rather than expanding the demo.

## Android and UX

Prioritize Android while preserving desktop portability. Work entirely offline; support touchscreen and different resolutions/aspect ratios. Optimize for entry-level and mid-range devices. Prefer 2D pixel art and allow each game to customize visuals. Handle pause/resume and save reliability as those features are developed.

## Development rules

- Write code, documentation, comments, identifiers, filenames and commits in English; discuss the project in Portuguese.
- Maintain appropriate automated tests, security, stability, performance and maintainability.
- Inspect current code and instructions; preserve existing functionality and avoid unrelated changes.
- Avoid unnecessary dependencies and proprietary assets without permission. Record asset provenance.
- Record significant architectural decisions in `docs/adr/` and update documentation for changed behavior.
- Never commit secrets, production signing keys, caches or generated builds. The explicitly public Android test-only signing key in config/android is the sole signing-key exception.
- Use incremental, functional, testable changes; do not implement future features before they are needed.
- Run available tests and report actual results, limitations, risks and decisions. Prioritize improvements by severity.

## Git workflow

- Commit changes directly to `main` without opening pull requests. Prefer atomic commits and respect repository protections.
- Run relevant local tests where available. Do not poll, inspect, rerun, or wait for GitHub Actions executions as part of routine implementation or merge work unless explicitly requested.
- Automatic CI runs tests on pushes to `main` and increments the game patch version after a successful current-revision test run; Android APK generation remains a separate manually dispatched workflow. Do not trigger it unless explicitly requested.
- Report any merge blocker instead of bypassing repository protections.

## Roadmap

- **P0 Foundation:** initial structure, modular architecture, configuration loading/validation, test infrastructure and CI.
- **P1 Exploration:** 2D maps, movement, collision, touchscreen, NPCs and transitions.
- **P2 Combat:** turns, parties, enemies/AI, abilities, damage/effects, rewards and experience.
- **P3 RPG systems:** inventory/equipment, magic/classes, quests/dialogue, economy and save/load.
- **P4 Authoring:** visual content editors, configuration management, game import/export and content validation.
- **P5 Distribution:** automated APK/AAB builds, Android optimization and independent game distribution.

Validate the engine with a small original demo, then a second game with different themes and rules that demonstrates engine reuse without significant core changes.

The fundamental goal is an engine for multiple RPGs, not a single RPG.
