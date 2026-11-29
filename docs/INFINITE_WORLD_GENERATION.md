# Outpost world expansion — WFC-derived exploration prototype

Base: feature/terrain-aware-city-lab at 0440b457. All changes are isolated on feature/infinite-world-generation.

## Run
Launch the existing City Lab and choose **Explore world** (desktop and mobile).
WASD or the on-screen direction buttons move the explorer continuously.
Ocean movement is a preview of sailing, not an implemented boat.
World atlas pans and zooms from 1,152 to 147,456 blocks across. Travel here is a developer jump, not normal travel.
Nearest site jumps to the deterministic candidate in the current 352-block cell. Enter site is enabled within 12 blocks of a valid inland candidate. Candidate placement is not a complete kingdom or road planner.
Dwarven sites open the mountain descent cutaway; Descend / stop walks the existing multilevel route, extended into generated WFC city geometry if the gate-to-keep route validates. At the keep, Edit city / keep dungeon opens the original editable city lab and linked dungeon. Return to world restores seed and global position.

## Geography and streaming
- Continuous shared integer-addressed value-noise lattices at multiple scales; continental scale 8,192 blocks, not a guaranteed continent diameter.
- Ocean, coast, grassland, forest, dense forest, desert, mountain, tundra and snowy highland classifications. Local stepped surfaces, dune relief, voxel tree meshes, water surfaces and regional architectural palette hints.
- 16x16 surface chunks, one-column halo for boundary faces, local render vertices. Desktop radius 3 (49 chunks), Android radius 2 (25 chunks); at most one chunk mesh generation per process frame. Old chunks unload. Exact integer origin with local positions rebased in 64-block increments. Developer jumps clear old meshes. Bounded lattice cache. Coordinates limited to +/-999999999900000 for the preview, leaving margin for sampling.
- WFC and BSP remain the existing city generator; woodland, sandstone, coastal, northern and dwarven palettes do not change the prefab layout grammar. City context passes exact seed and region indices; existing lab overlay format remains unchanged.
- Mountain preview renders multilevel floor supports, a partial shell and connected city mesh. It is a cutaway scene, not a seamless carve through the global mountain volume.

## Validation
Run:
  godot --headless --path . --script res://tests/world_geography.gd
  godot --headless --path . --script res://tests/expansion_world_preview.gd
CI also checks the original city, connector and dungeon suite, mobile mode launch, and linked dwarven preview. A committed test is not a passing test until the corresponding CI run completes successfully.

## Android
The branch-specific workflow exports a debug APK artifact under a separate application ID: com.fivestarinteractive.outpost.worldlab. It verifies APK structure, identity and signature. No Alpha/stable releases or keys are touched. Debug signing is ephemeral; uninstall the previous World Lab build before installing a separately signed build if Android rejects the update. Physical device installation, touch input, rendering and performance remain manual verification gates.

## Integration gates (not represented as finished)
This is an isolated playable visual exploration prototype, not the live RPG terrain replacement. Movement follows sampled heights without gameplay collision, boat physics or freeform cave navigation. No global persistent voxel edits, collision meshes, packed vertical section storage, asynchronous meshing, true cave carving through world chunks, integrated starting Outpost Island, intercity roads, architecture-specific prefab geometry, configurable world topology, or multiplayer replication yet. Atlas and chunk preview are not proof of frame rate or Android capability. Preserve live RPG saves and the existing starter island before any integration; do not merge this lab's project settings into Alpha or main.

## Next visual milestone
See [Codex voxel shader handover](OUTPOST_VOXEL_SHADER_HANDOVER.md) for the complete Cube World / Trove research brief, current validation blocker, art direction, implementation and acceptance criteria.
