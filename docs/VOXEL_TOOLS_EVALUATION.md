# Voxel Tools evaluation — isolated first milestone

This branch preserves the recovered Outpost renderer (a1bd9ae). Source fork
https://github.com/Smurfis/godot_voxel is pinned at 4b29b078 as a submodule.
The initial runtime is the upstream v1.7x GDExtension, **not** a build of that
master revision. Do not attribute upstream binary results to our fork.

## Install locally (Windows, PowerShell)

Close Godot. In the evaluation worktree, fetch/pull the branch with --ff-only.
Download the official GDExtension archive from
https://github.com/Zylann/godot_voxel/releases/tag/v1.7x (not custom engine v1.7).
List asset names with:

    gh release view v1.7x --repo Zylann/godot_voxel --json assets --jq ".assets[].name"

Extract the extension archive into a temporary directory, inspect its contents,
then copy its addons/zylann.voxel folder into the project addons directory.
Verify addons/zylann.voxel/voxel.gdextension and the Windows x64 libraries exist.
Keep binaries local for now; do not stage the archive, addon or caches wholesale.
Record the exact asset name and SHA256 (Get-FileHash).
Create an empty third_party/.gdignore locally if it does not already exist,
so Godot does not import the source submodule's development project.
Open the project once in Godot to register/import the extension.
Upstream marks the GDExtension build as less tested than its module build.

## Run the isolated scene

Use the Godot 4.7.2 executable, not a new engine installation. In the editor
open res://scenes/voxel_tools_lab.tscn and run the current scene (F6).
Do not use F5: the project's existing main scene remains unchanged.

For explicit renderer selection from PowerShell, set $godot to your actual
Godot console executable path and use:

    & $godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 res://scenes/voxel_tools_lab.tscn
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/voxel_tools_lab.tscn

Run one instance at a time. The lab uses a separate SQLite database under
user://voxel_tools_lab/world_seed64012_v1.sqlite, not existing Outpost saves.

Controls:
- WASD relative to fixed orthographic camera; Space to jump.
- B toggles break/build mode; right mouse breaks the targeted block or places
  against its face. 1 and 2 select the block material.
- In build mode, double-tap Space while airborne to attempt an attached block
  beneath the character. Placement requires loaded cells, reach, adjacent
  support and player clearance. This is not yet a mobile input implementation.
- F5 saves; Escape or window close requests save and exit after the completion
  tracker finishes. Wait for the completion marker before reopening.

## Automated persistence check (two separate processes)

With the extension imported, use a fresh unique test slot (do not reuse a
previous write slot). Use a console executable and check each exit code.

    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    & $godot --headless --path . res://scenes/voxel_tools_lab.tscn -- "--voxel-lab-test=write" "--voxel-lab-slot=$slot"
    if ($LASTEXITCODE -ne 0) { throw "write failed" }
    & $godot --headless --path . res://scenes/voxel_tools_lab.tscn -- "--voxel-lab-test=read" "--voxel-lab-slot=$slot"
    if ($LASTEXITCODE -ne 0) { throw "read failed" }

Each process must emit VOXEL LAB TEST PASS (write/read respectively) and
VOXEL LAB SAVE COMPLETE, and exit zero. The fixture waits for an actual terrain
physics ray hit, edits two sentinels, verifies voxel values, waits for save
completion, and requires the same values after a fresh process. It is not a
crash-consistency or on-foot chunk unload test. Keep test saves isolated.

## Acceptance and next work

- [ ] Parse/import with no extension; existing main scene remains unaffected.
- [ ] Run two-process persistence test using official v1.7x Windows runtime.
- [ ] Verify GL and Vulkan visuals, floor collision, manual break/place,
      building underneath, movement over chunk seams, save and revisit.
- [ ] Compare stock block mesher versus existing Outpost greedy C++ kernel
      with identical voxel fixtures, face/material/AO parity, triangle count,
      end-to-end publication time and real Radeon frame times.
- [ ] Evaluate 16/32 mesh block sizes and bounded camera streaming; keep
      collision/simulation ownership independent of visibility.
- [ ] Add deterministic volumetric caves, prop and voxel trees, structural
      detachment, mobile building, and adapt the existing Outpost actor/camera.
- [ ] Evaluate Android build/export and device performance before integration.

The initial terrain uses a heightmap and two basic block materials, a placeholder
capsule controller, no survival inventory, no caves, and no existing city or
RPG integration. The test bounds are deliberately finite horizontally and
vertically; no large-world precision promise. Voxel Tools owns this lab's
terrain exclusively. No production streaming, shader, culling or save changes.

Runtime verification has not been performed in the chat environment, which
has no Godot executable or extension binary. This is an implementation
checkpoint, not a claim that the scene passes. No changes to the source fork
or existing Outpost release branches.

## Outpost editable-world bridge — 30 November 2026

Desktop player reported successful terrain rendering, break and place with the
upstream extension on Vulkan Mobile. Save/reload, GL, Android and performance
remain unverified. The original lab remains available unchanged in behaviour.

The opt-in `res://scenes/outpost_voxel_playtest.tscn` uses the tested lab's
terrain, viewer, placement and save flow with the original Outpost adventurer
meshes and a lightweight walk rig. It initially used its own SQLite file
`user://voxel_tools_lab/outpost_playtest_seed64012_v1.sqlite`; see the v2 checkpoint below. It is NOT the full
RPG scene and does not load old player or world saves. Existing terrain, city
generation, controls and main scene are unchanged.

Hold LMB to mine and click RMB to place the selected block. No mode switch is
required. 1/2 select stone/wood; B toggles Smart Tool; double Space while airborne
attempts building beneath the player. Smart Tool chooses an equipped, owned axe
or pickaxe for the target, otherwise uses hand power. The prototype uses demo
inventory and tool powers (hand 1, suitable starter tool 2 work units/sec).
Stone requires 2.4 work units, wood 1.3. Target change, release, focus loss or
placement cancels unfinished mining. The selected block returns to the main hand
after mining. Green/red outline previews placement validity; gold outlines the
mining target. At this earlier checkpoint placement was free; the v2 checkpoint below replaces that behavior with finite experimental inventory. The old isolated lab still uses its original controls.

    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/outpost_voxel_playtest.tscn
    & $godot --headless --path . --script res://tests/voxel_block_mining_test.gd

The mining test checks partial work, completion, target/material changes,
release/reset, invalid materials and tool power. It still requires execution
on a machine with Godot. The original lab's two-process persistence test is
still required. Test only one scene instance at a time.

### Next integration gates

- Replace prototype mining power with existing equipment/skill stats and
  inventory rewards; add impact animation, crack overlay and block preview.
- Define stable material IDs separately from shape/orientation and hardness.
  Never reorder an existing SQLite world's block palette.
- Sand: implement bounded support checks and a falling-block queue, including
  chunk-border deferral, collision/body clearance, landing and conservation
  across save/reload. Do not remove unsupported voxels until the destination
  or durable pending state is accounted for.
- Slopes: use oriented block models with matched render/physics shapes and
  picking tests. Specify full-cell occupancy/support, ramp rotation, face
  attachment and collision normals before adding diagonal building.
- Bridge legacy terrain APIs (height queries, resource and station placement,
  navigation, map, archipelago/continental-world and camera-cutaway contracts).
  Never run both terrain collision owners in the same space. Use a distinct
  world/save identity and wait for streamed collision before spawning actors.
- After adapter tests, bring the real RPG player/HUD/controls, camp props and
  combat into a gated scene; then caves, trees, WFC cities and mobile export.

## Integration checkpoint: contextual tools and terrain queries

The material catalog now owns existing stable IDs 0/1/2, hardness, tool
suitability, color, shape and gravity metadata. Mesh library registration
retains the same ordering and colors. Smart Tool reads the existing
`tool_wood` / `tool_mining` equipment slot names and requires tool ownership;
the scene currently supplies a demo loadout, not the real game inventory.

The native terrain query adapter provides loaded/unknown/unloaded cell status
and a bounded, stratum-relative cube surface query. Live mining uses the cell
query. The height API is not yet wired to legacy station, resource or map
systems, and intentionally refuses to guess unloaded ground or ramp height.

Run the focused regressions (Godot console executable recommended):

    & $godot --headless --path . --script res://tests/voxel_block_catalog_test.gd
    & $godot --headless --path . --script res://tests/voxel_block_mining_test.gd
    & $godot --headless --path . --script res://tests/voxel_terrain_query_test.gd

Expected PASS markers: VOXEL BLOCK CATALOG TEST PASS, VOXEL MINING TEST PASS,
VOXEL TERRAIN QUERY TEST PASS. These tests are written, not run in chat.
Verify direct LMB/RMB, Smart Tool off/on, tool swaps, target changes,
release/cancel, blocked placements, double jump, F5 save and reload in both
renderers. Keep the existing lab as a baseline.

Next: prove save/reload, connect real RPG inventory with an edit/reward
transaction (avoid a separate uncoordinated player-save debit), route legacy
ground queries through the new adapter, and integrate player/camp systems.
Sand gravity, rotated slope collision, procedural caves/trees, WFC city and
Android are still open. Do not change production terrain ownership until
these gates pass.

## Finite inventory and terrain-aware camp checkpoint

