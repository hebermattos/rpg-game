# AGENTS.md

## Mission

Build a reusable, modular, data-driven 2D RPG engine for Android, inspired by classic 16-bit JRPG mechanics (notably Final Fantasy IV). Create original characters, narrative, visuals, maps and assets. The engine must support different games without significant changes to its core. World growth must be effectively unbounded: new cities, districts, shops, interiors, NPCs and quests must not require enlarging global manifests, global map limits or runtime memory proportional to total world size.

## Technology

- Godot 4 and GDScript (use the project/CI-pinned Godot version; currently 4.8 stable).
- JSON content and JSON Schema validation; Python authoring tools and tests (use the CI-pinned Python version).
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
- Shared inventory, equipment, consumables, experience and progression.
- NPCs, dialogue, quests and events.
- Economy, commerce, save/load.
- UI, controls, animation, audio and localization.

Keep gameplay logic independent of rendering/platform APIs and game-specific definitions. Never hard-code campaign rules, characters, story or setting in the engine.

### Module boundaries

- `engine/core/` bootstraps game packages, scenes and application lifecycle; `engine/world/` retains the small legacy world module.
- `engine/content/` resolves and validates packages and localization; it must not own gameplay state.
- `engine/adventure/` coordinates session lifecycle, maps, movement, encounters and interactions. Use shared map rules and stable IDs rather than assumptions about array order or demo map names.
- `engine/combat/` owns combat rules, enemy targeting, rewards and encounter-local effects. Combat emits presentation events; animations must never determine gameplay outcomes.
- `engine/party/` owns roster, progression, effective attributes, equipment, consumables and resource calculations. Do not mutate class templates or base attributes when applying temporary effects.
- `engine/economy/` owns wallet and merchant/treatment transactions. Keep economy services independent of map nodes and UI.
- `engine/presentation/` owns rendering, controls, animations, audio and localized display. Commands change authoritative gameplay state; UI reads it. Use the existing session-scoped events without nested gameplay commands, global mutable state or an unnecessary event bus.
- `games/<id>/` contains package-specific content. Test reusable behavior with alternate fixtures and do not make engine code depend on Last Adventure.

## Configuration

Externalize combat formulas, progression, attributes and limits, damage types/resistances, abilities/effects, characters/enemies, equipment and consumables, AI, rewards, maps/encounters, dialogue/quests, currencies/prices, UI, controls, difficulty and visual/audio assets. Validate configurations, document schema versions, provide defaults and actionable errors. Use stable IDs and validate references. Do not execute arbitrary code from imported content. Keep game configuration split by domain in package-relative JSON files (party, skills, maps, combat, visuals and other modules). The root game.json is an entry manifest; use the documented single-key $file reference syntax and validate the fully resolved configuration. Preserve compatibility with inline manifests and do not introduce external or unbounded includes. Keep schemas modular with local, bounded references; externalize UI text and configurable styling in the presentation package. Keep rendering components separate from gameplay state, and test reuse with alternate content fixtures rather than expanding the demo.

- Update both runtime GDScript validation and Python authoring validation when adding or changing a content rule. Update the relevant local schema, semantic cross-reference checks, package examples and tests together. Do not assume the runtime supports every JSON Schema keyword.
- Keep package IDs, map IDs, item IDs, class IDs, skill IDs, condition IDs and localization keys stable. Validate references, compatible targets and unique IDs, including inventory items across equipment and consumable catalogs. Identify records by ID, not by their order in a JSON array.
- Keep new world maps in independent, ID-addressed packages using `adventure.map_directory` and `<map_directory>/<map_id>/map.json` (ADR 0025). Each area owns its difficulty, local NPCs, merchant stock, encounters, transitions, translations and scoped visual assets (`art`, ADR 0026). Build local textures only on active-area changes, release the previous area textures, and keep shared hero/combat assets distinct. Validate local IDs and cross-references; never overwrite a shared ID. Resolve maps on demand, keep a bounded cache, and validate cross-area links offline and arrivals at runtime. Do not place a growing list of maps, NPCs or local text in the root manifest. Existing inline maps remain compatible; use globally unique stable map IDs.
- Respect the strict package-reader limits (currently 64 KiB per JSON file, 64 files, 512 KiB aggregate and 64 levels of nesting); check file and aggregate budgets before introducing new references or expanding large files. Consolidate or reorganize related data when useful. Use the bounded `visuals.sprite_groups` catalogs for large sprite sets, keeping the combined 512-sprite limit per shared or local catalog (ADRs 0024 and 0026). Apply these limits to each independently loaded content unit, not the entire world. Do not silently raise limits, remove validation or disable security checks to make new content fit. Any justified limit change must update both validators, boundary tests and documentation.
- Reject unsafe paths, circular/repeated references, invalid numbers, duplicate keys, missing assets and malformed content. Avoid expensive or unbounded work on user-supplied configuration.
- New UI text, content names and descriptions must be localized in English and Brazilian Portuguese in the demo, with a working fallback for packages that omit translations. Derive skill/item descriptions from the same configuration used by the rules, not hard-coded descriptions.

