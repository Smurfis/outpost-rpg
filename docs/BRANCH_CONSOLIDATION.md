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


## 2 December — continued endless-world and archipelago verification
- Reopened exact Codex a1bd9ae source: original remote island margin_at, height_at and is_solid implementations and stepped cave configure/route_has_safe_steps are identical. Original home coastline and coast-zone functions are identical. The three new islands remain additive, not a regenerated starter region. Added comparison of legacy/expanded island descriptors, cave route/entrance/chest addresses and sampled height/solid-column occupancy across the original islands.
- Exact cc439b5 passed general smoke, fractal archipelago, Builder barricade/live mine renewal (46904912918), map, shoreline and GM suites. Both integrated restoration runs reached original archipelago and castle checks; native run also passed actual native Goblin Mine collision. Both failed the optional beach selection assertion. Replaced straight-line spawn path requirement with a bounded reachable-terrain search from castle approach. Actual walk, collision clearance and visual acceptance still pending.
- Fixed a true far-coordinate bug: terrain column cache used Vector2i section keys, silently aliasing regions separated by 2^32 sections. Cache now uses exact string keys, still capped at 16 columns. Added regression using actual seeded terrain generation, meshing, excavation, edit serialization and regeneration at signed trillion-block logical addresses, plus precise local physical publication. Earlier origin test used a synthetic cube only. New tests pending.
- No live floating-origin actor rebasing or regional disk paging yet; current 65,536-block-wide runtime envelope remains. Original island, castle, UI, saved inventory and mine systems stay authoritative. All changes remain on PR #178; no APK export.


## 2 December — coordinated floating-origin publication
- Baseline b7d85d4: original archipelago regression, restoration, native collision, fractal and Builder live renewal suites passed. Existing archipelago/castle/gameplay unchanged in this pass.
- The real voxel publisher now preflights all resident positions against their exact logical section keys and old/new aligned origins, then shifts the retained meshes and collision bodies together with explicitly supplied independent actor/camera roots. It preserves revisions and mesh identity, resets interpolation, rejects invalid shifts without partial movement and locks subsequent publication to the new origin. Original unmanaged zero-origin publication remains the default.
- The physical stream exposes a guarded rebase_publication boundary: no staged edit or transient crater may be active, and physics readiness is invalidated until the next physics frame. Background preparation remains in logical coordinates; both normal and batch publication adopt the current origin. This is not yet called by the normal RPG player controller: caller must pause movement and coordinate all entities, LOD, water, portals, map, navigation, drops, UI markers and legacy world owners. Stream request/reservation APIs still use Vector3i; extend those and regional disk persistence before removing the live boundary.
- Exact c377190 passed restoration (46912578853) and native section collision (46912578879), including raycasts before/after coordinated origin shift, rejection of invalid shift and stale explicit frame, actor/camera relative placement, and edited collider publication in the new frame. Extended asynchronous worker readiness and post-shift new section regression at a5b6f2c is pending. No APK export or release; real phone and full-world rebasing are still outstanding.


## 2 December — original mobile HUD acceptance
Owner reiterated screenshot Screenshot_20261202-123122.png (1848x832) as the reference for the original mobile adventure, with the later transparent currency correction: keep visible gold, silver, copper and gem icons and live numbers, including zero, in one horizontal row; no dark backing, border, popup or touch interception. Preserve BAG/MENU, original circular map, day clock, quest ribbon, XP, joystick and radial contextual actions. The transparent style already existed in this branch; explicitly reapply it in the wallet layout, fit number font to available width, and permit the whole responsive layout to scale below 0.8 on small landscape viewports. Added tests for screenshot dimensions, 1280x720, 1600x720, 720x405 and 640x360, live totals including legacy copper, zero visibility, desktop-to-touch restoration and transparent wallet in the real consolidated RPG. Latest tests pending. Exact ad77f1c restoration, general smoke, archipelago and Goblin builder suites passed; asynchronous native origin verification still running when checked. No APK or visual phone certification; normal RPG actor rebasing and regional persistence remain open.