The interactive scene now opens a new paired experimental world:
`user://voxel_tools_lab/outpost_playtest_seed64012_v2.sqlite` and
`user://voxel_tools_lab/inventory_v2/`. Keep both together. The earlier v1
world is untouched; no automatic conversion or deletion. The starter loadout
has 16 stone and 16 wood, maximum 99 per material. Mining adds one matching
block and placement spends one, including jump placement. A full stack prevents
mining; an empty stack prevents placement. Tool ownership still uses the
temporary loadout; the production inventory has not been wired.

The ledger writes a pending intent before the voxel mutation, then waits for
the native asynchronous terrain save tracker to complete before renaming the
record as committed and updating the visible inventory. On reopening with a
pending intent, the viewer streams the pending coordinate, then replays the
edit if the old block is present, or completes it if the new block is present.
A third value or missing/corrupt paired state is an explicit failure, not a
silent reset. Initial implementation permits only one outstanding edit.
Each edit triggers a save and briefly pauses movement/editing; measure latency
before adopting this for normal play. Numbered records grow linearly; journal
compaction, batching, cross-process locking and power-loss guarantees remain
open. Use only one instance per world. No claim of crash safety until tested.

Upstream API: https://voxel-tools.readthedocs.io/en/latest/api/VoxelTerrain/
and https://voxel-tools.readthedocs.io/en/latest/api/VoxelSaveCompletionTracker/.
Tracker completion is the integration boundary; native cache/I/O failure
handling and actual abrupt termination require separate verification.

The camp uses existing tent/crate assets at three fixed candidate footprints.
The adapter requires loaded level ground and headroom; it skips uneven sites
rather than levelling or burying terrain. Box colliders and protected foundation
cells are prototype policy. Camps are not yet the actual interactive RPG
stations/chests/NPCs, and anchor persistence is not implemented.

### Regression commands (Windows)

    & $godot --headless --path . --script res://tests/voxel_edit_ledger_test.gd
    & $godot --headless --path . --script res://tests/voxel_terrain_query_test.gd

Native recovery fixture: use a fresh slot for each interrupted checkpoint.
Run from the same worktree with the native extension imported.

    foreach ($phase in @("intent", "terrain")) {
        $slot = "test_" + [Guid]::NewGuid().ToString("N")
        foreach ($step in @($phase, "recover", "read")) {
            & $godot --headless --path . res://scenes/outpost_voxel_recovery_test.tscn -- "--outpost-edit-test=$step" "--outpost-edit-slot=$slot"
            if ($LASTEXITCODE -ne 0) { throw "Recovery test failed: $step" }
        }
    }

Expected output per slot: VOXEL RECOVERY INTERRUPT (intent or terrain), then
VOXEL RECOVERY TEST PASS: recover, then VOXEL RECOVERY TEST PASS: read.
The fixture deliberately exits before applying an intent or before inventory
commit after a completed terrain save. These are orderly process exits at
interrupted transaction checkpoints, not a forced kill or simulated power loss.
The ledger regression tests record validation, both recovery decisions,
one-time counts, empty/full stacks and corruption detection. Tests are not
executed in the chat environment. The original lab sentinel test remains
separate. Do not share recovery slots or use production save paths.

Next: run the native and focused regressions; compare save latency and frame
times; integrate actual inventory/tool/XP and interactive camp systems; then
add sand support/settling, shape-aware ramps, caves, trees and cities. Research
ideas in VOXEL_ENGINE_RESEARCH_NOTES.md remain benchmark candidates.

## Bridge and underfoot construction checkpoint

RMB on a supported block face still places normally. While standing on a native
voxel, aiming over a neighboring empty top-edge cell can extend a bridge at the
same height. The preview and click share the same target resolver. Hold Shift
while walking to restrict movement to loaded same-height solid support (edge
guard, not a crouch animation). RMB targeting the top of the standing block
requests a hop build. Ctrl+RMB is an explicit underfoot shortcut regardless of
mouse position. Both require a valid supported cube and available inventory.
The hop checks swept capsule headroom, rises physically before writing the
voxel, commits through the existing terrain/inventory ledger, then waits for
the new collider before releasing the capsule. Existing Outpost step dust
is emitted at the new block top. No teleport-through-ceiling or free blocks.
The previous double-Space experimental placement remains available.

Run:
    & $godot --headless --path . --script res://tests/voxel_build_target_test.gd

Then manually test both renderers: bridge over a gap, cardinal edges and
negative coordinates, Shift edge guard, stacked hops, blocked overhead,
empty stacks, camp protection, save/reopen and late collider publication.
The pure targeting test covers grid math; actual physics, save latency, input
feel and dust visuals are not verified in the chat environment. The cube-only
support model will need extension for future slabs and slopes. No save schema
change; continue with the v2 world. No automatic terrain migration.

## Sand and dirt checkpoint

The native library now appends sand (ID 3) and dirt (ID 4), preserving air
(0), stone (1) and wood (2). Keys 1–4 select these materials. Sand hardness
is 0.5 work units, dirt 0.8, and both currently use hand power. Existing v2
journals keep their original records; missing sand/dirt counts imply an
eight-block starter allocation of each. Once spent, the actual counts are
recorded, so reopening does not grant another allocation. No old terrain
is converted or deleted. The generator still creates the original terrain;
new materials are initially available through the starter stacks.

Sand settling is event-driven: edits enqueue candidate cells, and journal
history reconstructs them after restart. Only up to eight candidates are
checked every 0.2 seconds within 32 units of the player. The planner scans
at most 24 cells below a candidate for a known solid landing, defers across
unloaded cells or player/camp obstruction, and does not discard sand over
the world boundary. Ordinary dirt and other solid cubes remain static.
A fall journals both coordinates before mutation, saves both through native
terrain, then commits unchanged inventory. Recovery tolerates either half
of the transfer being persisted and rejects unexpected material values.

This is discrete settling (no animated falling entity yet). Long drops
without known support within 24 cells are deferred. Natural sand generation,
persistent queue compaction and performance under large sand cascades remain
open. Existing journals are readable by this revision; do not downgrade a
world with new-material/fall records to the old two-material executable.

Run:
    & $godot --headless --path . --script res://tests/voxel_gravity_test.gd
    & $godot --headless --path . --script res://tests/voxel_edit_ledger_test.gd
    & $godot --headless --path . --script res://tests/voxel_block_catalog_test.gd

Manually place sand beside a raised platform, remove support under a sand
stack, place ordinary dirt beside sand, stand in a landing column, and
save/reopen. Verify sand moves without spending or awarding an extra item.
Test both renderers, chunk transitions, cascades, and interruption during
a paired native save. Pure regression fixtures exist but have not been
executed in chat; no Godot executable is available here.

Next: implement oriented ramp/slab model IDs, shape-aware support and
height queries, physical picking and collision validation before procedural
generation uses them. Then proceed with RPG systems, natural terrain, trees,
caves and WFC cities. Retain the known-good cube and v2 save behavior.

## Oriented shapes and layered natural terrain checkpoint

In the existing v2 editable world, 1–4 select material, V cycles cube/ramp/slab
(stone and wood), and R rotates ramps through four cardinal directions.
Model IDs 5–9 (stone) and 10–14 (wood) are append-only. ID 15 is a grass
surface cube that rewards dirt. Inventory continues to use base material IDs.
The ramp/slab model uses indexed unit-cell triangles for native meshing and
mesh collision; native ray candidates are refined against those triangles.
Footprint placement, sand settling and underfoot hops conservatively require
full cube support. Partial geometry still occupies one logical voxel cell.
Stairs, combined upper/lower slabs, partial-cell stacking and sliding sand
on ramps are not implemented.

API checked against the upstream v1.7x source:
https://github.com/Zylann/godot_voxel/blob/v1.7x/doc/source/api/VoxelBlockyModelMesh.md
https://github.com/Zylann/godot_voxel/blob/v1.7x/doc/source/api/VoxelBlockyModel.md

New optional scene:
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/outpost_natural_voxel_playtest.tscn

It uses the existing adventurer/editing/inventory bridge, but a separate SQLite
database (outpost_natural_seed64012_v1.sqlite) and inventory_natural_v1 journal.
The original lab and v2 editable world retain their existing generator and
save identities. Do not downgrade worlds containing new block IDs.

The natural profile uses deterministic world-space broad/detail/climate noise,
a level starter camp, grass/soil/stone layers, dry sandy terrain and rocky
highlands. Each worker request creates its own noise resources; no mutable
shared cache or scene access. Each X/Z column is sampled once per requested
block, then the native buffer receives contiguous vertical fill ranges. Vertical
chunks reproduce the same profile independently. VoxelTerrain remains the
stock native streaming owner (16^3 generation blocks per v1.7x docs); this is
not a 64^3 chunk migration, binary greedy mesher or performance claim.
The custom generator script is compiled dynamically only when the native
class is available; this desktop experiment does not require a statically
native-typed script in the base project.

Generator API sources:
https://github.com/Zylann/godot_voxel/blob/v1.7x/doc/source/api/VoxelGeneratorScript.md
https://github.com/Zylann/godot_voxel/blob/v1.7x/doc/source/api/VoxelBuffer.md

Focused tests:
    & $godot --headless --path . --script res://tests/voxel_shape_mesh_test.gd
    & $godot --headless --path . --script res://tests/voxel_natural_profile_test.gd

