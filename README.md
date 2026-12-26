# Modular RPG Engine

A reusable, offline-first 2D RPG engine for Android, built with Godot 4 and GDScript.

## Status

P0 foundation: a bootable Godot project, versioned game manifests, offline runtime validation, authoring validation and automated tests. The demo, **Last Adventure**, starts with an illustrated title screen (New game / Load game), followed by an English/Portuguese language choice and a four-hero party selection screen with eight configurable classes, followed by Fernbrook Village, Ember Isle, a fortified city district, a clinic, an equipment shop and wilderness battles. The original relic quest remains available as the legacy world module. Use the arrow keys, WASD or the on-screen directional buttons. Walk into marked doors to travel between maps, approach the doctor to open paid treatment, and walk through the forest, plains or outskirts to trigger random battles.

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
godot --headless --path . --script tests/test_save_game.gd
godot --headless --path . --script tests/test_adventure.gd
godot --headless --path . --script tests/test_island.gd
godot --headless --path . --script tests/test_adventure_view.gd
godot --headless --path . --script tests/test_exploration_menu.gd
godot --headless --path . --script tests/test_exit_game.gd
godot --headless --path . --script tests/test_random_encounters.gd
godot --headless --path . --script tests/test_pixel_atlas.gd
godot --headless --path . --script tests/test_animation.gd
godot --headless --path . --script tests/test_skill_effects.gd
godot --headless --path . --script tests/test_battle_modifiers.gd
godot --headless --path . --script tests/test_periodic_damage.gd
godot --headless --path . --script tests/test_consumables.gd
godot --headless --path . --script tests/test_polish.gd
godot --headless --path . --script tests/test_reuse.gd
godot --headless --verbose --path . --script tests/test_audio_lifecycle.gd
```

## Repository layout

- `engine/core/`: reusable bootstrap.
- `engine/content/`: configuration loading and runtime validation.
- `engine/party/`: configurable party formation, class selection and roster state.
- `engine/adventure/`: connected maps, shared terrain rules, semantic validation, encounters, roaming NPCs, services and exploration UI.
- `engine/combat/`: turn-based battle rules and independent enemy target policy.
- `engine/economy/`: session-local trade, wallet and treatment services.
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
  maps/                     # Existing inline maps (legacy-compatible)
  areas/                    # New independently loaded map packages
  combat/
    enemies.json            # Enemy definitions, stats and rewards
  visuals/
    visuals.json            # Sprite mappings and references
    palette.json            # Color palette
    sprites.json            # Terrain, buildings, props and NPC pixel patterns
    sprites_heroes.json     # Hero poses and walking frames
    sprites_enemies.json    # Enemy pixel patterns
    sprites_effects.json    # Combat effect frames
    themes.json             # Map themes
    animations.json         # Animation clips and walk frames
    effects.json            # Combat visual effects
  interface/                # Theme, font sizes, layout and settings
  locales/                  # English and Brazilian Portuguese UI/message catalogs
  world/
    legacy.json             # Legacy relic quest map
```

Edit the file corresponding to the intended feature. For regular root-manifest references, the engine still receives the same resolved module objects; no gameplay data changes are required when moving a value into a file. Independent world areas use the on-demand mechanism described below.


### Expanding the world

The optional `modules.adventure.map_directory` enables an unlimited-by-schema
collection of independent map packages, addressed by globally unique map IDs.
The demo uses `areas`. Add a city, district, shop, clinic, dungeon or interior
as its own directory without registering it in the root manifest:

```text
games/demo/areas/
  new_city/
    map.json
    terrain.json          # Optional bounded local $file reference
  new_city_inn/
    map.json
```

A minimal map entry is:

```json
{
  "id": "new_city",
  "name": "New City",
  "zone_level": 5,
  "rows": ["#####", "#P..#", "#####"],
  "portals": [],
  "healers": [],
  "encounters": [],
  "translations": {
    "pt_br": {"map.new_city.name": "Nova Cidade"}
  }
}
```

Connect maps using existing portal or edge-exit definitions with the destination
map ID and arrival coordinates. IDs must match directory names. Every external
map requires a difficulty level within character progression bounds; terrain
may override it. NPCs, shops, encounters, and local
translations belong to their own area. Map text uses the existing
`map.<id>.name`, `npc.<map-id>.<npc-id>.name/dialogue` and
`shop.<map-id>.<x>.<y>.name/greeting` keys inside the area's
`translations` dictionary, not the shared locale file. Missing translations
fall back to the authored content. Any `$file` references inside an independent
map package are relative to that area's directory.

