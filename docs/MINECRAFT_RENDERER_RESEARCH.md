# Minecraft-class renderer research and measured work plan

Scope: Outpost's actual consolidated WFC path, not a replacement engine. Sodium is a third-party Minecraft renderer; do not attribute every Sodium technique to vanilla Minecraft. Study principles; no external source code copied.

## Evidence and mapping

- Sodium section manager: https://github.com/CaffeineMC/sodium/blob/dev/common/src/main/java/net/caffeinemc/mods/sodium/client/render/chunk/RenderSectionManager.java — async build jobs, region lifetime and render lists. Outpost already uses 16-cube sections, worker snapshots, priority queues and bounded publication. Its physical streamer caps visible sections at 32; voxel streamer pending/ready caps are 32/8. Compare under identical workloads rather than directly importing Java/OpenGL architecture.
- Sodium occlusion graph: https://github.com/CaffeineMC/sodium/blob/dev/common/src/main/java/net/caffeinemc/mods/sodium/client/render/chunk/occlusion/OcclusionCuller.java — traverse visibility via section connections. Outpost's isometric camera can see through sliced roofs; physical connectivity is NOT automatically visual connectivity. Future culling must use the camera-visible capped geometry, treat unknown or edited sections conservatively, keep the player and foreground picking safe, and never unload collision or simulation merely because invisible.
- Sodium terrain renderer: https://github.com/CaffeineMC/sodium/blob/dev/common/src/main/java/net/caffeinemc/mods/sodium/client/render/chunk/ChunkRenderer.java — per-pass region lists. Godot already performs frustum culling; do not collapse the whole city into a giant mesh. Prototype small spatial render groups only after measuring draw-call versus rebuild/culling costs.
- Godot guidance: https://docs.godotengine.org/en/4.7/tutorials/performance/using_multimesh.html and https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html — MultiMesh is efficient for repeated models, but visibility is per MultiMesh; use spatial groups for vegetation and static props. Animated Goblins already have rigid-part batching. Do not assume Forward+ automatic instancing exists on Compatibility.
- Godot occlusion: https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html — CPU rasterized occluders have a cost. Benchmark before enabling, particularly for frequently edited terrain and the underground cutaway.

## Implemented increment: indexed quads and section snapshot locality

City and live section mesh use four vertices plus six indices per greedy quad instead of six full vertices. Independent corners preserve material UV seams, per-corner AO and flat normals; old diagonal/winding unchanged. Legacy non-indexed path retained for tests. Both APIs use the same mesh. 33.3% fewer vertex records per quad; triangle and draw counts unchanged. Actual buffer bytes depend on Godot packing/index width; no FPS claim.

Physical occupancy preparation now resolves seven section keys once, copies the center and six neighboring slabs directly from existing immutable worker snapshots. Sparse edits override generated values, temporary air overrides both, and city floor caps retain exactly the original per-cell comparison. Original path visited 5,632 cells (4,096 + 6x256); new path still copies up to that many but avoids repeated world key construction/lookup. Uniform air slabs without edits are skipped. Unknown sections remain air exactly as before. No changes to streaming, worker ownership, collision publication, navigation or saves.

Test fixture checks reference occupancy byte equality in ordinary/city views (negative coordinates, uniform/dense/unknown sections, edits and temporary removals), every AO signature across all six directions, expanded vertex attributes, triangle order and collision. Headless timing is informational, not a flaky pass threshold. Existing lighting test expects 24 rather than 36 vertices per isolated cube.

## Next work, ordered by evidence

1. Instrument main scene rolling p50/p95/p99 frame intervals, resident vs visible sections, worker and publication cost, memory and draw counts. Warm identical save/seed and resolution; sample stationary, traveling, rotating and combat for 60 s each; repeat route three times in GL and Vulkan Mobile. Compare actual API. Forward+ secondary. Proposed goals (not measured): 30 FPS floor / p95 <=33.3 ms on target Android and laptop; desktop stretch p95 <=16.7 ms; stable residency and memory across repeat routes.
2. Visibility: independently profile terrain vs NPCs; prototype conservative section portal connectivity with revisioned cached masks and a strict budget. Unknown sections, cutaway, teleport, edits and camera rotation fail open. Use explicit render visibility only; collision/nav/rewards unaffected. Verify every yaw, picking and cutaway parity with captures.
3. Region draw batching: evaluate 2x2 section groups for immutable distant terrain first; live edited chunks remain separately replaceable. Use shared material, separate opaque and transparent layers, spatially grouped MultiMesh props. Compare rebuild p95 and overdraw, not just draws. No broad GPU occlusion or indirect draw rewrite before evidence.
4. Mesh data: profile typed packed arrays, optional direct ArrayMesh assembly and Godot compression. Native GDExtension CPU mesher only if GDScript remains dominant. Compute shader/Vulkan-only path must have CPU fallback and retain shared geometry contract.
5. Lighting: audit shader compatibility and discard overdraw; avoid per-block lights and unnecessary shadows, preserve vertex AO and opaque depth. Test water, minimap, foliage and cutaway separately. Do not lower art quality by default.

## Data collection protocol

Report hardware/driver, engine SHA, renderer, seed, render resolution, VSync/FPS cap, section/actor counts, median/p95/p99/max frame time, draw calls, primitives, peak publication/worker time, memory and visual regressions. Record baseline and candidate on the same hardware and route. Headless fixture timing measures CPU code only; no comparison to Minecraft FPS on different content or hardware. Renderer settings and Android Vulkan remain opt-in/pending.

Foundation CI at ac88828 passed Windows launcher and headless probe: https://github.com/Smurfis/outpost-rpg/actions/runs/46310621127 . Broader smoke workflow was cancelled. New mesh fixtures require separate verification; no actual GPU run performed.
