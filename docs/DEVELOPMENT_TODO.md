# World development TODO

Read this register and [ROADMAP.md](ROADMAP.md) at the beginning of each development session and update them before ending. Technical baseline and measurements: [WORLD_ENGINE_CONSOLIDATION.md](WORLD_ENGINE_CONSOLIDATION.md).

## Current order

- [ ] Complete the City Builder: purposeful building functions, accessible interiors, connected roads and deterministic fallback. Validate visual appearance and walkable routes in Godot.
- [ ] Extend semantic settlement markers into persistent actors, patrols, stockpiles and building-specific encounters. Markers alone do not spawn NPCs. The reported Goblin village quantities remain unverified requirements.
- [ ] Publish section-backed voxel meshes and colliders together with safe revision checks. Integrate physical movement, visual picking and navigation against the same occupancy.
- [ ] Connect the tested sparse-edit journal to the active world and validate protected construction, unloading, reload and recovery.
- [ ] Integrate the WFC city and underground spaces physically into the playable Outpost world; retain starter island, RPG systems, saves and mobile controls.
- [ ] Reconcile the separately preserved `feature/goblin-faction-prototype` work after the settlement, navigation and section publication foundations are ready. Its latest reported commit is `29789d5`; verify the branch head and tests before integration.
- [ ] Profile streaming, rendering, memory and Android-compatible performance; inspect actual gameplay captures and prepare an isolated playable PC build. Android device validation remains open.

## Latest verified increment

- `city_population_markers.gd` derives stable site/lot identities, semantic house purposes matching the existing furnishing algorithm, door references and reachable floor positions from each generated city. It does not mutate terrain or create actors. Six headless suites passed: city plan, expansion preview, dungeon connectors, dungeon sector, voxel section store and edit journal. Gameplay spawning, persistent population and graphical verification remain open.
- The existing city preview now creates up to 12 placeholder inhabitants from reachable markers, follows cardinal paths in its single-surface AStar grid, and persists route progress in a separate city-identity save. Invalid or mismatched saves are preserved and not overwritten. A headless city test verifies route cells, movement, reload and invalid-save rejection; the six city/world regressions pass. An inspected GL Compatibility capture is `artifacts/world_engine_consolidation/city-inhabitant.png`. These are visual Node3D figures in the city preview: they do not yet use shared physical collision, survive world chunk streaming, gather resources, fight or inhabit the live RPG world. Prioritise section mesh/collision publication and shared player/NPC navigation next; do not treat this as completed settlement integration.