The original `maps` list and zone groups remain supported for existing content
and may link to independent maps. New packages can omit inline maps entirely.
The runtime resolves the starting/current area and requested destinations by
ID, not by scanning a world index. It keeps at most four external map
definitions in its LRU cache plus a pinned active map. Portal labels may read
neighboring definitions as needed. Invalid or missing destinations leave the
party in its original position. The Python content validator checks all
external packages and cross-map references before publication, including
unvisited maps.

The existing 64 KiB/file, 64 files, 512 KiB and nesting limits apply separately
to the shared manifest and each area's package. There is no fixed world-wide
map count in this mode. The existing map-size, per-map event and NPC limits
still apply. Geographic growth is achieved through connected districts and
interiors, not one enormous grid. Area-specific art and permanent fixed-encounter
progress use independent storage as described below. Shared hero, enemy,
equipment and item catalogs are still bounded; additional shared catalog
partitioning will be needed for massive growth in unique combat content. No
Android device memory or loading-time benchmark is claimed.

### Map-local pixel art

Add optional `art` to any map, including an independent area package. It
accepts a local `palette`, `sprites`, optional `sprite_groups` and optional
`themes`, using the same 16×16 pixel format as the shared visual catalog.
For an independent map, authors can reference a local `art.json` and further
local sprite-group files with the usual bounded `$file` syntax. For example:

```json
"art": {"$file": "art.json"}
```

Map terrain, layers, portals, shops, NPCs and local themes can reference both
shared and area-local sprite IDs. Local themes can mix the two catalogs; local
sprites and themes cannot overwrite shared IDs. Different areas may reuse
the same local ID with independent pixel patterns and palettes. Each map-local
catalog has its own 512-sprite aggregate limit (and up to eight optional groups).
There is no world-wide limit on the number of scoped sprites.

The shared atlas remains resident for common hero and combat art. The active
map's textures are constructed once on entry and dropped on exit; inactive
definitions are kept only within the bounded map cache. Portal-name lookups
do not create textures. The demo's city potion-shop sign uses local art; the
original pixels and palette colors have not changed. See
[ADR 0026](docs/adr/0026-scoped-area-visuals.md).


### Party creation

Enable the optional `modules.party` configuration with party size (1–8), front-row size, duplicate-class policy, attribute definitions and limits, available class definitions, starting skill IDs/names, and default class IDs. The demo uses four heroes, two front-row and two back-row slots, and permits repeated classes. Attributes and skills are defined per class and validated against the game configuration. The selected party is carried into exploration in independent runtime snapshots. The eight demo classes have ten skills each, with one starting ability and additional abilities unlocked through level 50. The party builder displays a portrait for every selected hero, front/back position, class selector, base attributes, and a scrollable list of all class skills with an explicit unlock-level line, locked/unlocked status, MP cost or per-battle uses, effect formula and targets. Status reflects the actual hero level in the character details and battle tooltip, and level one during party creation.

### Linked maps, healing and combat

The optional adventure module requires a party module and defines maps, portal destinations, healers, enemies, starting gold and HP/combat attribute settings. Reserved map tiles: # walls, . floor, P entry point, D portal, H healer, M encounter, S shop. Event tiles require corresponding definitions; portals target walkable ordinary terrain or a spawn. Maps may additionally define lowercase terrain symbols. The demo starts inside Fernbrook Village (level 1), with a paid healer and open edges leading to Ember Isle. Enter the village or northeastern Willowbrook City by walking onto its distinct overworld icon. The city leads to the existing market district, clinic, equipment shop and outskirts. Fernbrook’s healer is inside the left cottage; use the door and walk next to the doctor and press Action, then exit through the interior door. The city clinic also keeps its doctor indoors. Both doctors charge 10 gold per injured character, and healing is individual; full-health characters are not charged. HP and gold persist across transitions. Each living party member can attack or defend, then each surviving enemy acts. Victory requires defeating the entire formation and awards the sum of its configured gold and XP. Fixed encounters remain supported and award gold once; random battles can recur. The outskirts has 5 safe steps after entry and after each victory, then a 15% chance per valid walking step. Its weighted enemy pool includes the original three monsters and additional level-2 formations. The city district and clinic have no random encounter table. Island wilderness rolls a 9% encounter chance after five eligible grace steps, including roads and beaches; only settlement maps and indoor services are encounter-free. Defeat allows restarting the adventure. The starter enemy values and skill balance remain provisional.

