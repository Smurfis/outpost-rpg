# Outpost consolidation: next session

Latest recovery progress after `21a4fdcf`: a validated single-area version 2 startup now preloads its regional pages, pins and publishes its whole section footprint, and checks synchronized native collision and shadow-casting visuals without releasing the barrier. The actual RPG headless fixture reached 18/18 sections; a controlled stop after one section and subsequent process restart also reached 18/18. This is not an abrupt-crash test, a graphical inspection, a barrier release or playable ownership. See `DEVELOPMENT_TODO.md` for remaining admission, persistent-owner, props, cutaway, streaming, origin and backup requirements. The next step is to separate persistent ownership from pending barriers and safely validate/release a fully recovered area; keep island editing disabled.

Portal presentation was updated after the recovery checkpoint: the shared oval art now has gold/rarity details on both sides, a shader vortex on both desktop and conservative mobile paths, and smooth camera-facing Y rotation with its interaction shape following. The focused portal test and controlled Radeon OpenGL/Vulkan Mobile captures passed; see `DEVELOPMENT_TODO.md` for evidence and outstanding actual-game/Android checks. This does not alter island ownership work.

## Reported landscape lines: diagnostic checkpoint

Follow-up: `.render shadows off` disables the existing sun and torch shadow casters while retaining light and ambient energy; `.render shadows on` restores the normal budget, which may itself leave shadows off on mobile or underground. Numeric shadow-atlas options remain available. Headless `render_shadow_diagnostic.gd`, `render_water_diagnostic.gd` and `renderer_camera_chat.gd` passed. Sun rotation and optional two-split 72-unit shadow settings are present; the current setup does not explicitly set directional bias/normal bias. The user's moving diagonal surface lines have not yet been reproduced or attributed. Compare matched actual-game views with water and shadows independently toggled, then investigate the confirmed system; keep normal shadows enabled after diagnosis.

The owner reports prominent lines across grass/terrain, possibly screen-wide and more visible at elevation. The cause is **not established**. A GM-only `.render water off` / `.render water on` switch now discards/restores pixels from the existing shared coastal-water shader; swimming, collision, water state and saves are unaffected. It covers the original water horizon, chunk water and continental flood/water nodes that use that shared material. It does not claim to hide every possible separate water material. The setting is temporary and resets on a new game. Tab completion includes the command.

Code inspection: `coastal_water.gdshader` is opaque, depth-writing, unshaded, has a nearest-filtered island mask and no screen/depth sampling; overlapping water/terrain depth remains a hypothesis. `greedy_atlas.gdshader` uses nearest-filtered atlases, half-texel insets and world UV `fract`; seams/precision remain possible and no mipmap-bleeding diagnosis is established. The actual RPG camera is orthographic with 72 gameplay / 120 developer far distance; compare precision and geometry before adjusting. Mainland LOD curtains/vegetation/haze are controlled by `OUTPOST_LOD_CURTAINS`, `OUTPOST_LOD_VEGETATION` and `OUTPOST_LOD_HAZE`; test one at a time. `.render shadows 1024|2048|4096|default` adjusts the atlas, not an on/off switch. Do not interpret a change in visual lines as proof without controlling camera, time and location.

`tests/render_water_diagnostic.gd` passed headlessly and in a small Radeon OpenGL fixture, with on/off captures visually inspected under `D:/Projects/outpost-test-evidence/water-diagnostic-graphical/Godot/app_userdata/Outpost/`. `tests/renderer_camera_chat.gd` passed headlessly. This is not an in-game landscape reproduction or a Vulkan/Android test. Next playtest: capture the same elevated scene with water on/off, then compare LOD settings, shadow configuration, camera depth and section/atlas seams separately; preserve the normal appearance afterwards. No root cause or performance improvement is claimed.

Checkpoint: 3 December 2026. Worktree: `D:\Projects\outpost-rpg\.worktrees\pre-voxel-rpg`; branch: `feature/outpost-v1074-consolidation`. Implementation HEAD before this handoff: `21a4fdcf` (the handoff commit is newer). Fetch and inspect the branch and worktree status before editing; preserve untracked assets, extension files and all other worktrees. Reuse the existing Godot runtime and native extension. Disk space is limited.

Read `docs/DEVELOPMENT_TODO.md` and `docs/ROADMAP.md` at the start and update them before ending. For the original consolidation requirements, read `docs/CODEX_EXECUTION_TODO.md`, `docs/CODEX_MASTER_CONSOLIDATION.md`, and `docs/CODEX_FEATURE_INVENTORY.md` from `origin/docs/v1074-consolidation-handoff` using `git show <ref>:<path>`. Preserve the original Outpost world, textured islands, HUD, map, controls, combat, props, water and saves. Do not merge Alpha, main or stable. Live island exchange and editing remain disabled until verified. The user has often been playing League: do not launch a graphical game or intensive benchmark without checking the latest session instructions.

## Actual state