Expected markers: VOXEL SHAPE MESH TEST PASS, VOXEL NATURAL PROFILE TEST PASS.
Check ramp traversal in each direction, half-slab collision, shape picking
through the empty half, mining/placement material counts, native chunk edges,
camp flatness, edit/reload and both renderers. Tests were authored but not
executed in chat; native model publication, custom generator compilation and
runtime performance are unverified. No production RPG/world replacement yet.
Next: deterministic 3D cave sampling and cross-chunk structure descriptors,
prop/voxel trees, full RPG systems, native benchmarking, and Android.

## Volumetric caves and physical ore drops

New optional scene (distinct world identity):
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/outpost_cave_voxel_playtest.tscn

Uses outpost_caves_seed64012_v1.sqlite and inventory_caves_v1.
The earlier natural and cube worlds remain unchanged. Cave terrain uses the
layered profile, two 3D noise fields sampled on a four-voxel world-space
lattice, trilinear interpolation, and a per-generation-request cache. A
planned descending passage begins near X=24, Z=8, heading toward +X. Its
actual traversability needs live testing; no camera cutaway or cave lighting
is implemented here. The HUD now reports XYZ.

Coal, iron and copper ore are appended model IDs 16, 17 and 18. Veins are
deterministic ellipsoid descriptors keyed to world-space 12-cell planning
regions; workers independently select intersecting descriptors, including
neighbors, and resolve overlaps in a stable order. Ore replaces deep stone,
not air, and cave carving takes precedence. This is the first cross-chunk
descriptor implementation, not general city/large-building generation.

Hold LMB to free an ore block. After its native edit is committed, a small
rigid-body ore pickup is created when the actual collider and a nearby air
cell are ready. It tumbles, bounces and can roll, with an initial impulse
toward the player. Walk within 1.1 units after a short grace period with a
clear physics line of sight to collect it. Each extracted block yields one
ore item; ore is not a selectable construction material. Stone, wood, sand
and dirt retain their existing direct inventory behavior.

A committed extraction creates a durable drop identity with the original
voxel coordinate. The pickup itself is presentation, not the inventory
authority. Collection is a separate one-time journal transaction. Reopening
restores outstanding drops near their extraction anchors, not their exact
last physics positions. Unloaded/out-of-range bodies are removed without
deleting the durable drop; live bodies are limited to 24, with bounded
spawn scanning. Full ore stacks leave the drops in the world. A pending
collection is completed on reopening; a pending extraction uses the
existing voxel recovery path. This has not been verified under a forced
process kill or native I/O failure. Existing journals retain their original
counts; new ore counts default to zero.

Focused regressions:
    & $godot --headless --path . --script res://tests/voxel_cave_profile_test.gd
    & $godot --headless --path . --script res://tests/voxel_ore_drop_test.gd

Expected markers: VOXEL CAVE PROFILE TEST PASS, VOXEL ORE DROP TEST PASS.
Also verify old ledger/catalog/shape tests, both graphics backends, actual
ore collider release/rolling/collection, blocked and full-inventory
collection, chunk unload and restart, extraction and collection interruption,
and passage traversal. Tests authored, not executed here. The cave shader,
underground visibility, real RPG inventory/ore refinement, exact pickup
position persistence, and native performance remain pending.

## Remembered block damage and cross-chunk forest checkpoint

Mining now retains work by voxel coordinate and model ID for 12 seconds
after the last hit. Releasing LMB, moving the cursor or switching tools
does not erase it. Returning to the same block resumes its progress.
After timeout the block heals fully; replacement, removal and falling
block transfers invalidate the affected entries. Damage is temporary
session state, not written to SQLite. Cache limit: 128 damaged cells,
oldest expiry evicted first. At most 32 nearby loaded crack overlays
are rendered, using four progressive stages and cached meshes on the
actual cube/ramp/slab faces. No terrain remesh or extra collision shape
is requested for visual damage. Overlay refresh is 10 Hz. Timing, contrast
and stage appearance are initial tuning, not runtime-verified.

A new optional scene adds deterministic voxel trees to cave terrain:
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/outpost_forest_voxel_playtest.tscn

It uses outpost_forest_seed64012_v1.sqlite and inventory_forest_v1.
The original natural and cave world identities remain unchanged.
Integer descriptor bounds and clipping are reusable for larger structures.
Each tree has one deterministic 12-cell planning-region owner, a surface
anchor, trunk height and bounded canopy. Workers independently enumerate
intersecting regions, sample the same world-space ground and write only
their local intersection, including neighboring horizontal/vertical chunks.
Grass terrain outside the starter area and cave entrance corridor is
eligible. Natural log ID 19 yields the existing wood material; leaf ID 20
yields a leaf block (key 5 selects leaves for placement). Existing journals
default the leaf stack to zero. Trees are editable per voxel, not yet
whole-tree falling rigid bodies; support connectivity, transactional
multi-block felling, physical log drops and independent prop trees remain
open. No WFC city or global shared planner integration yet.

Focused tests:
    & $godot --headless --path . --script res://tests/voxel_block_mining_test.gd
    & $godot --headless --path . --script res://tests/voxel_forest_profile_test.gd

Expected markers: VOXEL MINING TEST PASS, VOXEL FOREST PROFILE TEST PASS.
Manually mine two blocks alternately, release LMB, resume within 12 seconds,
wait for healing, verify shape cracks and edit invalidation, then cross
chunk boundaries and mine logs/leaves, save and reopen. Tests authored
but not executed in chat. Verify both renderers and measure overlay and
generation costs before production adoption.

## Structural tree felling checkpoint

The existing forest scene and forest_v1 database remain in use. Mining a
natural log with LMB runs a bounded support-connected query over its
deterministic tree descriptor. If the upper trunk and canopy are disconnected
by the proposed cut, the matching connected cells are removed as one
journaled batch. Unloaded cells or player/camp obstruction defer the cut;
external full-cube support on the trunk or connectivity back below the cut
falls back to individual block mining. No ordinary placed wood blocks are
removed by the tree batch. The current identity check is descriptor + model
ID, not per-cell provenance: a player-replaced leaf at an original leaf
coordinate is indistinguishable from the original.

The batch records every removed cell before native terrain writes. Recovery
accepts original IDs or air at each recorded coordinate, refuses unexpected
values, and replays the entire batch before committing. The committed
transaction creates separate durable wood and foliage bundles whose counts
match removed logs/leaves. Collection consumes each bundle once; there is
no immediate inventory reward. A bundle that would overflow its stack
remains available (partial bundle collection not implemented).

After commit, the forest scene waits for the native trunk colliders to clear.
A short-lived rigid body with a simplified trunk collider and two batched
voxel meshes topples away from the player. Canopy collision and tree damage
to entities are not implemented. Up to four active/pending tree presentations
are permitted. After settling or a 2.8-second presentation timeout, wood and
foliage bundles spawn around the extraction anchor using the existing
physical pickup path. If collision publication is delayed beyond eight
seconds, or the game restarts, the cosmetic fall is skipped but resources
remain journaled. Exact landing coordinates and fallen-tree persistence are
not implemented. Cutting requires the existing mining inventory gate and
does not yet automatically fell trees whose supporting soil was removed.

Run:
    & $godot --headless --path . --script res://tests/voxel_tree_felling_test.gd
    & $godot --headless --path . --script res://tests/voxel_ore_drop_test.gd

Expected VOXEL TREE FELLING TEST PASS and VOXEL ORE DROP TEST PASS. Check base
and mid-trunk cuts, supporting placed blocks, unloaded chunks, obstruction,
bundle capacity, interruptions during terrain save/collection, and both
renderers. Tests authored but not executed here. No runtime/forced-crash or
performance claim. Future work: independent prop trees, better trunk/branch
physics and bundle landing placement, larger structures, underground camera,
RPG integration, meshing and Android.

## Mixed vegetation and surface settlement checkpoint

New optional scene:
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/outpost_settlement_voxel_playtest.tscn

Uses outpost_settlement_seed64012_v1.sqlite and inventory_settlement_v1.
Previous forest/cave/natural worlds are retained. The new profile inherits
caves, veins and voxel forests, but allocates some eligible tree regions to
independent prop trees instead. A region cannot generate both tree types.
Prop trees reuse existing Outpost oak/pine foliage meshes with simplified
trunk collision. Only loaded supported roots spawn, with a 28-unit spawn
radius, 34-unit retention radius, four candidate checks per 0.2 seconds
and a 24-prop cap. A removed support or occupied trunk hides the prop;
there is no permanent harvest record until chopping completes. Canopy
collision is visual-only. Hold LMB on the trunk to chop using Smart Tool;
progress is retained for 12 active seconds. The prop disappears when its
harvest journal commits, releasing four wood via the existing pickup
system. Harvested roots never respawn in this save, including after
restart. Prop trees do not yet use the whole-voxel-tree toppling animation
or have crack meshes; the HUD shows chopping progress. Placement in the
live trunk footprint is blocked. Root-support removal is not harvesting.