Random encounter pool entries may specify `min_zone_level` (default 1) and `allies` (up to eight enemy IDs, including repeated IDs). The primary enemy and allies form a single weighted encounter of up to nine monsters. Entries below the required zone level are excluded before the weighted roll. Enemy definitions optionally specify a nonpositive `level_offset` (default 0), applied to the area level before stat scaling and clamped to level 1. The demo has 24 monsters (12 original entries and 12 additional species introduced across zone levels 1–3); forest formations contain up to three, plains up to four, and mountain formations up to nine weaker swarm members. Each enemy has independent HP and a stable battle slot; players select targets with the battle selector, and the next living target is selected automatically after a kill. The expanded bestiary adds four new encounter leaders per area tier: moss toad, briar imp, bark crawler and duskmoth in the forest; tusk boar, sand scorpion, reed serpent and wind harpy in the plains and city outskirts; granite golem, frost wisp, cliff drake and ash spider in the mountains. Lower-tier encounters remain eligible in higher zones. Existing single-enemy tables and fixed encounters retain their behavior. Open Menu during exploration to inspect the party, manage equipment, save the current adventure, return to the title screen, or exit the game.

### Roaming NPCs

Maps can define up to 16 optional `npcs`. Each has a stable map-local ID, name,
dialogue, optional atlas sprite and either a `spawn` cell or an existing
two-to-32-cell legacy `route`. New NPCs with a spawn choose a random free
adjacent walkable tile every configured interval and explore their connected
area. They never occupy event tiles, the player spawn or edge exits, and never
move onto occupied cells. If no eligible direction exists, they wait. Existing
route-based packages retain their fixed patrol behavior. Duplicate initial
cells and invalid or isolated wandering spawns are rejected. Stand adjacent to an NPC, face them and press Action to read a short message in a centered speech bubble over the map.
A fresh key press or tap anywhere closes the message without requiring a choice. NPCs move on the configured map
`npc_step_interval_ms` (1200 by default; 3000 in the demo settlements); patrols pause while menus, battles or
service screens or dialogue bubbles are open. NPC positions are transient and reset on map entry
or load. Translate names and dialogue with
`npc.<map-id>.<npc-id>.name` and `npc.<map-id>.<npc-id>.dialogue`.
The demo defines two original villagers in Fernbrook Village.

### Merchant NPCs

A shop event occupies its existing S tile and displays a configurable original NPC sprite.
Face the adjacent merchant and press Action to open a localized greeting with Yes and No choices. Yes opens
the existing buying and selling interface; No closes the dialogue without moving the
party or changing its gold or inventory. Stock browsing and transactions are blocked
until the greeting is accepted. The optional shop `sprite` references an atlas entry;
a neutral NPC marker is drawn without artwork. An optional `greeting` overrides the
localized default (up to 80 characters). Translate shop names and greetings using
`shop.<map-id>.<x>.<y>.name` and `shop.<map-id>.<x>.<y>.greeting` content keys.
The original demo merchant sprite is stored in the demo pixel-art JSON.

### Original pixel-art themes

The optional adventure visuals pack contains a palette and original 16×16 pixel patterns, assembled into cached textures by the engine. Keep a primary `sprites` dictionary and optionally add up to eight `sprite_groups` dictionaries, either inline or as package-relative `$file` references. All groups share a single namespace and the original combined limit of 512 sprites. Duplicate IDs, invalid pixel patterns and missing references are rejected before texture creation. The loader normalizes the groups into one catalog, so flat packages remain compatible and renderers do not need to know about file boundaries. Each map chooses its own theme, with floor variants, wall/roof, portal, healer and battle-floor sprites. Class and enemy sprite mappings are data-driven, with defaults for unknown classes and appearances. The party selection and HUD use these sprites, and combat displays each hero with active-turn highlighting. Pixel art uses nearest-neighbor sampling. All art was authored for this repository; no third-party assets are used. The optional `visuals.animation` object defines bounded animation clips with duration in milliseconds and evenly timed poses (offsets and vertical scale in percent of sprite dimensions, tint, opacity), plus per-sprite walk frame lists. The demo has alternating footsteps for all eight heroes, smooth grid movement, attack lunges, damage flashes, defense poses, and defeat animations for heroes and monsters. The battle renderer consumes ordered combat events, keeps a presentation-only HP snapshot, and blocks commands until playback finishes, including terminal victory/defeat. The battle rules still resolve immediately. Missing or disabled animation definitions preserve instant gameplay. Textures are cached and redraw processing stops when playback finishes. Enemies do not roam on the map. Directional sprite mappings optionally supply upward and right-facing art; the left view mirrors the right and downward uses the base art. The demo uses four directions and alternating steps, an idle clip, a clipped camera following interpolated grid positions, and configurable fade-in transitions between existing scenes. The D-pad supports press-and-hold repeat with a bounded interval. Configure walking animation duration in `games/demo/visuals/animations.json` at `clips.walk.duration_ms` (350 ms in the demo). Higher values slow the visual step and are supplied to the touch-repeat controller; NPC step intervals remain independently configurable per map. The translucent Action button is anchored to the bottom-left of fullscreen exploration, opposite the D-pad; E, Enter and Space perform the same action on a keyboard. The title, party and contextual screens retain the centered 640×360 canvas. Fullscreen exploration expands the map to the actual viewport, with edge-aligned translucent 56×56 D-pad targets. Damage/healing amounts are shown at the impact point. Idle redraws run at a low eight ticks per second while active, and movement frame processing stops when idle.

