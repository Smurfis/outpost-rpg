# Distant terrain LOD — isolated parallel workstream

Base: continuous-world integration commit `1bade34df8b564a9ca44628830aa1abec8879db9` (29 November 2026). Branch: `feature/distant-terrain-lod`. This is a visual-only candidate, not a playable integration or release.

## Implementation

- `scripts/world/distant_terrain_lod_mesh.gd`: deterministic heightfield tile generation from the existing expansion terrain source, with the same seed and versioned mainland profile. Fine and coarse strides (4 and 8) both use an identical four-unit edge lattice. Triangle fans include coarse boundary midpoints, avoiding T-junctions between any pair of LOD tiles. Geometry uses tile-local X/Z and world Y, upward face normals and shared biome vertex colors. Submerged points use an approximate flat distant sea level.
- `scripts/world/distant_terrain_lod.gd`: explicit-tick Node3D controller. 16x16 tiles align with physical X/Z section columns; a 3x3 near exclusion, five-column outer radius, three-column fine radius and explicit exclusions bound visible and pending work. The protected starter square and +/-1024 mainland limits are respected. No worker, collider, collision layer, navigation, map mutation, save state or ecology is created. One mesh allocation/replacement per tick, nearest-first deterministic scheduling, immediate removal of excluded/out-of-range meshes and complete clearing when inactive or invalid.
- Maximum full ring: 40 fine tiles x 64 triangles and 72 coarse tiles x 24 triangles = 4,288 triangles (12,864 non-indexed vertices), at most 112 mesh instances, not a measured draw-call or memory budget. Individual mesh replacement does not increase the attached instance count. These are analytical bounds, not runtime performance measurements.

## Increment 2 — optional distant woodland

`distant_terrain_lod_trees.gd` consumes the existing v2 continental ecology planner, retains only wood candidates and selects at most eight per tile with deterministic ID-hash ranking. It retains natural ID, species, size and exact X/Z; barycentric sampling of the actual LOD triangles anchors each tree base. Candidates with more than two units of height error, or submerged/near-water proxy ground, are skipped. Five palette variants and stepped broadleaf/conifer silhouettes use three five-face boxes per tree. All tree triangles append to the same terrain surface, with no extra MeshInstance, material, collision or gameplay object.

Enable explicitly with `lod.configure(seed_value, DATA.OUTPOST_PROFILE, true)`. Default remains terrain-only; v1 remains terrain-only even if requested. `lod.stats()` reports current tile/tree counts and cumulative build count, mean and peak CPU build microseconds since configuration. Timing includes mesh preparation and publication in the controller, not actual frame/GPU time. Budget-paused ticks do not build. Ownership retirement removes trees with their tile immediately.

Analytical worst-case with vegetation: 112 tiles, 896 trees, 31,168 triangles and 93,504 non-indexed vertices, one surface per tile. Real counts depend on biome, exclusions and source height. The geometry adds up to 240 triangles per tile. Profile on mobile before enabling; these are ceilings, not measured performance. Tree selection may change when fine/coarse grounding differs; simplified proxy models do not replicate near model dimensions exactly. Individual harvest history is not queried, so a harvested tree can reappear visually at distance; keep vegetation opt-in until this is addressed, or exclude affected columns at the integration boundary (which may cause holes).

Regression: `tests/distant_terrain_lod_trees.gd` checks interpolation, deterministic ecology identity and position, grounding, winding, array counts, tile bounds, single surface, ownership retirement and v1/default configuration. Run with the same isolated Godot command below, replacing the script path. An independently executed Python mathematical check passed all ten box face triangle windings, barycentric interior/edge/outside cases, maximum canopy extent at all 16 candidate locations, and full-ring theoretical budgets. This did not execute GDScript. Godot is not installed in this environment, so both fixtures, actual visual appearance and profiling remain unverified.

## Integration owner contract

