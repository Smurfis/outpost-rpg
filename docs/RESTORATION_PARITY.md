# Approved Outpost restoration parity — 2 December 2026

Baseline: Alpha commit 6e3fcda8f3b07a75dfe10e1d25b503bfab1b7085, not the native diagnostic. All nine categories approved. Keep the original game as authoritative; a feature is not release-verified merely because its source exists or a headless test passes.

| Approved feature | Current implementation | Required release evidence |
|---|---|---|
| Original island, coastlines and surrounding archipelago | Seed 64012, original home sampler, three original remote islands and exclusive legacy ocean footprint ±384, continental streamer outside | Compare Alpha coastline and path appearance; swim to each island and cross mainland boundary without missing terrain |
| Original animated ocean, shallow water, foam and distant horizon | Exact Alpha shader and coastal atlas, original home foam and shallow tint, masked legacy horizon clipped to ±384, depth tint for continental water | Actual GL/Vulkan captures and phone shoreline travel; verify remote/mainland foam and distant water handoff (not yet full parity) |
| Swimming, fishing and coastal gameplay | Original player and resource code, legacy island shore auto-step and swim logic reconnected | Swim/land/fish/cook on real phone, validate no fall at ocean boundary |
| Original Goblin mineshaft and automatic renewal | Original archipelago mine setup and scheduler re-enabled with distinct restoration save paths | Visit, clear and renew mine; save/reload, ensure optional loot does not block renewal |
| Original vegetation, textures, lighting and visual effects | Original assets and RPG code retained, newer terrain shading and vegetation streaming retained | Alpha comparison captures, hit/dust/death effects, lighting/cave cutaway, mobile performance |
| New terrain shading, larger world and LOD | 8192-square envelope, existing underground city coordinates, Low/Medium/High distance settings | Real movement, camera coverage, proxy-to-physical and vegetation handoff without unacceptable stalls |
| Original RPG, HUD, inventory and crafting | Original game/main scene and HUD/menu/stations | Original controls, recipes, equipment, quests, dungeon, map, save/reload and lifecycle tests |
| Demo castle, relocated campfire and redesigned guide | Castle masonry, original stations, campfire (3.2,0,4.4), quartermaster (-3.2,0,4.4) using existing modular model and original NPC interaction | Graphical review, gate and station path tests, player-built expansion; static walls not yet editable |
| Construction, destruction and merged collectible drops | Existing inventory-backed controller and guarded mainland edits, Cyclops visual reuse and merged stacks | Real placement/break/reload, capacity and no duplication, shallow tunnel walk, no edited terrain loss |

## Save and terrain ownership

The old Alpha/continental/restoration save files remain untouched. New restored geography has its own player, dungeon and map identity; no automatic migration or deletion. The legacy island archipelago owns the original square ocean region; continental generation and LOD must not publish terrain there. The larger city at (640,708) stays outside. Verify the boundary transition; the outer mainland seed is unchanged, so abrupt shoreline transition remains a possible defect. New mineshaft reuses existing logic, not an independent replacement.

## Android release gate

Prior exact run 46843192238 passed classic headless world/HUD/LOD/castle tests and signed export. Native process survival markers passed three times, but downloaded screenshots (artifact 15585359471) were entirely uniform RGB (138,164,191). Classic screenshot was uniform (77,77,77); classic log reached loading painted and timed out, with GLES fragment uniform-limit link failures (261). This is NOT graphical success or evidence of a specific crash function. Added persistent granular scene/ready/terrain checkpoints and a non-flat PNG check before APK distribution; non-flat is necessary, not sufficient for visual parity. Fresh integration tests still required; no Alpha publication until graphical and real-device acceptance. No actual device test from this session.