The starting village uses original multi-tile cottages, connected dirt paths, flowers, herbs and stones defined in the map layers. Their pixel patterns are consolidated in `games/demo/visuals/sprites.json`. Terrain textures fill the entire tile without grid gaps, with deterministic coordinate-based floor variation and soft actor shadows. Decorative layers do not change collision or interaction rules.

The eight original hero classes have individually shaded equipment and silhouettes, with 72 pixel patterns covering standing and alternating footsteps in downward, upward and rightward directions (left is mirrored). The twenty-four enemy sprites (including original palette variants and twelve additional silhouettes) and four existing service/roaming NPC sprites use the same original palette. Sprite IDs, dimensions, animation mappings and gameplay definitions remain unchanged.

### Class-specific combat effects and starting skills

The optional `combat` object on a class skill defines its kind (`damage`, `heal`, `buff`, `debuff` or `damage_over_time`), source attribute, flat bonus and uses per encounter. Damage uses the configured enemy defense, while healing automatically targets the living ally with the lowest HP fraction and caps at maximum HP; it cannot revive or consume a use when nobody is injured. The demo uses mana costs for its 80 skills; packages without MP costs use per-encounter usage limits. Explicit effects may combine damage, healing, shield absorption and revival with configurable targets, multipliers and hit counts. Skills consume one turn. Skill descriptions are generated from these rules rather than inferred from skill names, and are available in the party builder, character details and battle tooltips.

#### Temporary combat modifiers

Skills may also declare a standalone or combined modifier effect, for example:

```json
{"type": "buff", "target": "all_allies", "stat": "attack", "percent": 25, "rounds": 3}
```

Use `buff` for `self` or `all_allies`, or `debuff` for `enemy` or `all_enemies`. Supported stats are `attack` (outgoing damage), `defense` (damage resistance), and `healing` (restoration power). Percentages range from 1 to 75, and durations from 1 to 10 rounds. The round in which an effect is cast counts toward its duration; timers decrease after the enemy phase. Recasting the same type/stat replaces its value and duration, while opposite effects cancel additively. Attack and defense factors combine multiplicatively; true damage ignores defense modifiers, and defense applies before defend and shield absorption. Healing modifiers also affect revival HP, not shields. Effects clear on defeat of their target and when a new encounter begins. Status abbreviations show the direction and remaining rounds in combat; skill descriptions expose magnitude and duration. Enemy action AI still uses basic attacks; active enemy skill casting is not implemented.


#### Damage over time

A skill may apply a condition with an arbitrary package-defined ID:

```json
{"type": "damage_over_time", "target": "enemy", "condition": "poison", "attribute": "agility", "bonus": 10, "multiplier": 0.35, "rounds": 3}
```

The amount per tick is snapshotted from the same attribute/bonus/multiplier formula as other effects (minimum 1 HP). The target may be `enemy` or `all_enemies`. After the enemy phase, every active condition deals its damage, including on the round it was applied, then its timer decreases. Durations range from 1 to 10 rounds. Reapplication of the same condition to the same actor replaces damage and duration; different condition IDs stack independently. Ticks bypass armor, defend, shield absorption, formation and attack/defense modifiers. They do not consume an additional turn, and can defeat either side. If both sides are defeated during the same periodic phase, the party loses. If the party is defeated before that phase, it does not run. Conditions clear on knockout and encounter reset, and cannot affect exploration or saved attributes.

Enemy templates may declare an optional `on_hit_damage_over_time` object, for example `{"condition":"poison","attack_percent":20,"rounds":2}`. A damaging basic attack applies it to a surviving target (fully absorbed hits do not apply it); each tick is the configured percentage of the scaled enemy attack, rounded and clamped to at least 1 HP. The demo includes poison, burn and bleeding with player skills and venomous enemy attacks. Set localized condition names and short labels using content keys `term.condition.<id>` and `term.condition_short.<id>`. This keeps condition IDs and balancing independent of engine code.