Surface sites are selected from deterministic 96-cell planning regions
with sampled terrain suitability and vegetation exclusion. A showcase
candidate is centered near X=-30, Z=24, subject to suitability checks.
The initial site contains a 21x21 stone courtyard/foundation, tower,
doorway, window openings, interior wooden treads and crenellated deck.
Generation clips the world-space descriptor into each requested block,
including vertical and horizontal chunk boundaries. Every placed voxel
is editable and persists using the normal native stream. Foundations
may replace shallow caves/ore; preserving underground sites and detailed
terrain fitting is future work. This is a simple authored procedural
template, not a WFC city or full RPG settlement. Tower traversal and
doorway accessibility remain unverified.

Focused regressions:
    & $godot --headless --path . --script res://tests/voxel_settlement_profile_test.gd
    & $godot --headless --path . --script res://tests/voxel_prop_harvest_test.gd

Expected VOXEL SETTLEMENT PROFILE TEST PASS, VOXEL PROP HARVEST TEST PASS.
Verify actual prop visuals, ray picking, collision, root removal,
harvest/restart/collection, both vegetation types, structure seam
consistency, tower access and renderer performance. Tests authored,
not executed in chat. Next: integrate existing Outpost RPG interactions,
larger site/city layouts and camera visibility; then renderer/native
optimisation and Android device tests. No release branch changes.

## RPG rules and crafting bridge checkpoint

Launch the separate opt-in RPG scene:
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/outpost_rpg_voxel_playtest.tscn

It uses outpost_rpg_seed64012_v1.sqlite and inventory_rpg_v1; the prior
settlement and production worlds are untouched. It inherits editable
settlement terrain, vegetation, cave/ore generation and physical drops.

The native ledger is the single authoritative inventory. An adapter maps
stable voxel material IDs to existing RPG string item IDs, reuses
scripts/inventory/carry_capacity.gd and scripts/progression/character_levels.gd,
and validates a frozen v1 subset of data/recipes.json. Copper ore maps to
copper_ore, not the copper wallet. No separate JSON player save is used.
The playtest starts without axe/pickaxe; existing sandbox scenes keep their
demo loadout. Crafted tools use the existing tool_wood and tool_mining slots,
and Smart Tool checks actual journal-owned tools. Existing mining power is
retained (2x tool work rate, not the legacy resource-node double yield).
Ordinary mining and collected drops award 2 XP per item, with corresponding
gathering skill XP. Crafting awards 8 XP. XP, equipment and extra crafted
items are derived from committed records on reopening; interrupted
journal-only craft/equip transactions are replayed. Existing journals are
readable without rewriting their records; old executables cannot read the
new RPG transaction kinds.

Original workbench/forge art and station activity are reused, with loaded
flat footprint checks and protected foundations. Workbench candidate
center is (3.5,-4) in X/Z; forge candidate center is (-9,-1). Approach
within 3.8 units of the station and use:
- F1: Woodcutter Axe, 4 wood + 2 stone, 1.7s.
- F2: Stone Pickaxe, 3 wood + 4 stone, 1.7s.
- F3: Smelt Iron Ingot at forge, 3 iron + 1 coal, 2.8s.
- F6/F7: toggle owned axe/pickaxe equipment.

Timed crafting spends ingredients only at completion; moving away cancels
the job. Crafted tools auto-equip. Duplicate tool crafts are refused for
this checkpoint; production quality rerolls are not yet integrated.
The carry adapter uses the existing base 36-unit capacity; direct gathering
checks room before removal, and physical bundles require space for their
whole amount. Ore may still be freed with a full bag, but remains a
journal-owned pickup until room is available. No equipped bag or specialty
weight modifiers yet. Floating gather receipts reuse the established
world-space +resource presentation style. The HUD is still the prototype
label interface; production menu, player combat, loot, equipment quality,
bags, quest/NPC systems, camera and mobile UI are not yet connected.

Focused regression:
    & $godot --headless --path . --script res://tests/voxel_rpg_integration_test.gd

Expected VOXEL RPG INTEGRATION TEST PASS. It exercises canonical recipe
parity, tool ownership, equipment toggles, craft costs, smelting, collection
XP and journal replay. Authored but not executed here. Verify both
renderers, actual station visibility/access, craft cancellation, tool
artwork, carry-limit handling and forced process interruption. Next gate:
live verification, then real inventory/equipment UI and actor/combat
integration using native terrain queries rather than legacy collision.


## Consolidated RPG and native WFC city checkpoint — 30 November 2026

This checkpoint supersedes the historical "not executed" statuses above for
the focused/native fixtures listed below. Draft PR #166 targets
feature/wfc-dual-renderer-support; do not merge or change Alpha/main/stable
without separate approval.

From the existing consolidated-playtest worktree, with the official v1.7x
runtime installed under addons/zylann.voxel:

    git pull --ff-only
    .\tools\play-voxel.ps1 -World City -Renderer Vulkan
    .\tools\play-voxel.ps1 -World City -Renderer OpenGL
    .\tools\test-voxel.ps1 -Native

The launcher defaults to City and the existing adjacent godot-runtime
installation; use -Godot to override the executable. If execution policy
blocks the script, invoke PowerShell with -NoProfile -ExecutionPolicy Bypass
-File for that process only. Do not change global execution policy.

City uses outpost_city_seed64012_v1.sqlite and inventory_city_v1.
Existing RPG, settlement and legacy saves remain separate. I opens bag,
G gear, C crafting near a station, LMB contextual attack/mining, RMB
placement, X shield, F8 toggles underground cutaway. The original player
script and presentation are reused with the native prototype motion
controller; the legacy movement loop is disabled. Original menu and
inventory controls consume the journal through adapters, not a second
player save. Gear crafting supports rarity/reforging and retaining the
best roll. Spear, iron blade and shield recipes use original costs.
Boar combat uses original actor/art and basic damage, loot and XP; hides
that do not fit go to durable overflow. Starter objective derives from
committed spear/kill history. Encounters are session-local; the full skill,
mana, HUD, bag, tombstone and NPC systems are not yet ported.

The WFC/BSP goblin city blueprint is generated once and mapped to native
voxel IDs, with a descending entrance beginning near X18 Z0, heading east
toward X64. The 88x88 chamber and architecture are native editable blocks,
not a separate legacy collider world. F8 cutaway is a render-only plane;
picking uses the matching visible ray origin. Population markers are
retained as data; inhabitants and encounter scripts are not yet connected.
City layout, underground traversal and rendering quality still require
interactive verification.

Verification of source aa1495401208f5b5b4f88dba8234daf6826b77cb:
- Native voxel evaluation, GitHub Actions run 46444008287, job 141936518871:
  SUCCESS. All 17 focused regression fixtures passed. The intentionally
  corrupt journal fixture logs a decode error as expected.
- Official v1.7x extension installed in CI. Both intent and terrain
  interruption checkpoints passed recovery and subsequent read, then
  native RPG and streamed city fixtures passed. These are orderly process
  exits at transaction checkpoints, not forced kills or power-loss tests.
- City plan produced 78,458 mapped cells, prepass 149.907 ms on CI; this
  is not an FPS or Android hardware performance result.
