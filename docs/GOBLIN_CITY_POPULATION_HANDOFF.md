# Goblin city population integration handoff

Branch scope: feature/goblin-city-population, from Goblin prototype 29789d5 (all nine attributed/optimized source models, standalone Drummer component). No changes to game/player, city planner, physical streamer/publication, navigation, LOD, release branches or other agents' branches.

## Coordination snapshot

- Reviewed continuous-world-integration at d506ac4bd1cae7bf03ea28eebf11576b180bc839: `city_population_markers.gd` produces stable id, lot, kind, role, door and city-local Vector3i position. `city_inhabitants.gd` owns existing CharacterBody3D capsules, routes and route progress; `outpost_physical_city.gd` constructs it before its staged city is attached and waits for physics before declaring city_ready. It is the legacy experimental city, not the continental settlement solution.
- Distant terrain LOD is independently owned (observed remote head e0b235ecd594e33cc3079edb139ad881cdeb94e8). It is visual-only; do not use distant terrain meshes as actor admission, navigation or spawn authority.
- The continental world disables the legacy floating city. Settlement voxel publication, shared actor admission and actual gameplay population are still integration gates. The latest head includes a cross-section edit regression, not proof of graphical or Android success.

## Deliverables

- `goblin_city_visual.gd`: attach a real imported Goblin model to a pre-existing actor, choose by semantic role, play idle/walk and face motion; basic cosmetic distance-based animation stepping with off-frustum pause at distance. Mesh/material resources shared through normal PackedScene loading. Does not create bodies, perform combat, change navigation, set actor identity, or edit terrain. Explicit supplied placeholder MeshInstance3D children are hidden only after a usable animated scene is attached; missing assets/unknown roles retain the caller's fallback; detach restores prior visibility. Duplicate attachment is idempotent for the same marker and model. This is not a combat-animation controller.
- `goblin_city_population_preview.tscn`: isolated City Lab variant, up to 12 animated models at reachable building markers, simple visible out-and-back door patrols. Uses the Goblin branch's earlier city plan and a snapshot of the current semantic marker algorithm (`goblin_city_marker_fixture.gd`); the snapshot exists only for this preview and must not become a competing planner. Real mainland integration should call the owning branch's planner. Movement in this preview is position interpolation, not physical collision admission. It inherits City Lab editor/save functions; use isolated user data.
- `tests/goblin_city_visual.gd` and `tests/goblin_city_population_preview.gd`: proposed regressions for stable markers, role mapping, missing assets, duplicate attachment, collision-owner preservation, fallback restoration, real imported clips, bounded preview population, patrol movement and regeneration.

Roles available immediately from existing markers: resident/storage/market -> grunt, workshop -> bomber, guard_post -> archer, garden -> scout. Additional explicit roles are supported for future planner markers: barracks, temple (shaman), plaza (drummer), gatehouse, patrol and outdoor_patrol (wolf rider). Do not force these roles onto buildings whose actual semantic marker does not identify them. King and Cyclops deliberately excluded from routine building spawn; reserve explicit palace/encounter and outdoor clearance later. No new lore, combat or drops introduced by this adapter.

## Contract for continuous-world integration owner

Integrate the existing Goblin asset/importer commits (9d7bd1c, a333cb4, c7262a9) and relevant adapter changes through a reviewed merge/cherry-pick on your own integration branch. Preserve attribution and original importer path. Avoid merging the preview's old city code or duplicating planners. Verify importer diff against current engine before reconciliation.

After city_ready and after the actor is attached to the scene tree and physically admitted, iterate the actual city_inhabitants marker/node mapping. For a Goblin settlement only, attach the visual to each already-owned actor. Existing placeholder children must be passed explicitly; do not hide the capsule or remove nodes by broad recursive type. Example (adapt to current ownership and use once per admitted actor):

```gdscript
const GOBLIN_VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
# After actor admission and publication, not during worker preparation:
var placeholders: Array = []
for child in actor.get_children():
    if child is MeshInstance3D:
        placeholders.append(child)
var visual = GOBLIN_VISUAL.attach(actor, marker, placeholders)
# Keep existing fallback if visual == null.
```

The direct-child mesh scan above applies to the currently inspected placeholder-only city actor. If real actor visuals or effects are present, pass the specific placeholder references instead. Do not call this cosmetic adapter on a combat animation controller; reuse its model selection but let the combat actor own animation. Check physical capsule/headroom and model scale, facing, held props, doorway clearance graphically before release. On actor unload remove its visual with the owner; actual persistent actor ID/health/routes and section reservations remain the owner's responsibility. Distant cosmetic throttling must never throttle attack resolution, healing, AI or actor retention. Future Cyclops/bomb terrain changes must go through coordinated temporary physical edit transactions, not LOD or this adapter.

## Verification (not executed in this environment)

No Godot executable or network git clone is available here; remote GitHub connector was used to read/write code. These are unexecuted tests, not verified results. No graphical capture or Android claims. Run on the existing Godot installation and a fresh isolated user-data directory; do not create extra worktrees or caches if unnecessary.

```powershell
$env:APPDATA = "$PWD\.test-goblin-city-saves"
$godot = 'C:\Users\smurf\Projects\outpost-rpg\.worktrees\godot-runtime\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --editor --import
& $godot --headless --path . --script res://tests/goblin_city_visual.gd
& $godot --headless --path . --script res://tests/goblin_city_population_preview.gd
& $godot --headless --path . --script res://tests/goblin_model_import.gd
& $godot --headless --path . --script res://tests/blockbench_import_pipeline.gd
& $godot --rendering-method gl_compatibility --path . res://scenes/goblin_city_population_preview.tscn
```

Check log errors and exit status. Capture models in the actual city, verify scale/animation/doors, then measure real populated city frame times. Test marker role/faction gating, collision-safe actual actors and persistence against the latest continental world before declaring live integration done. The Drummer component is still isolated; projectile combat and physical destruction remain open.