The optional `visuals.effects` pack maps class IDs, skill IDs and enemy appearances to named effects in `definitions`. Each effect references cached original pixel frames, a size and a playback mode (impact, projectile or aura). The renderer samples the ordered combat events to animate projectiles from the source to the target, impact sprites and healing auras. Skill effects override basic class effects; configurations without effects remain playable. The demo contains distinct effects for all eight classes; the twenty-four enemy appearances share three original enemy effects.

### Consumables and potion shops

Game packages may define an optional `adventure.consumables` array with unique item IDs (shared across equipment and consumables), name, type `consumable`, purchase and resale prices, and an effect. Supported effects are `heal`, `restore_mp`, and `revive` with a fixed positive `amount`, or `cleanse` with a package-defined `condition` ID. Items restore up to the target's missing resource; revival targets only defeated allies. Cleansing requires the matching active periodic condition in combat.

A shop with `kind: "consumables"` and explicit stock sells items into the existing shared inventory, without requiring a selected equipment wearer. Default equipment shops remain equipment-only, including automatic stock. Both shops reject cross-category transactions. Item IDs and stock references are validated; resale cannot exceed purchase price. Buying or selling changes the wallet once. Inventory uses the existing save format, so existing saves need no migration. Players may select a hero's Items page in the exploration menu or select Items and a target during battle. Battle use consumes the acting hero's turn. Invalid, empty-stock or ineffective use consumes neither item nor turn. Periodic conditions are encounter-local; remedies act only during combat. The original demo's Willowbrook City contains the apothecary, not the starting village; a doorway and original potion-icon tile identify the shop.

### Lifecycle and reliability

The bootstrap pauses its scene tree on application backgrounding or focus loss, resumes only when both conditions clear, and cancels held movement. Party, combat, encounter and healing state are preserved in memory during suspension; process termination preserves the last explicitly saved progress, which can be restored using Load game. Invalid packages show scrollable configuration errors instead of opening the game. The full integration test starts from party creation, exercises pause/focus transitions, camera bounds, touch repeat, random combat and paid clinic treatment, without changing gameplay content.

### Reusable presentation and localization

The optional `modules.presentation` configuration contains color tokens, font sizes, bounded logical layout rectangles, tile/button metrics, a locale and locale dictionaries. An optional `font_family` selects a platform font with Godot fallback. The demo uses `interface/` and `locales/`; set `locale` to `pt_br` to display Portuguese UI and gameplay messages. English remains the default, missing strings fall back to the engine's English catalog, and content names/roles remain in the game data. Placeholder indexes are validated; positions must fit the 640×360 canvas. Sprite internals and fallback geometry retain intrinsic dimensions rather than exposing every drawing constant.

The exploration, battle and contextual action views are separate components. Static map terrain and battle floor draw commands are cached; only the actor, camera transforms, combat effects and feedback update during movement or idle. The root `schemas/game.schema.json` now uses standard local `$ref` links to separate domain schemas. Both runtime and authoring validation resolve these trusted local files with the existing bounded reference reader before validation. No remote schema loading is allowed. The test-only reuse fixture has different IDs, attributes, party size, enemy appearance, locale and visual settings, and no pixel-art pack.

## Next milestone

Prioritize stability and real-device touchscreen verification without expanding the demo content. See [AGENTS.md](AGENTS.md) for the roadmap.

## Android APK

The Engine CI workflow runs only on pushes to the `main` branch, including merged pull requests. It validates game content and runs engine tests and a demo smoke test, then publishes the next patch version for the tested main revision. It does not build APKs.

The demo is named **Last Adventure** in the Godot project, in-game and on Android. Its game manifest ID is `last_adventure` and its Android application ID is `com.hebermattos.lastadventure`. Earlier development builds with the legacy package ID are separate Android installations; their save files are not migrated. On desktop the window title follows the loaded game manifest.

### Public test signing

The manual workflow decodes the fixed PKCS12 test keystore from
`config/android/debug-keystore.base64` (alias `androiddebugkey`, password
`android`). No GitHub secret is required. This key is public and must never
be used for production. Do not regenerate it between test builds.
For local testing, decode it with:

```sh
base64 --decode config/android/debug-keystore.base64 > ~/.android/rpg-game-debug.keystore
```

The workflow uses the same application ID and signing certificate on every
build, checks the final certificate against the restored key and derives the
APK version code from the configured base plus the manual workflow run number.
Do not decrease the base code or reset the workflow numbering. Reruns of the
same run retain the same code. For a local build, configure the same debug
keystore in Godot Editor Settings and avoid lowering the installed version code.

### Build and install