## Gameplay contracts

- Preserve the turn-based command model and its independent presentation snapshots until a different combat policy is explicitly introduced. Support the configured party and enemy limits (the demo uses four heroes, and the current combat supports up to nine enemies); test both single- and multi-target scenarios.
- Keep reusable damage, healing, shields, revival, buffs/debuffs and periodic damage composable. Use encounter-local actor slots and stable condition IDs, and follow the round clock, expiration, replacement/stacking, knockout and outcome ordering described in ADRs 0021–0022. Apply effects through the rules, not through sprites or animation callbacks.
- Temporary effect records must not modify base attributes or equipment or be persisted in saves; resulting HP/MP changes remain ordinary party resources. Periodic conditions can apply to both sides; different condition IDs may coexist. Preserve the distinction between true damage and mitigation-dependent damage and between direct actions and periodic ticks.
- Use the existing item effect and inventory services for healing, mana recovery, revival and condition removal (ADR 0023). New item/effect types should be generic and validated. Consumables cannot occupy equipment slots; purchases add inventory and item use removes one unit only on a valid, effective action. Battle item use consumes the acting hero's turn.
- Merchant stock and NPC interactions belong to map content. Keep equipment merchants separate from consumable merchants, validate stock references, preserve wallet/inventory bounds and reject ineffective or invalid transactions without charging or consuming items.
- Preserve Last Adventure's intended content unless the user requests a change: starter Fernbrook Village, Willowbrook City and its separate potion shop, data-defined characters, region levels and encounters. Keep campaign-specific balancing in `games/demo/`, not in the engine.

## Persistence and reliability

- Keep growing shared enemy, equipment, item and quest catalogs on the roadmap for bounded demand-loaded units. Store permanent map progress in the segmented v2 save format (ADR 0027); do not add a growing world-state list to the save header. Extend validated map records when introducing new persistent gameplay types. Preserve v1 import, immutable object hashes, mirrored copies, atomic header publication and validated previous-generation recovery. Run best-effort world-object maintenance only after a successful checkpoint (ADR 0028). Mark the complete verified primary, backup and active roots before deleting anything; use disk-backed marks, bounded deletion batches and strict slot-local path checks. Preserve unknown files and links, and defer sweeping when generation metadata, graph integrity or the header guard fails. Slot writes and maintenance assume one writer; do not add concurrent writers without synchronization. Full integrity verification scans committed progress without retaining a global encounter list; profile large worlds before claiming constant-time saves or loads.
- Preserve the versioned, package-scoped save contract. Only save from permitted exploration state; never persist transient combat status, an in-progress command or presentation state.
- Use atomic writes, validated previous-generation backups and safe primary/backup recovery (ADR 0020). Validate IDs, resources, numeric bounds, positions and equipment/consumable inventory on load; do not rotate a damaged primary over a valid backup.
- Treat failed operations as non-mutating for gameplay state unless a documented recovery behavior requires otherwise; localized error feedback is allowed. Maintain deterministic seeded encounter, reward and NPC tests; preserve RNG ownership and avoid unintentional extra random rolls.
- If a change breaks an existing package or save, document the impact and migration or recovery plan. Do not silently infer game state from missing fields. Treat compatibility exceptions explicitly rather than relying on them by default.

## Android and UX

