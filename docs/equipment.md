# Equipment foundation

The demo catalog contains 70 items in four JSON files under games/demo/equipment.
The equipment module accepts a combined array of definitions and owns shared inventory counts.
Equipment is stored per member as slot-to-item IDs. Natural attributes are never mutated.
Two-handed weapons require an empty off hand; remove the shield before equipping one.
The two accessory slots accept the same item category. Duplicate accessories require separate inventory copies.
Effective attributes are calculated on demand. Direct maximum MP modifiers are exposed separately through modifiers().
This foundation does not yet wire the catalog into adventure loading, combat, HP/MP recalculation, shops, or the user interface.
Prices and bonuses are provisional.

## Exploration equipment menu

Open Equipment during exploration to select a party member, inspect effective attributes, compare compatible inventory items, equip or unequip them. Removed equipment returns to shared inventory. Changes recalculate HP and MP limits. Equipment changes are blocked during battles, shops and clinic interactions.

## Transaction integrity

Inventory additions and removals reject invalid quantities and overflow. Empty stacks are removed. Replacement returns the previous item before consuming the new item, and failed purchases do not debit gold. Redundant purchases and sales of equipped-only items are rejected. Commerce is unavailable during battle, defeat or clinic interactions.

## Formation

Optional adventure formation rules control back-row melee damage dealt and received and front-row target weight. Configured weapon subtypes and magic attributes bypass melee penalties; configured enemy IDs bypass back-row protection. Enemy targeting uses deterministic weighted rotation. Swap rows in the exploration equipment menu to preserve row capacity.