To generate a debug-signed Android APK, open **Actions → Android APK (Manual) → Run workflow**, select the `main` branch, and start the workflow. The separate manual workflow installs the matching Godot export templates and Android SDK, exports the APK and verifies its signature. It never runs automatically, and its job is restricted to `main`.

Download the `last-adventure-android-debug-v<version>` artifact from the successful manual workflow run in the repository Actions tab, unzip it and install `last-adventure-debug.apk` on Android. Artifacts are retained for 14 days. Debug signing is for testing, not Play Store distribution. Older APKs built before persistent signing may have different signing certificates.
If the original key is unavailable, Android cannot update that installation in place.
Back up any important app data before uninstalling the old app once and installing
the first APK signed by the persistent key. Future builds using that key can update
in place. Uninstalling removes local application data.

For a local build, install the Godot 4.8 export templates, JDK 17, and Android SDK (platform 36 and build tools 36.1.0); configure Java and Android SDK paths in Godot Editor Settings, then run:

```sh
mkdir -p build
godot --headless --path . --export-debug Android build/last-adventure-debug.apk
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
automatic CI runs tests and the patch version increment, not profiling or builds.


### Game version in debug builds

The canonical game version is in `project.godot` under
`application/config/version` and uses numeric `MAJOR.MINOR.PATCH`.
After all CI tests and the smoke test succeed on main, a separate job increments
only PATCH and commits the result directly to main (for example, 0.1.0 → 0.1.1).
Failed tests do not increment the version. If main has changed since the tested
revision, or a completed run is rerun, the job skips the stale revision.
The job uses the repository's scoped workflow token and a fast-forward push;
its generated commit does not trigger another CI run. Branch protections still
apply, and a rejected push fails the job. Major/minor changes remain manual.
Dispatch the Android APK workflow after the version commit appears on main;
the manual workflow reads that committed version.
Keep Android's `version/name` export override empty so the APK uses the same
version. The debug export and local editor run display a small version label
in the bottom-right corner throughout the game. Release exports do not
create this label. The Android integer `version/code` is managed separately
and must increase when publishing a new release.

### Title screen and saved games

Adventure packages start at a title screen. New game opens the optional language selection and then party selection; Load game
is enabled when the primary or previous-generation local save exists. The optional presentation setting
`title_background` is a package-relative PNG, WebP or JPEG file; without artwork the
theme background is used. The title and menu positions come from presentation settings.

During normal exploration, open **Menu → Save** to replace a single local save slot scoped to the
package ID (`user://save_<game-id>.json`). Version 2 stores party selections,
formation, attributes, HP/MP, levels, XP, equipment, inventory, gold, map and
grid cell, RNG state and a world-progress root hash in the bounded header.
Fixed-encounter completion is stored in independent map-keyed immutable
objects in the adjacent `.world/` directory. A bounded radix tree addresses
these objects by SHA-256 without a growing index in the header. Each node has
two independently written copies; a damaged copy can be read from its mirror.
Only modified map records and their index ancestors are written at checkpoint
time. The runtime retains a small map-progress cache and the maps changed
since the last save, not all previously completed encounters.

Version-1 saves with inline defeated encounter lists remain readable and
migrate on the next successful explicit save. Copy the whole slot when making
a manual backup: the primary header, its `.bak` header and the `.world/`
directory belong together. Version 2 requires the matching objects; it cannot
be read by older versions of the engine.

New game does not delete a previous save. Returning to the title or choosing
Exit game in the exploration party menu requires confirmation; neither
action automatically saves unsaved progress. Confirmed exit releases the
active view and gives the audio mixer time to retire playbacks before quitting. Loading prefers the primary save, then the previous validated
generation (`.bak`) if the primary is missing, invalid or incompatible.
Checkpoint headers and their referenced objects are validated before publishing
or rotating a generation. Recovery displays a localized message; if neither
generation can load, the title remains usable. Saving during combat, animations,
shops, healing, defeat or equipment management is blocked. The slot is local
to the installation: no cloud sync or autosave. An interrupted checkpoint can
leave unreferenced objects but cannot publish a partial root. Recovery can
lose the most recent unsalvageable progress; it does not rewrite the primary
until the next explicit save.

