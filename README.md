# Modular RPG Engine

A reusable, offline-first 2D RPG engine for Android, built with Godot 4 and GDScript.

## Status

P0 foundation: a bootable Godot project, versioned game manifests, offline runtime validation, authoring validation and automated tests. The demo starts with a four-hero party selection screen and eight configurable classes, followed by a small village, a clinic, the outskirts and a test battle. The original relic quest remains available as the legacy world module. Use the arrow keys, WASD or the on-screen directional buttons. Walk into marked doors to travel between maps, approach the doctor to open paid treatment, and walk around the outskirts to trigger random battles.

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
godot --headless --path . --script tests/test_package_reader.gd
godot --headless --path . --script tests/test_world.gd
godot --headless --path . --script tests/test_world_view.gd
godot --headless --path . --script tests/test_party.gd
godot --headless --path . --script tests/test_party_view.gd
godot --headless --path . --script tests/test_adventure.gd
godot --headless --path . --script tests/test_adventure_view.gd
godot --headless --path . --script tests/test_random_encounters.gd
godot --headless --path . --script tests/test_pixel_atlas.gd
godot --headless --path . --script tests/test_animation.gd
godot --headless --path . --script tests/test_skill_effects.gd
godot --headless --path . --script tests/test_polish.gd
godot --headless --path . --script tests/test_reuse.gd
godot --headless --path . --quit-after 5
```

## Repository layout

- `engine/core/`: reusable bootstrap.
- `engine/content/`: configuration loading and runtime validation.
- `engine/party/`: configurable party formation, class selection and roster state.
- `engine/adventure/`: connected maps, encounter and healing state, exploration UI.
- `engine/combat/`: minimal turn-based battle rules.
- `engine/presentation/`: cached pixel textures, configurable poses and combat playback.
- `games/demo/`: original example content and entry scene.
- `schemas/`: versioned JSON Schema definitions.
- `tests/`: runtime and authoring tests, including alternate content.
- `tools/`: authoring validation.
- `docs/adr/`: architecture decisions.

## Game packages

Create `games/<id>/game.json` using `schemas/game.schema.json`. Set a unique lowercase identifier, display title and supported schema version (currently 1). The optional modules object defaults to an empty object. Add a world module with a rows array to enable exploration. Rows must be rectangular (3–9 rows, 3–16 columns), with exactly one P (spawn), T (relic), and E (exit). Use # for walls and . for floor. Enter the relic tile to collect it, and the exit tile afterward to complete the quest. Copy or create an entry scene using the engine bootstrap script and point its manifest_path to the new package. Select that scene as the Godot project main scene to run the new game. No changes to the reusable bootstrap or loader are needed.

A game package may use inline values or explicit JSON references of the form `{"$file": "party/classes.json"}`. This exact single-key object may replace any value, including an array entry. References are always relative to the directory containing the root `game.json`, even from nested files. The package reader resolves references before validating the complete configuration against the resolved modular game schema. Inline v1 manifests remain compatible. Paths must use lowercase letters, digits, underscores or hyphens, directory separators and the `.json` suffix; absolute paths, traversal, symlinks, repeated references and cycles are rejected. Each file is limited to 64 KiB, and a package is limited to 64 JSON files, 512 KiB total and 64 levels of nesting. The runtime supports a documented subset of JSON Schema; the authoring validator checks all resolved bundled manifests against the complete resolved schema and rejects duplicate game IDs. Only trusted bundled schemas are loaded.

The demo package is organized by domain:

```text
games/demo/
  game.json                 # Metadata and root module references
  party/
    formation.json          # Party size, formation and defaults
    attributes.json         # Attribute definitions and bounds
    classes.json            # Classes and references to their skills
  skills/                   # One JSON file per class
  adventure/
    rules.json              # Starting area, economy and combat rules
  maps/                     # Village, clinic and outskirts; local events and encounters
  combat/
    enemies.json            # Enemy definitions, stats and rewards
  visuals/
    visuals.json            # Sprite mappings and references
    palette.json            # Color palette
    sprites.json            # Original pixel patterns
    themes.json             # Map themes
    animations.json         # Animation clips and walk frames
    effects.json            # Combat visual effects
  interface/                # Theme, font sizes, layout and settings
  locales/                  # English and Brazilian Portuguese UI/message catalogs
  world/
    legacy.json             # Legacy relic quest map
