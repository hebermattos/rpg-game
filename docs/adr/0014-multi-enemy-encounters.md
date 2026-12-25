# ADR 0014: Weighted multi-enemy encounters

## Decision

Keep encounter formations in map JSON. A weighted pool entry retains its primary
enemy and may include up to eight additional enemy IDs and a minimum zone level.
Filter eligible formations by terrain or map zone before rolling. Enemy templates
may specify a nonpositive level offset; stats and rewards use the effective level
with the existing scaling rules. The party level does not change the zone.

Combat maintains independent enemy HP and stable slots. Event actor IDs are
nonnegative for party slots and negative for enemy slots (-1 through -9).
The turn system skips defeated enemies, selects the next living target when
necessary, and awards the entire formation's rewards only after victory.
Presentation snapshots preserve independent enemy HP and render a compact grid.

## Consequences

Existing single-enemy tables and fixed encounters remain valid. Formation
difficulty is authored through weights, zone eligibility, individual stats and
formation composition, not through party-dependent scaling. Large swarms should
use weak templates because each surviving enemy receives an action each round.
Balance requires playtesting across party compositions.