Complete generation validation has I/O cost proportional to saved progress,
but traverses it without retaining a global encounter list. After a successful
checkpoint, the engine automatically marks every object reachable by the
primary, previous and active roots using temporary disk-backed markers. It
reclaims up to 128 obsolete object files, mirrors or interrupted object
temporaries per pass. It never removes a reachable object's published copies,
unknown files, symbolic links or save headers. Invalid or changed generation
metadata and incomplete graph validation prevent sweeping. Maintenance is
best effort; an unsuccessful pass does not invalidate a published save, and
later successful saves retry it. It runs synchronously with the single slot
writer, with additional I/O proportional to committed progress and scanned
directory entries. Android performance has not yet been measured. Save or
copy the entire slot with the game closed. Pending unsaved changes consume
memory proportional to changed
maps, so save periodically during very long sessions. This implementation
segments the existing permanent state (fixed encounters); future quest and
persistent NPC state need explicit map-record schemas. See
[ADR 0028](docs/adr/0028-safe-world-object-maintenance.md) and
[ADR 0027](docs/adr/0027-segmented-world-progress.md), which extend
[ADR 0020](docs/adr/0020-recoverable-saves-and-bounded-rewards.md).

The demo title artwork (`games/demo/visuals/title.webp`) is original fantasy artwork
generated for this project using OpenAI ImageGen, encoded to a 960×540 WebP for mobile
distribution. It contains no third-party game assets or logos.

### Runtime language choice

Packages can declare `presentation.language_choices` as a map of supported locale
codes to native-language labels. The demo offers English (`en`) and Brazilian
Portuguese (`pt_br`). Packages without choices retain the configured default
locale. The optional `content_locales` maps each locale to stable display-field
keys such as `class.warrior.name`, `class.warrior.role`,
`skill.warrior.heavy_strike.name`, `attribute.strength.label`,
`enemy.mire_slime.name`, `map.island.name`, and `item.iron_sword.name`.
`term.*` entries provide display labels for equipment taxonomy. Runtime and author
validators reject unavailable language choices and unknown content references.
Translations are applied to a runtime copy of the package and do not change
IDs or mechanics. Saves store the chosen locale and loading restores it.
The default English source content remains unchanged.

### Fullscreen exploration and party menu

Adventure exploration defaults to a full-viewport map with transparent directional
buttons and a Menu button at the upper right. The camera uses the configured base
tile size and increases it on smaller maps to cover the viewport where practical.
The `fullscreen_zoom_limit` metric caps this automatic zoom (200 percent by default),
so tiny rooms may remain centered with margins. Movement, collisions and map data
are unchanged. The `control_opacity` metric sets the normal overlay background
opacity as a percentage; icons retain their contrast.

The menu opens a scrollable two-column party overview with each member's portrait,
level, XP (when enabled), formation and current/max HP and MP. Select a member to open a character submenu with Character sheet, Skills and Equipment.
The sheet shows current resources, level, XP, formation and effective attributes;
Skills lists all class abilities, unlock levels, costs and effects. Equipment supports
changing items, comparing modifiers and browsing shared inventory. Back returns to the
selected character's submenu, then to the party overview. Formation changes remain
available from the character sheet. Save and Title are menu
actions, and Resume closes the menu. Opening the menu cancels held touch movement,
and combat, clinics and shops retain their contextual interfaces.

Packages can set presentation `fullscreen_exploration` to false to retain their
configured inset map and sidebar. All overlay and party menu rectangles are
configurable in the same presentation layout dictionary; exploration controls are
anchored to viewport edges relative to their logical rectangles.

### Ember Isle and configurable terrain

New games spawn inside Fernbrook Village (15 columns by 10 rows). Any walkable edge
leads to the level-one forest on Ember Isle (38 columns by 28 rows);
step onto the two-house village icon to re-enter. Follow the road east and north
to the fortified city icon, which opens Willowbrook City's existing market
district. The island features a southern forest with branching trails,
northwestern mountain peaks and walkable foothills, northeastern plains, beaches
and surrounding ocean. Settlement icons occupy one tile each; former city blocks
on the overworld are ordinary encounter-enabled terrain. The demo uses a fixed zone difficulty scale from level 1 through 50, matching its character progression cap. The southern forest is level 1, plains and the city are level 2, and northwestern foothills and mountain routes are level 3. These are the first three difficulty tiers; higher levels are available for future content. Party level does not automatically change a zone level. All outdoor routes and beaches can trigger encounters. Enemy attributes and rewards scale with the destination terrain level; the exploration header displays the current level.
The original district, clinic, shop and outskirts remain connected; every walkable edge of the district returns to the island. Existing map IDs and previously
walkable district and island cells are preserved for version-1 saves. The city's internal legacy map ID remains unchanged.

