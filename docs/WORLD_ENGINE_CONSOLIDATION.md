# World engine consolidation

Integration branch: `feature/world-engine-consolidation`, starting from world expansion `96243cb`. The existing Alpha game and the world-preview surface renderer are unchanged by this milestone.

## Verified foundations

- `voxel_section_store.gd` stores generated 16×16×16 sections as one byte when empty or homogeneous, or a 4096-byte palette array otherwise. Sparse edits are separate from generated snapshots. A boundary edit marks its neighbouring section dirty.
- Section keys use signed 64-bit integer coordinates encoded as strings. The `*_xyz` APIs preserve far coordinates; `Vector3i` wrappers are only for nearby/local cells because Godot's `Vector3i` components are 32-bit.
- `voxel_section_mesher.gd` reads true 3D occupancy, culls faces across all six section boundaries, and greedily merges faces by material. Mesh data preparation is separate from main-thread `ArrayMesh` and collision-shape publication.
- `expansion_voxel_world.gd` derives immutable 3D geology from the existing deterministic macro geography, then applies sparse edits. It preserves the existing column height as the top of the highest solid voxel. Carved cavities expose real rock, roof and floor faces, including at section seams.
- `voxel_edit_journal.gd` writes only sparse edits with string-encoded exact addresses, seed and generator-version checks, a checksum and a previous-good backup. A crash between moving the old record and publishing the new one recovers the old whole record; corrupt or mismatched records are rejected without overwriting them.
- Headless tests cover deterministic geography, city WFC architecture, cross-section meshing and collision, negative/far addresses, sparse edit replay and a roofed carved cavity.

## Current integration boundary

The playable expansion preview still uses its established 2D surface mesh and sampled-height movement. The new 3D source and mesher are a tested engine foundation, not yet its active renderer, navigation or save format. Do not use a carved voxel as a gameplay destination until section collision, picker and navigation are published together. The section cache is currently unbounded and must gain streaming eviction before large-world traversal.

The newer Goblin village behaviour described in the 28 November development chat was not present in the verified source branch. The reported 17 buildings, 11 guards, two gatherers, seven loot caches and two stockpiles remain implementation requirements, not verified existing code.

## Next implementation gates

1. Connect the edit journal to the playable world after the 3D renderer becomes active. The save file format is tested independently and must not be silently applied to old Alpha saves.
2. Add a bounded generation queue and main-thread mesh/collision publication gate with revision and cancellation tokens.
3. Connect 3D sections to the world-preview renderer and physical movement behind a development flag, retaining the working surface path as fallback until graphical traversal passes.
4. Add multi-level navigation, underground visibility, settlements and NPC simulation on that shared occupancy source.
5. Build the separate World Lab Android package only after the playable PC path and memory budget pass. Android device performance is unverified.
