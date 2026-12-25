# Independent world areas

New maps are loaded by ID from `areas/<map-id>/map.json`. Each directory is an
independent bounded package with its own map data, zone level, NPCs, merchants,
portals and optional translations. Refer to ADR 0025 and the main README.
Existing inline maps remain supported; never reuse their IDs.