The map schema supports up to 48 columns and 40 rows. The optional `terrain`
dictionary defines lowercase symbols with a required `walkable` boolean and
`color` fallback, optional `encounters` boolean (false by default) and optional
`sprites` array of atlas IDs. Optional integer `zone_level` overrides the map zone default for walkable terrain (within 1 to the campaign character progression level cap). Reserved event symbols and their semantics remain
unchanged. A portal may specify an optional `sprite` atlas ID to override its theme's default icon; travel behavior is unchanged. Both validators reject undefined terrain, encounter rolls on blocked
terrain, and invalid portal destinations. Ordinary walkable custom tiles support
movement, save/load and portal arrival without campaign-specific engine rules.

The island terrain artwork is original 16×16 pixel data stored in the demo palette
and sprites JSON; no external artwork was used. Water, mountain peaks, dense trees,
walls and roofs are blocking terrain. The static draw cache remains independent
of per-step actor and camera updates.

### NPC dialogue presentation

Roaming NPC conversations, the merchant greeting and treatment interactions use
a shared speech-bubble component centered on the logical canvas. Dialogue
colors, font size and layout are configurable through the presentation pack
(`dialogue_background`, `dialogue_text`, `dialogue_border`, `dialogue` and
`healer_dialogue`). The demo uses a black background and white text. The map
remains visible while movement and NPC patrols pause. A fresh key press or tap
anywhere closes an informational message; held-key repeats do not dismiss it.
Merchant and healer dialogs require an explicit choice, via touch or keyboard
focus (Tab and Enter/Space). Arbitrary keys and outside taps cannot answer them. Combat and inventory screens are unchanged.

### Exploration action

Movement and interaction are separate commands. Moving toward an NPC or
service tile only turns the party toward the obstacle. Action interacts with
the NPC in the facing direction, one orthogonal tile away, without changing
position or consuming a random encounter roll. Doors and fixed monster tiles
retain their movement-driven transitions. Action is disabled while a dialogue,
battle or menu is active. The button label and the `explore_action` and
`action` layout regions are defined in presentation configuration.

### Gameplay performance

Ordinary map steps refresh only location text and the dynamic map, while map
transitions and modal screens use the full presentation refresh. The NPC
movement tick uses a temporary spatial occupancy index; combat reuses
effective attributes within an action and weighted targets within an enemy
round. These optimizations preserve the content schema and battle ordering.
See [ADR 0018](docs/adr/0018-exploration-and-combat-hot-paths.md) and the
[Android profiling guide](docs/android-profiling.md) for measurement boundaries.

### Session module boundaries

The adventure model coordinates movement and encounter lifecycle; session
services own the wallet and trade/treatment operations, and party resources
derive equipment-dependent HP and MP limits. Adventure-specific signals
notify consumers of map entry, interaction, combat and balance changes.
Touch controls and sidebar rendering are presentation components; enemy
target selection is independent of damage resolution.
See [ADR 0019](docs/adr/0019-session-services-input-and-enemy-policy.md).
A reproducible headless gameplay benchmark is documented in the
[profiling guide](docs/android-profiling.md).

### Reward and currency boundaries

Combat reward aggregation is independent of exploration. Transactions and saves
share a maximum balance of 9,007,199,254,740,991 (the exact interoperable JSON
integer limit); sales that would exceed it are rejected without removing an
item. Battle rewards are capped at the remaining wallet capacity and display
the amount actually credited. Normal progression and reward rolls are unchanged.

### Title music

Optional `presentation.title_music` references a package-relative JSON score. The demo uses `audio/title_music.json`, an original looping chiptune with MIDI note arrays (`0` is a rest), `bpm`, and `volume_db`. The engine renders and caches a mono PCM stream locally; playback belongs to the title view and stops when leaving it. Omit the score for a silent title screen.

### Exploration music

Optional `presentation.exploration_music` uses the same score format as title music. The demo score is `audio/exploration_music.json`. Playback continues across map transitions and pauses during battles or game over. Omit the score for silent exploration.

### Battle music

Optional `presentation.battle_music` uses the shared chiptune score format. The demo uses `audio/battle_music.json`. Combat playback starts from the beginning of each encounter, continues through battle animations, and stops on return to exploration or game over. Exploration resumes from its paused position.

Audio playback is owned by the corresponding view. Godot 4.8's Dummy audio
driver retires stopped playback references asynchronously. A forced headless
exit (such as `--quit-after 5`) can report `AudioStreamWAV` and
`AudioStreamPlaybackWAV` ObjectDB warnings even in a minimal scene. Use the
audio lifecycle smoke test above instead: it starts the configured main scene,
cycles through title, exploration and combat, and checks weak references to
retired playback objects and noncached PCM streams after mixer updates.
Integration tests destroy their views before allowing the mixer to drain.
CI treats remaining ObjectDB/resource leak warnings as failures; it does not
mute audio or ignore warnings. This is headless verification, not an Android
memory benchmark.