```

Edit the file corresponding to the intended feature. The engine still receives the same resolved module objects; no gameplay data changes are required when moving a value into a file.

### Party creation

Enable the optional `modules.party` configuration with party size (1–8), front-row size, duplicate-class policy, attribute definitions and limits, available class definitions, starting skill IDs/names, and default class IDs. The demo uses four heroes, two front-row and two back-row slots, and permits repeated classes. Attributes and skills are defined per class and validated against the game configuration. The selected party is carried into exploration in independent runtime snapshots. One starting ability per demo class is playable; equipment, row bonuses and the remaining skill definitions are not implemented yet.

### Linked maps, healing and combat

The optional adventure module requires a party module and defines maps, portal destinations, healers, enemies, starting gold and HP/combat attribute settings. Map tiles: # walls, . floor, P entry point, D portal, H healer, M encounter. Each D/H/M tile requires a corresponding event and portals must target a walkable floor or spawn tile. The three demo maps are Willowbrook Village, Village Clinic, and Willowbrook Outskirts. The doctor charges 10 gold per injured character, and healing is individual; full-health characters are not charged. HP and gold persist across transitions. Each living party member can attack or defend, then the enemy acts. A victory awards configurable gold. Fixed encounters remain supported and award gold once; random battles can recur. The outskirts has 5 safe steps after entry and after each victory, then a 15% chance per valid walking step. Its weighted enemy pool contains Mire Slime (50), Thorn Wolf (30) and Stone Beetle (20). The village and clinic have no random encounter table. Defeat allows restarting the adventure. The starter enemy and values are provisional; equipment and most named skills remain definitions only. There is no save/load yet.

### Original pixel-art themes

The optional adventure visuals pack contains a palette and original 16×16 pixel patterns, assembled into cached textures by the engine. Each map chooses its own theme, with floor variants, wall/roof, portal, healer and battle-floor sprites. Class and enemy sprite mappings are data-driven, with defaults for unknown classes and appearances. The party selection and HUD use these sprites, and combat displays each hero with active-turn highlighting. Pixel art uses nearest-neighbor sampling. All art was authored for this repository; no third-party assets are used. The optional `visuals.animation` object defines bounded animation clips with duration in milliseconds and evenly timed poses (offsets and vertical scale in percent of sprite dimensions, tint, opacity), plus per-sprite walk frame lists. The demo has alternating footsteps for all eight heroes, smooth grid movement, attack lunges, damage flashes, defense poses, and defeat animations for heroes and monsters. The battle renderer consumes ordered combat events, keeps a presentation-only HP snapshot, and blocks commands until playback finishes, including terminal victory/defeat. The battle rules still resolve immediately. Missing or disabled animation definitions preserve instant gameplay. Textures are cached and redraw processing stops when playback finishes. Enemies do not roam on the map. Directional sprite mappings optionally supply upward and right-facing art; the left view mirrors the right and downward uses the base art. The demo uses four directions and alternating steps, an idle clip, a clipped camera following interpolated grid positions, and configurable fade-in transitions between existing scenes. The D-pad supports press-and-hold repeat with a bounded interval. The landscape logical 640×360 view stays centered in expanded aspect-ratio space; the 56×56 logical D-pad targets are larger. Damage/healing amounts are shown at the impact point. Idle redraws run at a low eight ticks per second while active, and movement frame processing stops when idle.

### Class-specific combat effects and starting skills

The optional `combat` object on a class skill defines its kind (`damage` or `heal`), source attribute, flat bonus and uses per encounter. Damage uses the configured enemy defense, while healing automatically targets the living ally with the lowest HP fraction and caps at maximum HP; it cannot revive or consume a use when nobody is injured. The demo grants two uses per encounter of Heavy Strike, Judgment, Whirlwind Axe, Sneak Attack, Precise Shot, Fireball, Heal and Lament. Skills consume one turn and uses reset for each encounter. This is a small starting ability system, not a full mana or equipment system.

The optional `visuals.effects` pack maps class IDs, skill IDs and enemy appearances to named effects in `definitions`. Each effect references cached original pixel frames, a size and a playback mode (impact, projectile or aura). The renderer samples the ordered combat events to animate projectiles from the source to the target, impact sprites and healing auras. Skill effects override basic class effects; configurations without effects remain playable. The demo contains distinct effects for all eight classes and all three enemies.

### Lifecycle and reliability

The bootstrap pauses its scene tree on application backgrounding or focus loss, resumes only when both conditions clear, and cancels held movement. Party, combat, encounter and healing state are preserved in memory during suspension; process termination does not restore progress. Invalid packages show scrollable configuration errors instead of opening the game. The full integration test starts from party creation, exercises pause/focus transitions, camera bounds, touch repeat, random combat and paid clinic treatment, without changing gameplay content.

### Reusable presentation and localization

The optional `modules.presentation` configuration contains color tokens, font sizes, bounded logical layout rectangles, tile/button metrics, a locale and locale dictionaries. An optional `font_family` selects a platform font with Godot fallback. The demo uses `interface/` and `locales/`; set `locale` to `pt_br` to display Portuguese UI and gameplay messages. English remains the default, missing strings fall back to the engine's English catalog, and content names/roles remain in the game data. Placeholder indexes are validated; positions must fit the 640×360 canvas. Sprite internals and fallback geometry retain intrinsic dimensions rather than exposing every drawing constant.

The exploration, battle and contextual action views are separate components. Static map terrain and battle floor draw commands are cached; only the actor, camera transforms, combat effects and feedback update during movement or idle. The root `schemas/game.schema.json` now uses standard local `$ref` links to separate domain schemas. Both runtime and authoring validation resolve these trusted local files with the existing bounded reference reader before validation. No remote schema loading is allowed. The test-only reuse fixture has different IDs, attributes, party size, enemy appearance, locale and visual settings, and no pixel-art pack.

## Next milestone

Prioritize stability and real-device touchscreen verification without expanding the demo content. See [AGENTS.md](AGENTS.md) for the roadmap.

## Android APK

The Engine CI workflow runs only on pushes to the `main` branch, including merged pull requests. It validates game content and runs engine tests and a demo smoke test; it does not build APKs.

### One-time signing setup

Run the following on a developer-owned computer with JDK 17, GitHub CLI
(`gh auth login`) and repository secret permissions:

```sh
bash tools/setup_android_debug_signing.sh hebermattos/rpg-game
```

The script creates or reuses `~/.android/rpg-game-debug.keystore` (alias
`androiddebugkey`, standard testing password `android`) and sets the GitHub
repository secret `ANDROID_DEBUG_KEYSTORE_BASE64` without printing the key.
Keep a secure private backup of the keystore. The script refuses to replace
an existing signing secret. If you have the original installation's signing
keystore, use that same key instead of generating a new one, provided it has
the expected debug alias and passwords. Never commit or upload the keystore
as a build artifact. The workflow deliberately fails if the secret is absent. See [ADR 0009](docs/adr/0009-persistent-android-debug-signing.md) for the signing policy.

The workflow uses the same application ID and signing certificate on every
build, checks the final certificate against the restored key and derives the
APK version code from the configured base plus the manual workflow run number.
Do not decrease the base code or reset the workflow numbering. Reruns of the
same run retain the same code. For a local build, configure the same debug
keystore in Godot Editor Settings and avoid lowering the installed version code.

### Build and install

To generate a debug-signed Android APK, open **Actions → Android APK (Manual) → Run workflow**, select the `main` branch, and start the workflow. The separate manual workflow installs the matching Godot export templates and Android SDK, exports the APK and verifies its signature. It never runs automatically, and its job is restricted to `main`.

Download the `ember-vale-android-debug` artifact from the successful manual workflow run in the repository Actions tab, unzip it and install `ember-vale-debug.apk` on Android. Artifacts are retained for 14 days. Debug signing is for testing, not Play Store distribution. Older APKs built before persistent signing may have different signing certificates.
If the original key is unavailable, Android cannot update that installation in place.
Back up any important app data before uninstalling the old app once and installing
the first APK signed by the persistent key. Future builds using that key can update
in place. Uninstalling removes local application data.

For a local build, install the Godot 4.8 export templates, JDK 17, and Android SDK (platform 36 and build tools 36.1.0); configure Java and Android SDK paths in Godot Editor Settings, then run:

```sh
mkdir -p build
godot --headless --path . --export-debug Android build/ember-vale-debug.apk
```

The Android export preset includes all nested game JSON configuration files, engine presentation defaults, text catalogs and schemas, targets ARM and x86_64 Android devices, and uses the original demo's package identifier.

### Content safety and resource limits

Content must be strict UTF-8 JSON: duplicate object keys, trailing commas,
unescaped control characters, NUL, unpaired surrogates and non-finite or
out-of-range numbers are rejected. Numbers must have magnitude no greater than
9,007,199,254,740,991. Files are limited to 64 KiB, expanded packages to
512 KiB and 64 files, and nesting to 64 levels. Dynamic dictionaries have
schema-defined entry and key limits (see `schemas/`); IDs must match the
entire identifier pattern. Runtime structural validation reports up to 64
errors per pass. The packaged schema is cached until process restart.
See [ADR 0007](docs/adr/0007-content-hardening-and-resource-reuse.md) for
the rationale, resource sharing and remaining audit items.

### Verified build tools and Android performance baseline

The workflows pin the Godot editor and export-template SHA-512 checksums and
all GitHub Action commit revisions. Downloads must match both the committed
digest and the official release checksum list before extraction. See
[ADR 0008](docs/adr/0008-build-integrity-and-android-profiling.md) for provenance
and remaining supply-chain limits.

Use `tools/profile_android.py` on a host with ADB to record process-cold
startup time or sampled memory on an installed game. Follow the
[Android profiling guide](docs/android-profiling.md) for reproducible device
measurements, including separate frame profiling. Device profiling is manual;
automatic CI remains test-only.


### Game version in debug builds

Set the game version in `project.godot` under `application/config/version`.
Keep Android's `version/name` export override empty so the APK uses the same
version. The debug export and local editor run display a small version label
in the bottom-right corner throughout the game. Release exports do not
create this label. The Android integer `version/code` is managed separately
and must increase when publishing a new release.