## 2 December — region-paged save groundwork
- Exact f66e93a restoration workflow 46914067271 passed, including CLASSIC TRANSPARENT MOBILE WALLET PASS, CLASSIC MOBILE HUD AND EXPLICIT RESOURCE FOCUS PASS, and CLASSIC RESTORATION PASS. General smoke, fractal archipelago, mine Builder and renewal, Diorama, shoreline, enemy HUD and GM workflows also passed. Device visuals remain unverified.
- Added voxel_region_pages.gd: immutable content-addressed 256 x 256-block horizontal region edit pages, signed section coordinates encoded as canonical decimal strings, strict region/cell validation, deterministic ordering, hash/readback verification and same-directory temporary publication. Old pages remain available to a previous checkpoint; an empty page is distinct from a missing/corrupt page. Save-slot-specific root and single writer required; 32 MiB per-page limit is provisional.
- Added headless regression for actual voxel edit storage at signed trillion-block addresses, negative region boundaries, deterministic hashes, invalid/duplicate cells, empty pages and old revision survival after corruption. Hooked into classic restoration CI; new test not yet verified.
- This is an isolated persistence primitive, not a live save migration. Next integrate a manifest transaction with inventory/position and region references, load/evict bounded resident edit pages and preserve legacy saves; only then wire normal actor rebasing and remove the finite safety wall. Map, resources, drops and procedural sites still need regional persistence. No APK or release merge.


## 2 December — regional residency and original RPG exploration resume
- Prior exact 0c59dd0 passed region inventory/checkpoint recovery, original movement joystick touch simulation and classic restoration. The subsequent exact logical asynchronous stream and native collision checks are queued; no new device evidence.
- Opt-in OUTPOST_REGIONAL_SAVES=1 now uses a resident edit-page cache in the original RPG, with at most 64 resident horizontal regions, page load before physical section/halo admission, dirty page flush before eviction, immutable page references and an atomic inventory/terrain manifest. Legacy v5 saves migrate without replacing the prior checkpoint until save commit succeeds. Corrupt page validation falls back to the previous complete manifest. The cache validates disk references sequentially rather than accumulating all edit records; total disk history, manifest index, validation I/O, map/harvest/drop state are not yet bounded. New integration tests pending.
- Dry mainland surface Continue stores a canonical signed cell address, reuses the actual RPG actor, and queues the existing streamed teleport only after checking deterministic surface height and subsequent collision/nav clearance. During an unavailable resume, a 20-second runtime timeout returns to the existing safe Outpost start. Cell-centre spawn rather than precise sub-block position is provisional. Underground, swimming, constructed-floor and dungeon resume remain on the old fallback.
- New regression exercises real original mainland building, regional disk format, title Continue, preserved inventory and physical terrain at the saved location. Native-only checks stay conditional on the native test environment.
- Exact logical section streaming, region cache and safe resume are prerequisites, not proof of endless normal gameplay. Live player/camera/NPC/water/LOD/map/nav coordinate-frame conversion, repeated settlements, full regional entity persistence and Android verification are still open. Do not remove the existing travel boundary or publish an APK until the integrated gates pass.


## 2 December — repeatable physical camps and automatic origin coordinator
- Added exact seed/region Goblin camp planning and ordinary editable timber palisades with clear entrances and deterministic population posts. Existing Outpost archipelago and authored mountain city are excluded. Camp plans are shared by the real terrain snapshot generator, ecology, portal placement and the original Goblin population owner; the camp plan cache is capped at 64 cells. The same enemy health/death/reward path is used, not a second adventure.
- Fresh restoration saves may opt in with OUTPOST_PROCEDURAL_CAMPS=1; the generation flag is recorded in the save before subsequent Continue. Legacy checkpoints and legacy voxel journals retain their prior baseline. Camp generation is not enabled by default. Main-thread and worker sources use the same explicit profile. Repeated camps are a first settlement type, not the full WFC city network or a complete regional NPC persistence system.
- Added automatic_origin_frame.gd: chooses region origin from exact logical actor location, uses a hysteresis margin, rebases explicit scene roots and streamed collision together, blocks same-frame movement, and admits exact swept section footprints while preserving occupied reservations. Native regression now exercises negative and positive origin shifts and seam admission at trillion-block addresses. It is a reusable managed-stream controller, NOT yet wired to the normal RPG movement path; the remaining scene-owner coordinate conversions (navigation, water, LOD, map, legacy terrain, NPCs, player edits) must precede enabling live rebasing. Existing travel boundary is retained.
- Added deterministic camp terrain/edit roundtrip regression and real RPG camp occupation check to isolated regional-save CI. Latest integration tests are queued/not verified; no Android APK exported or release merge. Prior cb2f6ed restoration/smoke/archipelago checks passed, but they predate these changes.
