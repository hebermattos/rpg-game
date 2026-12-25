# ADR 0013: Runtime language choice and rule-derived skill details

## Status

Accepted.

## Decision

Packages may declare language choices separately from the default locale.
A new adventure selects a language before class selection. Display strings
are selected by the text catalog, while optional ID-addressed content labels
are applied to a copy of the validated package. Canonical rules, IDs, artwork
and source definitions remain unchanged. The saved locale is validated against
the current package and restored when the adventure loads.

The party builder uses selectable portrait cards, front/back labels and a
scrollable class detail panel. A shared presentation helper explains the
actual combat configuration of each skill: unlock level is displayed by the
view, while the helper formats resource costs, targets, attribute formulas,
effect types and hit counts. Character details and combat tooltips reuse it.

## Consequences

New languages and class skills do not require engine-specific gameplay rules.
Missing translations fall back to original content. Descriptions follow
mechanical effects instead of inferring special behavior from ability names.
Packages that do not provide language options continue to use their default
locale. Saves lacking a locale use the package default.
