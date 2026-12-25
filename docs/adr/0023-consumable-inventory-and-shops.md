# ADR 0023: Consumable inventory and shops

## Context

Periodic damage creates a need for portable remedies. Equipment commerce already supports wallet, inventory, map-defined merchants and save validation, but purchases currently equip a hero immediately.

## Decision

Add a validated optional consumable catalog alongside equipment and store both in the existing shared inventory. Distinguish merchant categories by the optional map shop kind (equipment by default). Consumables have immutable content definitions with a bounded effect and price. Purchasing adds one unit without equipping. A small Consumables service checks eligibility before atomically removing one unit and applying a resource restoration, revival or matching condition removal. Battle actions use explicit item and party slot IDs and share normal turn resolution. Exploration actions are available in each character's Items page. Conditions remain encounter-local. Existing save snapshots already serialize inventory IDs and quantities and can validate the new catalog without changing format.

## Consequences

Alternate games may omit consumables and retain prior behavior; the equipment shop does not automatically stock remedies. No new item-specific code is needed for additional healing or condition-removal consumables. Effects outside the supported set, probabilistic application, cooldowns, and limited vendor stock are not introduced.