Only the integration owner should modify `outpost_continental_world.gd` or other shared game/terrain scripts. The LOD node is intentionally disconnected; merging/cherry-picking these files alone changes no live gameplay.

1. Instantiate the controller under the identity-transform continental world root after successful continental initialization. Configure it with exactly the physical seed and profile (v1 or v2); reject other profiles. Do not instantiate in the legacy world or city lab by default. Keep behind an opt-in LOD flag until runtime verification.
2. Once each integration physics tick, call `lod.tick(hero.global_position, excluded_columns, active_overworld)`, where `excluded_columns` is an `Array[Vector2i]` of **section X/Z coordinates**, not voxel positions. Union every visible, requested, pending publication, actor-retained, edited and site-owned physical column that can overlap proxies, independent of vertical section Y. Include settlement footprints as soon as reserved; do not allow the procedural base heightfield to conceal WFC buildings or edits. Do not call more than once per tick.
3. Coordinate exclusion before physical mesh publication, even for requested/unready columns. The near 3x3 exclusion remains even if no collider is present. No LOD mesh authorizes walking, picking, spawning, map discovery, teleport completion or publication. Caller-owned readiness checks remain authoritative.
4. Call `tick(..., false)` on dungeon entry, world teardown, or disabled flag; reconfigure on seed/profile change. On teleport, prefer clearing immediately when teleport begins, suppress updates while pending, then resume at the actual hero position when the physical destination is ready. This avoids showing an unready destination to the player or replacing the old world while the player remains there.
5. Consider a camera/frustum and budget policy only after profiling. The caller may suspend builds during high-cost physical publication by passing the optional fourth argument `build_tile=false`; this still synchronizes ownership, retires exclusions and replans without allocating a new mesh.

## Verification

Godot regression fixture: `tests/distant_terrain_lod.gd`. From an existing worktree and Godot 4.7.2 installation, use independent isolated user data, import the project first if needed, then run:

```powershell
& $godot --headless --path $repo --script res://tests/distant_terrain_lod.gd
```

Expected: exit 0 and PASS line; inspect logs for parse/runtime errors as well. This fixture checks deterministic arrays, height/source agreement, normal orientation, per-tile triangle counts, mixed/same-stride shared edge positions and colors in four directions, negative coordinates, v1 support, protected/limited bounds, explicit exclusions, one allocation per tick, zero allocations when budget-paused with immediate retirement, complete bounded ring, absence of collision children, teleport retirement, inactive/invalid focus and invalid profile reset.

Observed in the remote development environment: an independent Python topology/planning model passed 64/24 triangle counts, positive projected winding, two triangles per interior edge, identical 16 outer edge segments for both strides, and ring size/protected-boundary/world-edge checks at five centers (112,112,52,52,32 tiles). This is a mathematical cross-check only, not execution of GDScript. Godot was not installed and direct git network access failed; GitHub connector writes were used. Godot import, the new fixture, graphical capture and desktop/Android benchmarks were **not run**.

## Open acceptance gates

- Actual Godot parse/import and headless test; graphical GL Compatibility capture from the real game on hills, shore and mountains. Verify no cracks between visual tiles and inspect the separate physical-to-LOD edge; the latter has no stitching implementation and may show gaps, steps or pop as the ownership set changes.
- Measure main-thread construction/p95/worst frame time, draw calls, memory, GPU cost and interaction with physical generation. The bounded synchronous generation strategy is intentionally simple; move pure mesh data preparation to a private worker or batch instances only if measured necessary. A full ring may take 112 ticks; no instant distant coverage is promised.
- This is a coarse faceted heightfield, not the exact near voxel silhouette. Optional distant tree silhouettes are now implemented; no distant buildings, true water shader, cave openings, terrain edits, fog integration, distant shadows, or floating-origin support. Excluding edited/site-owned columns can leave holes until the physical owner or future visual site proxy covers them. The v2 source and approximate ocean color need visual palette tuning against the actual game.
- No integration or release merge without the integration owner's review. No Android performance claim.
