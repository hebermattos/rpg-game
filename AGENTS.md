# AGENTS.md

## Mission

Build an original, reusable 2D role-playing game engine for Android. The first game should evoke the feel of classic 16-bit, party-based JRPGs: tile-based exploration, character progression, narrative events and command-based battles. Use classic games such as Final Fantasy IV as genre references only; do not reproduce their characters, dialogue, maps, artwork, music, or distinctive presentation.

The engine must support multiple independent games without requiring modifications to its core for ordinary content or balancing changes.

## Non-negotiable principles

- Treat the engine as a product and each game as a separate content package.
- Prefer data-driven configuration over hard-coded game rules.
- Keep the core independent of rendering, Android APIs, input devices and specific campaigns.
- Favor small, cohesive modules with explicit interfaces and dependencies.
- Use original or properly licensed assets and record their provenance.
- Prioritize offline functionality, maintainability, testability and mobile performance.
- Do not introduce a backend, account system, advertisements, analytics or network dependency without explicit approval.

## Architecture

Use the following logical boundaries. Physical directories may evolve with the selected technology.

| Module | Responsibility |
|---|---|
| Engine core | Game state, lifecycle, events, deterministic rule execution and shared contracts. |
| World | Tile maps, movement, collision, interactions, encounters and scene transitions. |
| Combat | Turn/action scheduling, targeting, abilities, effects, damage, rewards and configurable enemy behavior. |
| Characters | Attributes, classes, parties, experience, levels and progression. |
| Inventory | Items, equipment, currencies and shops. |
| Narrative | Dialogue, quests, conditions, branching and event sequences. |
| Content | Load, validate, resolve and version game definitions and assets. |
| Persistence | Save/load, migrations and recovery. |
| Presentation | Rendering, animation, menus, audio integration and visual themes. |
| Platform | Android lifecycle, touch input, storage and device-specific integration. |
| Games | Independent content packages and optional game-specific extensions. |
| Tools | Content validation, authoring helpers and automated checks. |

### Dependency rules

- Domain rules must not depend on presentation or platform implementations.
- Presentation and platform adapters consume engine interfaces.
- Gameplay systems must not depend on concrete campaign content.
- Separate immutable definitions from mutable runtime state.
- Use events or explicit interfaces when systems need to communicate; avoid global mutable state and hidden dependencies.
- Introduce extension points only where a real use case requires them. Do not build unnecessary abstractions.

## Data-driven game creation

Make the following configurable, where applicable:

- Game identity, starting location, theme, localization and assets.
- Attributes, classes, characters, party size and progression curves.
- Items, equipment, skills, spells, status effects and elemental relationships.
- Combat rules, turn timing, targeting, formulas, enemy behavior, encounters and rewards.
- Maps, tilesets, NPCs, dialogue, quests, cutscenes and scripted events.
- Menus, control mappings, difficulty, economy and game balance.
- Save format version and campaign compatibility.

Use structured, documented, versioned content formats. Choose a format and validation approach in an architectural decision record (ADR). Require stable IDs, validate references, reject malformed content with actionable errors, and supply sensible defaults. Keep game rules declarative where practical; when custom behavior is necessary, use documented, restricted extension contracts instead of arbitrary code execution from untrusted content.

A new game should be creatable by adding its content package and configuration. Changes to names, stories, maps, graphics, balance and ordinary rules must not require modifying the engine. If a genuinely new mechanic is needed, implement a reusable capability or explicit extension.

## Android and user experience

- Design for landscape-first mobile play initially, while keeping orientation configurable where feasible.
- Support touch controls and readable interfaces across different Android screen sizes.
- Keep input actions independent of hardware so controller support can be added.
- Design for interruptions, pause/resume, process recreation and reliable saves.
- Use efficient asset loading, rendering and memory management; measure performance before optimizing.
- Keep gameplay rules separate from animation timing and frame rate.
- Never assume that network access is available.

## Development conventions

- Write source code, identifiers, comments, commits and technical documentation in English.
- Keep implementations simple, typed where the chosen language supports it, and consistent with existing conventions.
- Inspect existing code and instructions before changing anything.
- Use incremental, reviewable changes; do not rewrite unrelated components.
- Add dependencies only when justified, compatible with Android and appropriately licensed.
- Never commit secrets, signing keys, generated builds, caches or machine-specific paths.
- Document public contracts, configuration fields, defaults, migrations and significant design decisions.
- Record important architectural decisions in `docs/adr/`. Do not silently change a previously accepted architecture.

## Technology and project setup

The framework, language, minimum Android API level and build tools are not yet selected. Evaluate suitable 2D game frameworks against Android export, performance, testing, data-driven workflows, licensing, maintenance and portability. Record the selected stack and trade-offs in an ADR before scaffolding the engine. Do not invent build or test commands before they exist.

A suggested initial repository organization is:

```text
engine/        Reusable gameplay and runtime components
games/         Independent game content packages
platform/      Platform-specific adapters
tools/         Content and developer tooling
tests/         Automated tests and fixtures
docs/          Architecture, content format and development guides
```

Adapt this structure to the selected framework without weakening the logical boundaries.

## Testing and quality gates

- Provide unit tests for deterministic rules, including combat, progression, inventory and quest conditions.
- Inject seeded randomness and controllable time where needed for reproducible tests.
- Validate all content packages automatically, including IDs, references and required fields.
- Add integration coverage for exploration, combat, scene transitions and save/load.
- Include regression tests for every fixed defect when practical.
- Test Android lifecycle and touch behavior on an emulator or device when available.
- Once tooling exists, make CI run the relevant formatting, linting, tests and Android build checks.
- Do not report a test or build as passing unless it was actually executed successfully. Report blocked checks and reasons.

## Security and persistence

- Validate content and save data before using it.
- Treat imported packages as untrusted; prevent path traversal and uncontrolled execution.
- Keep saves local by default and use atomic writes with recovery where appropriate.
- Version data formats and provide explicit migration behavior when compatibility changes.
- Request only necessary Android permissions.
- Review dependency and asset licenses before distribution.

## Roadmap

### P0 — Foundation and vertical slice

1. Select the technology stack and record the decision.
2. Create the minimal project, build workflow and module boundaries.
3. Define the content package contract and implement its loader and validator.
4. Implement a minimal tile-based world with movement, collision and interaction.
5. Add one configurable character, enemy, skill and command-based combat encounter.
6. Implement basic save/load.
7. Deliver an Android-playable original demo and automated tests.

### P1 — Reusable RPG systems

Add configurable parties, classes, equipment, progression, effects, enemy strategies, dialogue, quests, shops, encounters, multiple maps and game packages. Demonstrate engine reuse with a second small content package.

### P2 — Production and authoring

Improve editing tools, localization, accessibility, controller support, profiling, packaging, content documentation and release automation as needed.

Prioritize a working vertical slice over building every subsystem in advance. Do not implement later milestones merely because they appear here.

## Definition of done

A change is complete when it:

- Meets the requested behavior without hard-coding campaign-specific content in the engine.
- Preserves module boundaries and compatibility, or documents an intentional migration.
- Includes appropriate tests and documentation.
- Passes the applicable checks, with any exceptions explicitly reported.
- Uses original or authorized assets and requires no unnecessary permissions.

When completing a task, summarize what changed, checks actually run, outstanding risks and next steps. Ask for clarification before making major product or architectural decisions that cannot be safely inferred.