- `06624f3d`: Phase 1 reads validated `island_ownership` reservations from `restoration_boot_progress` before world construction, suppresses legacy chunks, retains the record on save, blocks admission and installs temporary physical barriers. Version 1 records reserve only; they cannot be released by current code.
- `647c4e34` and `427c77df`: version 2 records add and validate site, cycle, layout seed, generator version, cave topology and road digests. A validated restart attaches the island source to the existing mainland stream and regional cache. Version 1 remains blocked. A topology change can currently invalidate the entire shared stream.
- `daff1baf`: an actual RPG two-process headless fixture wrote a regional edit and reloaded one island section, checking the edited voxel, shadow-casting atlas visual and native Voxel Tools collider.
- `7c1bc84e`: validated recovery pre-admits regional pages for a reserved footprint and its halo. A deliberately corrupted page in a separate isolated fixture caused startup to fail closed while preserving the checkpoint. Cache pages can be evicted; recovery must re-admit before use.
- `21a4fdcf`: recovery coverage enumerates a 3×3 section footprint from bedrock through natural surfaces, cave support and saved edits, rejecting footprints exceeding the existing 32-section cap. The actual RPG restart fixture checked its saved edit is included. **This is a plan, not complete physical coverage.**
- The existing staged owner exchange and actor/route/legacy coverage checks are in the same branch, but are not connected to a live terrain transfer. No original-island terrain ownership has transferred, no recovered area has reopened, and island building/breaking through this owner is not available.
- Foliage cuboid work has a known failed OpenGL visual capture: nearly the whole canopy disappears. It remains deferred behind island ownership; see the TODO for evidence and options. No Android device performance or functionality has been verified.

## Source map

- `scripts/game.gd`: `restoration_boot_progress`, save retention, version 2 validation, and live source attachment after mine/natural-cave setup.
- `scripts/world/island_ownership_reservations.gd`: record validation, stable cave/road hashes and pending-area admission checks.
- `scripts/world/island_archipelago.gd`, `scripts/voxel/voxel_biome.gd`: startup reservations, physical barriers, legacy chunk suppression, cave topology revisions and legacy coverage.
- `scripts/world/outpost_continental_world.gd`: regional page pre-admission, `island_recovery_sections`, mixed-source attachment, movement admission and future handoff guards.
- `scripts/world/voxel_physical_stream.gd`, `voxel_section_streamer.gd`, `voxel_section_publication.gd`, `island_section_snapshot.gd`, `island_atlas_mesh.gd`: worker generation, page/halo admission, staged publication, original occupancy and atlas visuals. `native_section_collision.gd` validates Voxel Tools collision against exact exposed faces.
- `scripts/world/voxel_region_cache.gd`, `voxel_region_pages.gd`, `continental_progress.gd`: regional edits and checkpoint/backup handling. `scripts/interaction/experimental_building.gd` and `world_picker.gd` are the existing gameplay interaction paths.

## Next implementation task

Complete **Phase 2 physical recovery only**. For one validated reserved 48×48 area, re-admit all required regional pages immediately before use; generate and publish every section returned by `island_recovery_sections` using the existing bounded stream. Pin the recovery footprint against ordinary streaming eviction without starving actor-critical sections. Verify every nonempty section has its original-atlas visual, appropriate shadow behavior and an actual native collider, and wait for physics synchronization. Keep the barrier and player/NPC admission blocked on any missing page, unsupported native extension, capacity problem, topology/road revision change or failed publication.

Before removing a barrier, separate **persistent ownership** from **temporary recovery state**: original chunks must stay suppressed after recovery and after stream-out/in, while props and other non-terrain members remain available. Make normal movement admission and future streaming use the recovered owner. Prevent island build/break until Phase 3. Revalidate all coverage and collision at the release boundary. Handle saved actors/arrival and protect water, picking and cave cutaways; do not reopen an area merely because one collider exists. Multiple reservations, high edits exceeding capacity, shadow-only cave roofs and lazy road changes need an explicit safe policy.

Test an interrupted full-area recovery and restart, corrupt/missing regional pages, successful full-area recovery and reload in **separate sequential Godot processes**, using isolated saves. The future live exchange must additionally ensure both primary and backup checkpoint generations durably contain the reservation, or use an equivalent journal: a truncated primary cannot reveal its ownership marker if the backup predates it. Do not claim crash safety, visual parity, a working 48×48 area or an editable island until demonstrated.

## Reproducible checks

Use the existing console executable, one process at a time, and a new isolated APPDATA directory for each fixture group. From this worktree:

```powershell
$godot = 'D:\Projects\outpost-rpg\.worktrees\godot-runtime\Godot_v4.7.2-stable_win64_console.exe'
$env:APPDATA = 'D:\Projects\outpost-test-evidence\next-recovery-session'
& $godot --headless --path . --script res://tests/island_recovery_validation.gd
& $godot --headless --path . --script res://tests/outpost_recovery_v2.gd
& $godot --headless --path . --script res://tests/outpost_recovery_v2.gd -- resume
```

The two `outpost_recovery_v2` invocations deliberately share that isolated APPDATA: the first creates the test checkpoint and the second reloads it. To test corrupted pages, use a different fresh APPDATA directory, run the first command without `-- resume`, then run it with `-- corrupt`; the expected startup error is part of the test and the fixture prints a pass marker. Relevant prior checks include `tests/island_recovery_startup.gd` (legacy, reserved, resume, invalid and fallback modes), `tests/island_topology_binding.gd`, `tests/island_stream_handoff.gd`, `tests/island_owner_coverage.gd`, `tests/island_section_streaming.gd` and `tests/world_site_registry.gd`. Inspect logs for `SCRIPT ERROR` as well as exit status; expected error output is explicitly identified by the invalid/corrupt fixtures. Do not use normal player saves.
