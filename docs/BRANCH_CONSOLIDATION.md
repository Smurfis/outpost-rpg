# Outpost unified adventure — branch consolidation
Date: 2 December 2026
Target: PR #178, fix/classic-surface-gameplay-parity
Gameplay identity: Codex a1bd9ae787c8c8c01c2a2d1b3b58a6bae5d38b79. Keep original Outpost, UI, map, camera, resource props, archipelago, dungeon completion and saves. Retain castle, storage, new portals, construction, native voxel features. Development only; do not merge to release branches or export an APK until acceptance.

## Branch audit
Git ancestry is evidence of included history, not evidence that a feature works at runtime. Do not merge stale experimental project settings or overwrite current files merely to make ancestry counts zero.

| Source | Disposition |
|---|---|
| feature/continuous-world-integration | Ancestor |
| feature/physical-underground-city | Ancestor |
| feature/wfc-dual-renderer-support | Ancestor, original RPG reference |
| feature/voxel-tools-evaluation | Ancestor; native backend integration still partial |
| feature/world-engine-consolidation | Ancestor |
| feature/consolidated-playtest | Ancestor |
| wip/playable-world-integration | Ancestor |
| feature/distant-terrain-lod-handoff | Ancestor |
| feature/automatic-mine-renewal | Ancestor |
| feature/native-creator-editing | Ancestor; preserve actual RPG controls |
| feature/native-android-crash-diagnostics | Ancestor |
| feature/native-outpost-06-crash-isolation | Ancestor; Android crash gate open |
| feature/goblin-mine-builders | c8abc89 runtime changes and original barricade test reconciled on PR #178; live test requires rerun after GM fixture correction |
| feature/infinite-world-generation | One divergent documentation commit f3f60c0. OUTPOST_VOXEL_SHADER_HANDOVER.md is already byte-identical on integration branch. Do not replace original textures with isolated lab defaults. |
| feature/goblin-faction-prototype | 10 divergent commits; healing aura byte-identical in current branch. Model and importer work also carried through later physical city branch; audit remaining previews/tests/assets before any selective port. |
| feature/goblin-city-population | 48 divergent commits; projectile and temporary impact files byte-identical, combat actor and population have later implementations. Live Goblin island settlement/repair still outstanding. |
| feature/fractal-natural-cave-entrances | 13 divergent commits; reconcile cave approach regression separately against current original mine/cave streamer rather than overwrite geometry. |
| Other historical Alpha/UI/experiment/release branches | 196 branch names listed in repository at audit; not individually verified. Review unique gameplay work before porting, keep historical release and rescue branches intact. |

## One world, not a replacement
1. Original starter island and original three remote islands retain their geography, seed and gameplay. Expanded three remote islands, new gates and castle are additive. Protect original +/-384 archipelago ocean ownership. Mainland starts beyond it; validate optional shoreline blend and save compatibility.
2. The same original RPG actor crosses into deterministic generated biomes, physical cave/city sites and settlements. Use shared collision/occupancy, inventory, interaction focus, HUD and explored Diorama. No separate playable lab. Native mesher is opt-in until integrated validation.
3. The former +/-4096 runtime envelope is now +/-32768 for restoration only; original legacy mode remains +/-1024. This is a provisional 65,536-square exploration envelope, **not infinite gameplay**. Existing generator supports integer-addressed geography far beyond it. No additional world-sized allocation; keep 32 visible physical sections and bounded local LOD/map caches. Map defaults to the archipelago; GM overview fits a local region. Actual long-distance traversal/performance still needs verification.
4. True infinite-world milestone: introduce a logical signed 64-bit world-cell and region identity separate from local Vector3 positions; rebase player/camera/actors/physics and chunk transforms together at safe region boundaries. Preserve exact signed seed coordinates, roads/sites, voxel edits, water connectivity, collision/picker and fog discovery. Region-keyed persistence and indexed discovered map pages instead of unbounded monolithic saves; bounded generated/edited resident caches and deterministic reload. Persist the logical player location and validate origin shifts including negative coordinates, ocean crossing, edit boundary, cave traversal, GM teleport, multiplayer implications and crash-safe recovery. Remove hard outer safety wall only when these checks pass.
5. Expand procedural settlements/caves across regions beyond the one authored WFC site. Stable site IDs, deterministic placement and player edits; actual Goblin repair workers and island factions, no duplicate terrain owners.

## Acceptance
- Original mobile HUD, camera and Diorama visual parity against Codex and owner screenshots; original harvestable props and portal lifecycle.
- Real RPG starts, plays, saves and continues; castle protection/storage, inventory-backed building, mine clear/renew/re-enter and native collision through the original island and mainland.
- Distant coordinates, no fixed old boundary, unchanged original geography, bounded local generation, persistent distant edits, safe floating origin.
- Native Android startup, graphical and physical phone verification before APK. Latest prior builder test passed its barricade fixture but live test failed on disabled GM; fixed workflow, rerun pending. Native mine partition winding fix is on branch but requires successful rerun. Extended-world tests are new and unverified.