Prioritize Android while preserving desktop portability. Work entirely offline; support touchscreen and different resolutions/aspect ratios. Optimize for entry-level and mid-range devices. Prefer 2D pixel art and allow each game to customize visuals. Preserve pause/resume and save reliability, including touch repeat cancellation, modal input locking and audio lifecycle. Keep explicit game exit available from the exploration party menu; confirm unsaved progress, never implicitly save or delete checkpoints, and drain retired audio before quitting. Keep exploration fullscreen controls usable on touch, NPC interactions deliberate, and menu, dialogue, combat and inventory controls readable across supported aspect ratios. Use configured layouts/themes and existing pixel-art atlases. Avoid per-frame resource creation, repeated full UI rebuilds during movement and excessive copies of large content; distinguish measured device performance from local operation-count tests. Use original, bounded, data-driven audio assets and preserve mutually exclusive title/exploration/battle playback. Profile on Android before claiming FPS, memory, battery or APK-size improvements.

## Development rules

- Write code, documentation, comments, identifiers, filenames and commits in English; discuss the project in Portuguese.
- Maintain appropriate automated tests, security, stability, performance and maintainability.
- Inspect current code and instructions; preserve existing functionality and avoid unrelated changes.
- Avoid unnecessary dependencies and proprietary assets without permission. Record asset provenance.
- Record significant architectural decisions in `docs/adr/` and update documentation for changed behavior.
- Never commit secrets, production signing keys, caches or generated builds. The explicitly public Android test-only signing key in config/android is the sole signing-key exception.
- Use incremental, functional, testable changes; do not implement future features before they are needed.
- Run available tests and report actual results, limitations, risks and decisions. Prioritize improvements by severity.
- Use `python tools/validate_content.py`, `python -m unittest discover -s tests -p 'test_*.py'`, the headless Godot import and relevant engine tests as local gates for gameplay/content changes. Run the complete CI-equivalent suite and demo smoke test when feasible; register new Godot tests in `.github/workflows/ci.yml`. Treat script/parse errors, unexpected nonzero exit codes and remaining ObjectDB/resource leak warnings as failures. Boot the configured main scene with the audio lifecycle smoke test; explicitly destroy test scenes and allow asynchronous mixer retirement before quitting. Verify audio release with weak references; do not mute audio or suppress leak warnings to pass tests. Test actual outcomes and regression cases, including invalid targets, item/wallet atomicity, defeated actors, round expiration, save/load, localization and alternate packages. Do not weaken tests simply to pass CI.
- For documentation-only changes, review the diff against the current repository and validate links/commands where applicable; do not claim unrun tests or device verification.

## Git workflow

- Commit changes directly to `main` without opening pull requests. Prefer atomic commits and respect repository protections.
- Run relevant local tests where available. Do not poll, inspect, rerun, or wait for GitHub Actions executions as part of routine implementation or merge work unless explicitly requested.
- Automatic CI runs tests on pushes to `main` and increments the game patch version after a successful current-revision test run; Android APK generation remains a separate manually dispatched workflow. Do not trigger it unless explicitly requested.
- Report any merge blocker instead of bypassing repository protections.
- Check the current remote `main` before publishing, preserve changes made by other contributors and automated version bumps, and use non-destructive fast-forward updates. Never manually increment the application version for routine changes; CI owns patch increments.

## Roadmap

The current demo has a working foundation, exploration, turn-based combat, classes/skills, progression, equipment/consumables, temporary effects, commerce, localized menus, local save/load and a manual Android APK workflow. This does not mean all P0–P5 features are complete. Use the roadmap to guide incremental work; confirm current code and ADRs before declaring any capability shipped.

- **P0 Foundation:** initial structure, modular architecture, configuration loading/validation, test infrastructure and CI.
- **P1 Exploration:** 2D maps, movement, collision, touchscreen, NPCs and transitions.
- **P2 Combat:** extend the playable turn-based foundation; enemy skill selection, additional conditions/resistances and ATB remain future work unless explicitly requested.
- **P3 RPG systems:** build on the implemented inventory/equipment/consumables, classes, dialogue, economy and save/load; extend quests, events and other RPG rules as needed.
- **P4 Authoring:** visual content editors, configuration management, game import/export and content validation.
- **P5 Distribution:** automated APK/AAB builds, Android optimization and independent game distribution.

Validate the engine with a small original demo, then a second game with different themes and rules that demonstrates engine reuse without significant core changes.

The fundamental goal is an engine for multiple RPGs, not a single RPG.