- Legacy Godot smoke run 46444008037, job 141936376992: FAILURE.
  Initial import, startup, controls, mobile layout, harvest/combat feedback
  and earlier suites passed. Android updater changelog assertions failed
  ("Changelog scroll starts collapsed", "Changelog opens a scrollable
  reading panel"), then invalid access on Nil at tests/android_updater.gd:72.
  Subsequent legacy steps were skipped. Cause/baseline attribution remains
  unverified; do not waive or mark this regression green.

Remaining acceptance gates: original specialist bags, fiber and additional
resources, live NPC/quest dialogue, city population/combat, complete abilities
and mana/HUD, persistent death and player position, continuous underground
traversal and raster/picking checks on both renderers, native profiling
before mesher/chunk or water changes, Android export/input/device tests,
and full legacy smoke remediation. No production scene or release changes.


## Specialist carry and native city population checkpoint

The City and RPG scenes now expose all six original bag recipes plus linen.
Loom is a protected station candidate near X=-2.5, Z=8; use C near the
appropriate station. Equip/unequip through I/G. Recrafting a bag increases
quality to a maximum of three stars (the existing +5 capacity per star and
specialist weight rules). Crafting, equip, discard, gathering and overflow
claims use the same journal-authoritative bag state; overloaded movement is
48% of the normal speed. Existing save identities are retained.

Surface fibre and reeds appear at stable four-cell grid addresses on loaded
original grass, outside the central camp. E collects the nearest reachable
patch within 2.8 units with line-of-sight, three items per patch, subject to
carry and stack limits. Patches are non-solid visual props, one harvest per
address per save, not a timed regrowth system; explore more ground for more
plants. They do not yet use LMB tool durability or the full harvesting UI.

The native WFC City scene now connects existing goblin combat population
and animated models to the native terrain. Population admission requires
loaded mesh and physical floor, uses the original bounded 12-actor/24-shot
population owner, and routes via bounded A* (144 visits, local 16-cell
extent) against actual edited voxels and two-block headroom. Defeated marker
identities are journaled once, granting 12 XP, one hide (or durable
overflow) and three coins. The same marker cannot pay twice after replay;
living actor HP is only retained for the current session. Original ranged
projectiles and telegraphed combat are reused; terrain-impact effects and
large encounters are not integrated with editable native terrain yet.

At 599c77b, CI run 46445777101 / job 141942838669 emitted all 18 focused
pass markers and native RPG, city and recovery pass markers. The run was
cancelled by a newer commit after the pass markers, so its overall
conclusion is cancelled, not green. Later population integration extends
the native city fixture to actual actor activation and defeat replay,
adds a route/reward fixture, and extends the native RPG fixture to check
loom and live forage. Their latest verification status must be checked
against the exact source commit. Run both renderers manually before
promotion; headless tests do not establish GPU visual/performance quality.


## Native gameplay HUD and weapon abilities checkpoint

The native RPG and City scenes now instantiate a focused subclass of the
original HUD, reusing its actual portrait art/mask, health/mana meters,
XP divisions, mastery orb, enemy target frame and round ability controls.
Inventory/equipment/crafting buttons open the original menu. F4 toggles
the old diagnostic labels; they are hidden during normal play. The full
legacy HUD controller (minimap/world map, co-op, consumable tray, touch
joystick and control settings) is deliberately not activated in the
native world because those dependencies are not ported. The layout and
art still require interactive GL/Vulkan and phone review.

Native skills retain the original character_levels.gd rules: Heroic
Strike rank 1, 6 MP, 7 s cooldown, 1.55x damage; Armour Break rank 3, 9 MP,
10 s cooldown, 1.15x damage followed by 6 seconds of 25% vulnerability;
Whirlwind rank 5, 12 MP, 13 s cooldown, 3.2 range, three hits (at 0,
0.3, 0.6 s), original 0.92 multiplier * 0.40 per tick, and 0.9 s rig
spin/trail. All hit candidates must be alive, in reach and have a clear
native ray. Whirlwind is cancelled when equipment changes or a menu
interrupts it. Mana is 35 max with 2.5/s regeneration. Health regen
resumes 6 seconds after damage. Mana, cooldowns and debuffs remain
runtime-only; mastery/skill XP are journaled. Ordinary successful
attack admission adds 12 mastery XP; ability admission adds 18 mastery
XP and 3 character XP. Mastery is capped at 540 (rank 10). A committed
mastery receipt precedes damage; it is not an atomic multi-actor combat
snapshot. Alt+1/2/3 or the radial controls cast skills; number keys
1–5 remain construction material selection.

Verification: prior bag/population checkpoint 18968d30 passed all 19 pure
tests, native recovery, live forage and city actor activation/defeat
receipt (run 46446804282). At 543b26ca, native evaluation run
46448421796 job 141951972235 SUCCESS: 19 focused tests, both native
recovery checkpoints/read, RPG live abilities/forage, and populated city.
The preceding run 46448258744 completed pure tests but exited 134 during
native extension import; succeeding full run did not reproduce that
failure. Added separate mastery journal regression afterward; verify
exact latest commit before promotion. The native abilities fixture uses
a controlled high-HP test target, not a complete live combat balance test.
Legacy smoke remains independently blocked by updater test; no release
branch or default scene changes.


## Player checkpoint and tombstone increment

The RPG/City worlds keep their existing save identities. The prior
09c0d94 native evaluation run 46448864214 completed successfully: all
20 focused tests plus recovery, live forage/abilities and city population
fixtures. Legacy smoke still failed at the updater changelog assertions.

A grounded player position is sampled at most five times per second.
Every 30 seconds, and on normal manual/exit save, a changed safe position
is journaled if no terrain transaction is pending. Restore pins the native
viewer at the saved position, waits for mesh publication, and requires an
actual floor and clear capsule. If unavailable or obstructed, startup
returns to camp. Position is a recent safe checkpoint, not every frame;
health/mana/cooldowns still follow runtime defaults on reopening.

Defeat transfers all carried resources, coins and gear to a durable
sequence-identified grave, archives bag stars and best gear rolls,
clears inventory/equipment, and clears the position checkpoint before
respawning at camp. XP, mastery and previously unclaimed world/overflow
loot are retained. A nearby last safe position is preferred for the
grave. Grave art streams near the player without solid collision; T
opens the nearest reachable grave using the original inventory storage
window. Recovery is partial as capacity allows, does not auto-equip
gear, and refuses an already-owned unique item so it cannot overwrite
quality. Empty graves disappear. A grave in subsequently edited or
obstructed terrain may need excavation to recover; no remote retrieval
or map marker yet. Failing transactions retain their intent and stop
the world rather than silently grant or delete resources.

Added tests/voxel_rpg_death_test.gd and expanded the native RPG fixture
to check actual actor defeat, position admission and grave storage
recovery. These new fixtures require their own completed CI result;
prior successful results do not verify this increment. Journal replay
fixtures simulate interrupted transaction boundaries, not power loss.
Run tools/test-voxel.ps1 -Native for the consolidated suite. Next:
NPC/quest dialogue, consumables, minimap/mobile HUD, larger encounters,
renderer and fluid benchmarking, Android verification, legacy updater.


## Native Diorama-inspired exploration minimap

The native RPG/City HUD now contains a circular bronze-rimmed relief minimap.
The prior Diorama implementation used a projected viewport, and its separate
underground path was not reused. This implementation uses one fixed circular
clip and cached world-aligned floor texture, north-up, with a smoothly
following player marker. It is a relief-style tile map, not a second 3D
world render. Surface and underground share the same frame and scale;
underground mode debounces for 0.35s and shows current elevation, lower
floors in blue-grey and higher floors in warm grey. The nearest discovered
stratum per X/Z within six vertical cells is displayed; other strata are
retained independently. Unexplored or unloaded passages are not invented.

The bounded radius-five discovery pass checks resident floor and headroom
and physical line-of-sight every 0.3s. Descending paths reveal as approached;
a wall or unseen bend blocks discovery. Natural surface-relative depth
determines underground mode (not the projected city polygon). The map is
journaled in batches every ten seconds and normal manual saves; terrain
mutations invalidate previously discovered floor/clearance samples during
journal replay. Known nearby tombstones appear on the matching layer.
Discovery is local and approximate, not a complete dungeon route planner.

The prior position/death checkpoint f0be86e passed native evaluation
(run 46474086638); legacy smoke remains failed. Added pure exploration
fixture and extended native city fixture to check known gate floor,
unknown distant passage and underground map mode. Latest minimap CI and
interactive GL/Vulkan visual checks are pending. No actual screenshot
or device frame-time claim; the diamond-transition fix is architectural
and needs live traversal review. Full expanded world map, floor selector,
camera-relative rotation and mobile layout remain pending.


## Expanded layered Diorama map

M opens/closes the full-screen map; the minimap's Map button also opens it.
Escape closes it without exiting the game. Normal wheel movement selects
the next higher/lower discovered floor elevation; Ctrl+wheel zooms.
Drag pans, Rotate turns the isometric relief by 90 degrees, Center returns
to the player, and Overview fits the entire local explored vertical relief.
The selected cutaway hides floors above its ceiling and displays up to
12 blocks of lower explored terrain. The overview includes all known
local elevations. Surface/ramp/slab geometry is projected from stored
native voxel floor coordinates rather than flattened X/Z pixels. Actual
right-angle descending passages and independently explored stacked floors
therefore retain their shape. No procedural undiscovered city geometry
is rendered. The display snapshots committed and pending exploration when
opened; reopen to refresh subsequent changes. It is an axonometric relief
of discovered floors, not a full mesh of every wall or ceiling. Untraversed
vertical shafts without discovered floors are not represented as complete
volumes. Region radius 64, maximum 6000 nearest tiles; pan rebases the
region. Map opening blocks movement/mining/build input, not the live
world simulation; enemies can still attack and defeat closes the map.

Added tests/voxel_diorama_map_test.gd and a native city fixture for map
opening/closing, layer filtering, overview and rotation. Prior minimap
checkpoint c0d7dc2 (run 46476218975) passed all 22 focused tests, but native
extension import aborted with exit 134 before native fixtures. Latest
expanded-map tests and actual visual inspection are pending. No release
branch changes.


## X-ray cave focus increment

The previous expanded Diorama checkpoint 186712e passed native CI
(run 46477278620); legacy smoke remains failed. This increment changes
the presentation from a narrow floor slice to an explored-cave focus:
M selects the current/nearby known underground component, click another
explored tunnel to change focus, Fit tunnel frames its full recorded
extent, and scroll moves the terrain clipping plane without translating
the map camera. Grass/surface tiles above the selected elevation vanish.
The selected component remains bright at every clipping height, other
local known caves remain subdued background context, and unknown tiles
are never drawn. Selection uses cardinal neighboring floor samples with
at most one voxel height difference; stacked floors are not connected
merely because their X/Z overlaps. This is inferred connectivity, not a
record of exact traversed edges or complete solid/air volumes. Focus
traversal is capped at 6000 tiles; background is capped at 6000 nearby
tiles within a 64-block radius. Very large connected systems may require
later chunk-indexed graph and relief batching; vertical ladders/shafts
without continuous recorded floor samples are not connected automatically.
Existing exploration save format is unchanged.

Added focused X-ray clipping assertions and native city fixture checks
for selected component retention and invariant camera focus. Latest
increment awaits exact-commit CI and actual visual/performance checks.


## Automatic cave focus, cooking and camp quest increment

The map now automatically focuses only the player's current explored
underground component (same X/Z floor, one-cell vertical tolerance for
ramps); surface players do not select nearby caves. Manual selection is
removed. The current component is fitted when opening/recentering;
clipping retains it, and other explored caves remain background context.
No mob markers are drawn on either native map. Exploration still uses
local physical visibility and bounded radius, a proxy for illuminated
terrain rather than actual torch/light-volume coverage.

Campfire recipes now include camp meal (40 HP), herbal tonic (65 HP)
and mushroom stew (75 HP), with berries, herbs and mushrooms at stable
forage coordinates. The existing E forage action collects them. Q uses
a potion and H uses food (E remains reserved for forage); inventory
quick-slot assignments and single-use item deductions are journaled.
HUD quick slots use the existing art and display counts. No consumption
at full HP. A crash after the item deduction but before the runtime heal
does not duplicate the item; HP itself is still runtime-only.

The prior c3f678e compile failure was repaired at b47baa4. All 24 focused
regressions passed (run 46482524080); the native phase was blocked by
an editor import abort (exit 134). CI now retries that exact import
failure once and retains both logs; any failed retry or test still fails.

The camp quartermaster uses existing modular adventurer art with a cape,
idle motion, player-facing rotation and quest marker. The NPC is placed
on checked/protected ground near the camp. F opens a small modal dialogue
when within range and line of sight; movement/mining and new ability
input are blocked while open, but the world is not paused. Accept the
starter quest, craft a spear or iron blade, defeat a boar, then return
for 20 XP and 10 coins. Existing accomplishments count. Acceptance and
the one-time reward are journaled, including through death/replay.
The model is provisional; NPC pathing, general dialogue trees and
procedural quests are not yet implemented. Added focused replay and
native interaction fixtures; latest quest integration requires CI
and desktop visual verification. Alpha/main/stable remain untouched.


## Minimal native touch and torch integration

The prior full checkpoint 0e9536e passed all 25 focused regressions and
the complete native suite (46483463367), including live quest, consumable,
death, city population, minimap and expanded-map assertions.

Native RPG/City enable touch controls automatically on mobile; desktop
can preview using tools/play-voxel.ps1 -Touch (mouse emulates one
finger). Independent finger IDs track the movement stick, held mining
or attack, and shield. Tap the world to aim, then use HIT or BUILD.
JUMP retains the experimental quick second-jump placement; EDGE
toggles the existing bridge guard, MAT cycles block material, FORM and
TURN choose shapes, USE handles a reachable quartermaster, tombstone
or forage, LIGHT toggles the torch, SAVE checkpoints. Existing skills,
food, bag, gear, crafting, and map buttons remain. Map adds touch zoom
buttons and Higher/Lower clipping. Native world uses existing validated
rays, transactions, collision admission and single physics controller;
no emulated mouse world edits. Modal UI, focus loss, defeat and
transactions clear touch state. Android back dismisses UI or requests
save/quit when safe. Layout is landscape-oriented and not yet device
calibrated.

Torch automatically lights on descent until manually toggled (L on
desktop, LIGHT on touch). Underground discovery requires the torch on,
with local physical line of sight and a maximum five-block distance
from the equipped light origin. Previously discovered tiles remain
known after extinguishing. This is a bounded player-light approximation,
not a complete illumination buffer or persistent placed-torch system.

Added independent synthetic touch regression and enabled the touch
bridge in the native RPG test; extended native city fixture to check
darkness and automatic torch activation. Exact-commit results pending.
No real Android export or device performance claims; physical multi-
touch, graphics, controls and cutaway need hands-on validation.


## Optimization stage 1: generation, map and telemetry

Baseline 6c6072f passed the full native evaluation (46488160008).
The legacy smoke job progressed beyond the repaired updater test but
failed at pixel UI assertions (finger-sized smart interaction and timer
without work actions); this separate failure is not fixed here.

Cave generation now reuses the natural height/material prepass, uses a
job-local packed noise lattice instead of eight dictionary lookups per
voxel, rasterizes only ore descriptor bounding boxes with original
first-descriptor priority, skips air columns and batches runs of changed
voxels. Seed, noise equations, material IDs, world database and save
identities remain unchanged. The frozen reference comparison covers
24 buffers of different sizes and positive/negative origins, including
entrance, lower bounds and air. Its timings measure GDScript generation
and a fake packed buffer, not native C++ mesh construction, GPU or FPS.
No speedup claim until the benchmark result is available.

Minimap texture rebuilds are driven by changed exploration revision,
stratum or viewport movement beyond the one-cell margin. Nearest-first
search preserves the lower-floor tie rule. Player heading/position
redraw independently. Stationary cache fixture checks no repeat builds.
HUD updates at 15 Hz, hidden debug formatting is skipped, visible
diagnostics run at 4 Hz and cutaway uniforms only update on changes.
Gameplay simulation, physics, streaming radius and geometry fidelity
are unchanged.

F9 or tools/play-voxel.ps1 -Perf enables the rolling 360-frame sampler.
Logs include p50/p95/p99/max frame times, CPU/physics time, draw calls,
primitives, Godot tracked static memory, node count, map rebuilds and
available VoxelTerrain statistics. Memory is not OS process RSS, and
headless draw counters are not meaningful GPU measurements. Compare
Vulkan and OpenGL at identical resolution, same player location and
route, after streaming settles; measure camp, traversal and populated
city separately. Save logs in .voxel-test-logs. Tests include percentile
and bounded history checks. No runtime FPS claim until device runs.

Next: verify exact-commit CI, evaluate actual streaming and renderer
logs; investigate expensive city actor routing and journal growth,
then choose chunk/radius/shadow budgets based on measured costs rather
than changing saved world geometry. No Alpha/main/stable merge.


## Optimization stage 2: city generation and AI scheduling

Stage 1 c995ec4 passed all 28 focused tests and native fixtures
(run 46538335111). The 24-buffer frozen-reference generation comparison
reported 656.393 ms reference and 185.584 ms optimized (3.54x);
every voxel matched. The stationary minimap cache assertion passed.
These are Linux CI algorithm timings, not device FPS.

City navigation now memoizes cell samples and walkability only for the
duration of a single synchronous A* request. Each new search reads
current resident terrain, including edits/unloading. A native owner
budget allows one A* search per physics frame; denied requests return
null (deferred, not unreachable), which existing actors retry while
retaining their previous route. Existing visit limit and movement
admission are unchanged. F9 logs routes, deferrals, timing and sample
counts plus live actor/projectile counts.

Goblin render batches skip unchanged bone transforms and visibility.
Native city only enables a 20 Hz render-pose mirror beyond 14 blocks
from the player. Nearby actors keep full-rate poses; source animation,
attacks, collisions and physics remain at their existing cadence.
Distant animation fidelity is a provisional optimization choice, not
an established device benchmark. F9 reports bone writes/skips.

A chunk entirely within the immutable city overwrite bounds no longer
generates discarded natural caves, trees and ores. The chamber uses
rectangular air/foundation/roof fills and writes authored solid cells.
Partial chunks still generate underlying terrain. The independent
fixture compares the full output with the original chamber formula;
save format and world identities are unchanged.

Windows launcher supports -ViewDistance 40, 48, or 64 alongside
-Perf and -Renderer Vulkan/OpenGL; the default remains 48. Native
terrain and player viewer agree on the requested radius. 40 is an
experimental smaller radius with margin beyond the city retirement
distance; verify collision admission and visual reach on device.
Logs include radius in their names and stream telemetry. No distance
or shadow settings are silently reduced.

Latest stage 2 tests require exact-commit CI. Next: compare actual
Vulkan/OpenGL logs at identical locations, inspect actor/stream spikes,
then consider distant terrain LOD handoff, lighting budgets, journal
compaction and fluid simulation. Legacy pixel UI smoke failures remain.


## Optimization stage 3: opaque falling-tree mesh

The transient falling tree previously instanced a complete BoxMesh per
log/leaf, including all internal faces. It now builds one indexed visual
surface, removing adjacent opaque faces and merging coplanar rectangular
faces only when material IDs match. Catalog tint is retained as vertex
color with sRGB conversion. The existing trunk collision, mass, motion,
resource drops, save schema and native terrain mesher are unchanged.
This helper is intentionally limited to small opaque, untextured cube
sets, not partial shapes or the streamed terrain's AO/UV/cutaway rules.

The tree regression compares every emitted unit face against independent
neighbor checks, checks triangle winding and mesh index counts, and logs
naive/exposed/greedy triangle counts for a solid prism, mixed materials,
actual forest descriptor and isolated negative-coordinate cube. A solid
3x3x3 prism has 324 naive triangles and 12 greedy triangles by design.
Execution and live rendering remain pending. This reduces transient
geometry only; do not infer sustained city FPS or native terrain gains.


## Native terrain mesher comparison gate

Falling-tree checkpoint 0b14399 passed native voxel CI (46547634629).
The new standalone comparison uses identical immutable padded 18^3
buffers (16^3 center) with air, solid, fully buried, stepped terrain,
winding cave, enclosed city and checkerboard cases. Seven benchmark-local
opaque cube material IDs are shared with the legacy palette; these are
not native saved-world IDs. Input construction, warmups and geometry
validation are outside the seven measured builds. Stock VoxelMesherBlocky
is run with AO disabled and enabled. The existing legacy GDScript greedy
path includes mesh publication; optional installed OutpostNativeMesher
adds a C++ path. No installed extension means no C++ result. Both runners
execute the test after native gameplay fixtures and preserve JSON log rows.

Run from the evaluation worktree with the imported native Voxel Tools
extension:

    & $godot --headless --path . --script res://tests/voxel_mesher_comparison.gd

Each path reports vertices, triangles, surfaces, median/max microseconds.
Independent neighbor enumeration checks oriented plane area and mesh
bounds, plus known empty and solid results. Area equality does not prove
identical face coverage, materials, UVs, AO, or custom shape collision.
The legacy mesher uses different vertex attributes/shading. Timings are
synchronous mesh-build and ArrayMesh creation costs, not pure kernel
comparisons, GPU timings or streaming throughput. Official API reference:
https://voxel-tools.readthedocs.io/en/latest/api/VoxelMesher/

The dedicated CI installs Voxel Tools only; legacy C++ needs its separately
built trusted artifact. Exact-commit results, actual generated terrain
samples, AO/shape parity, physical edits, cutaway and hardware traversal
remain gates. No terrain, collision, saves or gameplay defaults changed.


## Verified comparison and paired C++ gate

3ffbe98 native CI passed (46548098348). Synthetic measurements below use
stock AO on and include synchronous mesh publication (microseconds):

| Case | Stock triangles | Greedy triangles | Stock median us | GDScript greedy median us |
|---|---:|---:|---:|---:|
| Solid | 3072 | 12 | 310 | 1587 |
| Terrain | 914 | 458 | 108 | 2525 |
| Cave | 910 | 82 | 147 | 1763 |
| City | 2432 | 276 | 233 | 2212 |
| Checker | 24576 | 24576 | 2287 | 59658 |

The falling-tree actual descriptor fixture reported 1212 naive, 396
exposed, and 172 greedy triangles. Legacy smoke failed the existing
pixel UI finger-sized smart interaction assertion (46548098357).

Do not replace stock C++ terrain with GDScript greedy: generation cost
would regress. The native evaluation workflow now builds the existing
optional OutpostNativeMesher on Linux from the same repository revision,
with its existing pinned godot-cpp SHA and SCons version. Ordinary
native gameplay tests still run before installing that second extension.
A separate headless comparison requires actual registered C++ and packed
geometry results, never an unnoticed GDScript fallback. Logs are retained.

The comparison also obtains padded blocks from the actual cave profile
and WFC city plan, using a reversible per-fixture mapping to the seven
legacy cube palette entries. Original material distinctions and occupancy
are preserved, but colors are benchmark-local. Candidate origins with
ramps/slabs, no visible faces, or more than seven distinct nonair IDs are
rejected; this deliberately selects comparable cube-only samples rather
than claiming coverage of every generated region. The test requires a
surface, cave and city sample and logs origins and mapping. No writes to
SQLite or the live world. New CI results pending; no hardware FPS claim.


### Generated-world results and paired import repair

At ad9234d, run 46548744807 passed the ordinary native suite including
all ten mesher fixtures. The generated surface (0,-8,0), cave (24,-24,8)
and city (80,-40,0) produced stock/greedy triangle counts 1342/494,
2324/1218 and 876/404 respectively. Stock AO median synchronous build
costs were 167, 321 and 101 us, versus GDScript 3809, 6450 and 3178 us.
The C++ library compiled and descriptor was installed, but the editor
aborted at shutdown (134) after import; paired results do not exist.

The paired import now retries only exit 134 once, retaining both logs
and failing on any second failure or script error. Strict mode requires
the packed C++ path for every fixture. The comparison additionally
clips projected triangles against individual unit squares and checks
twice-area per occupied cell and outward normal against independent
voxel adjacency. This catches misplaced surfaces that preserve aggregate
plane area. Validation is outside timed builds. It is still not proof of
identical AO, material, UV or collision behavior. Exact-commit CI pending.


## Experimental native worker integration

Paired C++ benchmark b309014 passed (46549556229), including all ten
unit-face area checks. Generated surface/cave/city stock AO medians
170/312/103 us, legacy packed C++ 102/202/84 us. Checker 2295/3170 us.
These legacy timings do not predict the integrated worker's costs.

The VoxelMesher C++ worker interface is internal; the separate legacy
GDExtension cannot replace it as a script-defined mesher. The experimental
implementation is in https://github.com/Smurfis/godot_voxel/commit/9eaa2583e8cd3a1b84e1385f53ca820ea33ebdf6
(branch outpost/untextured-greedy, based on the existing source pin).
It retains stock visibility, AO calculation, physics output and mesh
publication, then merges only canonical full opaque cube faces with
uniform equal vertex color and the same model/material ID. Nonuniform
AO, partial models, fluids, LOD and separate collision buffers are not
merged. UVs stretch, so the property must only be enabled for materials
that do not sample UVs. The postprocess adds CPU work and may not beat
stock construction; no integrated performance result yet. The fork has
standalone kernel and Linux editor build CI. No submodule pin update or
change to the official installed v1.7x runtime.

After building and verifying a compatible custom extension, use an
isolated playtest copy (not the production addon or saves):

    $env:OUTPOST_REQUIRE_FORK_GREEDY = "1"
    & $godot --headless --path . --script res://tests/voxel_mesher_comparison.gd
    Remove-Item Env:OUTPOST_REQUIRE_FORK_GREEDY
    .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -Perf -NativeGreedy

The flag fails with the stock binary rather than pretending to enable
greedy. The benchmark compares fork AO on/off with stock on/off on
identical buffers, checks each unit face's area and requires the solid
fixture to merge. This is not yet a mixed-shape or raster/color parity
proof. Run recovery/RPG/City fixtures with --native-greedy and inspect
actual edits, collision, ramp/slab traversal, cutaway, torch and GL/Vulkan
captures before considering a new runtime pin. Current defaults unchanged.


### Custom-runtime live validation gate

7e993b8 ordinary stock native CI passed (46551179647). The separate
native-fork-greedy workflow now checks out exact fork commit 9eaa258 and
its pinned bindings, compiles the standalone kernel and Linux editor
extension outside the project, writes a CI-only Linux descriptor and
records the binary SHA256. It installs no upstream release alongside the
fork. The normal upstream CI remains separate. The fork's push-only CI
status was not observable through the current connector.

The native runners now have a strict opt-in: VOXEL_NATIVE_GREEDY=1 on
Linux or -Native -NativeGreedy on PowerShell. They pass --native-greedy
to every live recovery/RPG/city fixture and require the custom benchmark
method. A new mixed fixture places cube, ramp and slab at x=15,16,17
above the terrain, verifies actual streamed collision heights at three
sample positions per shape, destroys the cube, verifies its collider
is removed and other shapes remain, then reopens a separate process to
verify both journal inventory and collision after reload. It uses isolated
save slots and deliberately bypasses player reach for suspended test
sentinels, not normal placement gameplay. It runs in stock CI too.

These are new tests, not completed verification. Source build access,
full compilation, exact-commit stock/fork tests, material/AO rendering
and actual hardware streaming performance remain outstanding.
## Native lighting budget experiment

The native lab sun already uses the existing shadow-off default. The
original actor's equipped torch may cast expensive dynamic point shadows
on desktop. Native RPG/City now support -TorchShadows Off (default is
Default, preserving authored settings). This disables shadow_enabled
only on Light3D descendants of the equipped torch at actor construction,
including optional effect lights present at setup. Light range, energy,
visibility, effects, torch state and line-of-sight map discovery remain
unchanged; no global light or material changes. Dynamically added effect
lights after setup are not covered. Focused tests cover the subtree and
an unrelated light. F9 logs main viewport visible/shadow draw calls and
primitives and torch visibility/counts; backend counters may be zero or
unsupported. No claim of GPU timing or graphical parity.

Compare after streaming settles, at the same underground location and
resolution, with the torch lit:

    .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -Perf -TorchShadows Default
    .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -Perf -TorchShadows Off

Repeat with OpenGL. Logs include the requested preset. Keep existing
save identity and radius, and avoid comparing surface/underground or
cold/settled phases. Actual Radeon and Android results are pending.
This isolated increment is on feature/native-lighting-budget so the
ongoing paired C++ run is not cancelled by a new push. Do not merge
until both branches have been reconciled and validated.


## Native gameplay camera aperture experiment

M is a read-only explored floor diorama (voxel_diorama_map), with the
selected connected tunnel intentionally visible through its floor slice.
The gameplay camera previously discarded every terrain fragment above
floor(player.y)+3 whenever the city/entrance cutaway was active. They are
independent views; do not synchronize map floor scroll with gameplay.

City -LocalCutaway / --native-local-cutaway opts into a bounded disc
projected along orthographic camera rays to the same clipping height.
The disc follows the player's projected position, with radius 8 blocks
on the approach and 13 within the city. The shader and CPU ray origin
use identical plane projection and radius; outside rays retain stock
terrain and are not advanced through it. F8 disables the whole cutaway.
The default is unchanged. No native terrain data, collision, discovery,
map controls or persistence modified. This is a geometric aperture,
not a connected-room mask; nearby unrelated caves can still be revealed
inside its footprint. It may leave foreground rock obstructing the view;
actual screenshot comparison is required before promotion.

Compare on the same save or isolated walk slot, default vs:
    .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -Perf -LocalCutaway
Repeat on OpenGL. Pure projection and native city tests check boundary
and picker behavior; headless checks cannot establish raster quality.


## Lossless native ledger packing (experimental maintenance API)

Ordinary gameplay still writes immutable numbered commit files and one
pending intent. The new explicit compact_history(max_batches=1) method
can pack complete 64-record batches of old history into checksummed
immutable pack files. The genesis record and newest loose commit remain.
It validates the entire history before deleting files, writes via the
existing temp-and-rename path, verifies the published pack and only then
removes identical loose records. An interrupted process can leave both
forms: the loader compares duplicate records and rejects mismatches,
invalid checksums, missing batches and gaps. Every transition is still
replayed in order, including all derived RPG state and pending intent.
This reduces file count and potentially file-open overhead, not replay
algorithm complexity or necessarily bytes on disk. No automatic gameplay
caller and no production migration. Back up the entire SQLite/journal
pair before any manual maintenance; do not invoke while another writer
is running. Old builds cannot read packed saves and fail on sequence
gaps. No cross-process/power-loss guarantee beyond the existing contract.

The focused pack test simulates multiple batches, exploration, position,
interrupted cleanup, conflicting duplicates, pending recovery and invalid
pack data. Both platform runners run it. CI and performance unverified.
The previous aperture test compile failure was corrected by explicitly
typing the direction loop and derived points (46555428408).


## Native-profile distant terrain LOD experiment

The older continental LOD uses a different height generator, so it must
not be reused unchanged in the native world. The new native adapter
samples the current settlement profile on a shared four-block lattice
(25 vertices / 32 triangles per 16x16 tile). No collision, shadow, map,
water, navigation, ecology or save ownership. 72 attached tiles max,
one new mesh per 150ms; fixed radius 7 tiles. Camera range unchanged.

VoxelTerrain mesh_block_entered/exited signals track resident mesh blocks
by X/Z across all heights (including empty meshed blocks). Retire a
proxy immediately on enter; a 32-block mesh reserves all four tiles.
Before publication, reserve viewer distance plus one mesh-block margin.
Historical edited columns are derived from journal replay and finish,
including every tree-fell cell and fall destination. No schema change.
The camp, cave entrance, WFC city/approach and deterministic site bounds
are excluded. No proxy when underground, restoring, pending or viewer
separated from player. No proxy authorization for player motion.

Run in the current evaluation worktree:
    .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -Perf -DistantLod

Compare same camera/position with the flag absent, repeat OpenGL. F9
reports tile/build counts, theoretical triangle count, peak CPU build
microseconds and resident columns. A conservative exclusion can leave
a gap around native terrain, particularly while loading; no seamless
handoff or FPS benefit claimed. This prototype does not add a wider
camera, stitch native edges, approximate edited columns or draw trees.
API reference: https://voxel-tools.readthedocs.io/en/latest/api/VoxelTerrain/

Prior checkpoint 99feed8 passed all three CI checks, including journal
packing and aperture tests. New LOD fixtures and actual renderer review
remain pending.


## Flowing water lab (stage 1)

Run .\\tools\\play-voxel.ps1 -World Water -Renderer Vulkan (or OpenGL).
This is a separate native natural terrain lab with its own SQLite and
inventory journal. It pours a small demonstration volume above ground.
F7 pours a finite cell at the normal nearby cursor target; F6 explicitly
clears session water. Water is an independent sparse simulation, not a
placeable/mineable solid type. Existing worlds, catalog IDs and terrain
saves are unchanged. Water itself is deliberately not persistent yet.

Each occupied air cell holds 1-8 units; gravity fills the cell below
before lateral equalization. Unknown cells block flow; unknown below
also prevents sideways flow until support is known. Partial terrain
shapes conservatively block full cells. Budget: 256 occupied cells,
2048 units, 32 visits per 150ms tick; one batched noncolliding translucent
mesh with height-dependent tops and sides; no dynamic shadows. Existing
solid placement and falling sand are blocked in wet cells in this lab.
Unexpected blocked fluid retains its mass but is hidden until air returns.
The pure fixture checks conservation, bounds, unknown deferral and
blocked cells. Native fixture uses a fresh slot and checks actual tool
cells, first downward transfer, volume and mesh after 24 ticks, no solid
journal mutations. No CPU/GPU results yet. Water persistence, displacement,
swimming, source blocks, ocean/lakes and City integration remain future.

2ee4cb6 passed pure LOD regression but failed live RPG subclass loading
(46658707013); main smoke and Alpha Diorama passed. Explicit type on
LOD enable predicate is a candidate fix, not a confirmed diagnosis.
Both regression runners now explicitly load RPG/City/Water scripts.


## Live RPG/City water integration (stage 2)

The prior checkpoint 8919233 passed all three CI workflows, including
native water and the local-cutaway/LOD City fixture. Enable the same
bounded water overlay in the actual native RPG/City, not just the lab:
    .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -FlowingWater -Perf
    .\\tools\\play-voxel.ps1 -World Rpg -Renderer OpenGL -FlowingWater
F7 pours at the nearby solid voxel face, F6 drains all session water;
POUR/DRAIN buttons use touch aim (tap a block first) or desktop aim.
The feature is opt-in, starts dry and does not generate lakes or oceans.
Native loaded air cells are authoritative. Wet cells block build, hop
and falling sand; prop trunks and reserved camp volumes block flow.
Fluid remains independent of the solid ledger and map; no swimming,
water source item, displacement or persistent water yet. Unloaded or
unexpectedly obstructed fluid is retained but not displayed.

The water mesh includes adjacent side occupancy in its rebuild key, so
mining a wall or streaming a boundary updates faces even with no flow.
Water shader receives the same city global/local cutaway uniforms; no
collision or picking changes. F9 prints units, cell/visit/move counts,
mesh builds and peak combined CPU tick microseconds. No GPU measurement.
Focused mesh and native gate tests verify the changed contract, pending
exact CI. Android packaging branch remains unchanged while it builds.


## Protected native Outpost hub priority

Run .\\tools\\play-voxel.ps1 -World City -Renderer Vulkan -NativeHub -Perf
(or Rpg). New isolated v2 hub SQLite/ledger identity; old saves unchanged.
The hub is generated in native voxels (foundation, paths, walls, four
open gates, portal arch) at x=-13..13 z=-10..10 y=-5..8. Both solid and
air within that explicit volume are protected before props spawn. No
infinite vertical claim; terrain outside remains editable. Existing
camp furniture, crafting stations and NPC use the same physical ground.
Portal is a protected native arch and deliberately marked UNBOUND;
not a working dungeon transport until native encounter ownership exists.
City uses the same profile outside its existing WFC snapshot.

City visual scheduling uses a padded world-space frustum sphere every
200 ms. Off-screen Goblin rigs are hidden and their render-pose mirrors
sleep; on re-entry pose caches are invalidated. AI, authoritative physics,
collision, attacks, warning effects, projectile logic, death/HP receipts
and existing 24/32-block population spawn/retire hysteresis are unchanged.
F9 logs visible/culled and pose writes/skips. This is screen-frustum only,
not terrain occlusion detection or trigger-based spawning. Real frame cost
and visual pop-in still need phone/renderer tests.

Next work: native hideout renewal admission and durable generation IDs,
with occupant-safe closure and bounded structure-only regeneration; native
portal destinations and trigger-aware residency. No Alpha/main/stable changes.


## Native title and portal courtyard (v3)

Launch .\\tools\\play-voxel.ps1 -World Outpost -Renderer Vulkan -Perf
or City -NativeHub. The native title variant reuses original artwork and
shows five selectable expedition previews, with original white/green/
blue/purple/orange quality colors and 1–5 stars. Enter Outpost launches
the actual native City world, with a separate v3 hub save (v1/v2 left on
disk). Continue uses that same save; no destructive new-game option.
Original large portal mesh remains in legacy scripts. Native courtyard
uses physical smaller arches plus a taller grand Ember Crown gate.
Only Goblin Mineshaft route is available in City; F or touch USE within
reach travels to the surface approach at X16 Z0 if loaded, supported and
clear. No dungeon instance or automatic reward, return by walking.
Other four destinations explicitly locked. No full dungeon rehaul yet.
Native title disables passive release checks; original title remains
available for legacy builds. Exact CI, graphical and APK export pending.
Hub fixture previously timed out; candidate wall ray inside crenellation
now starts above it and prints station/portal readiness on failure.


## Oval portal and entry UI

Decorative meshes on existing protected native v3 arches; no terrain or
save migration. Five embedded stars, gold oval trim, animated GL-compatible
energy, shallow ornamental treads and a planted sword. Treads are cosmetic,
not collidable stairs. Three mesh instances per resident portal. Title uses
matching oval icons. Original grand stone portal remains intact.
F/USE opens a modal with rarity, description, lock status, back and enter.
Only Goblin Mineshaft route can confirm in City. Player approaches via
existing collision-aware movement; red/blue rim overlay, short channel,
health-loss/timeout/pause/back cancellation and existing validated surface
landing. No invulnerability or simulated dungeon completion. Focused
presentation tests check mesh counts, locked button and overlay restore;
real renderer and movement verification still pending.
