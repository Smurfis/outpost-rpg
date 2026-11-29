# Outpost roadmap

## Parallel candidate — distant terrain LOD

- [ ] Validate bounded mesh cache, natural-edge curtains, harvested-tree suppression and optional haze/depth-tinted water; focused regression and CPU profiling scripts committed. Integrate caller-owned ecology snapshot and physical readiness, confirm near/far visual seams, then measure desktop and Android. No runtime evidence yet.

- [ ] Validate optional v2 distant woodland proxies and CPU build telemetry. The isolated branch reuses ecology candidates with bounded tree geometry and rendered-ground alignment, and includes a regression fixture. Godot execution, visual transitions, harvest-history consistency and measured mobile cost remain open. Keep disabled by default until review.

- [ ] Review and integrate the isolated `feature/distant-terrain-lod` visual-only candidate. The mesh builder and bounded controller are implemented with a focused regression fixture; mathematical topology/planning checks passed, but Godot runtime, visual and performance verification remain open. See [DISTANT_TERRAIN_LOD.md](DISTANT_TERRAIN_LOD.md). No physical terrain or shared integration scripts were altered.


- [x] v0.2 phone-testable Godot prototype with walking and gathering
- [x] v0.3 inventory, recipe list, gathering tools and combat
- [x] v0.4 10 resource types, 13 recipes, four hands-on crafting stations
- [x] v0.5 original low-poly mesh pack, character movement/gathering animations, equipment slots and model preview
- [ ] Verify v0.5 touch layout, FPS, rig appearance and materials on actual Android Godot 4.7.2
- [ ] v0.5.1 improve art scale and camera, add resource and attack sounds, fix responsive mobile GUI issues
- [ ] v0.6 equipment tiers, drops on ground, NPC traders, quest journal, multiple zones and a cleaner town hub
- [ ] Later: authoritative dedicated multiplayer, persistent economies, player trading and PvP

## Current development direction — continuous world first

The desktop playtest exposed isolated/floating city terrain, lag and pop-in, delayed collision, placeholder inhabitants, inconsistent materials, and missing map representation. Preserve the prior WIP; continue from `feature/continuous-world-integration`. See the latest checkpoint in [DEVELOPMENT_TODO.md](DEVELOPMENT_TODO.md).

- [ ] Verify the new opt-in live continental world bridge, bounded physical streamer, collision-ready teleport and shared map sampler in actual Godot gameplay. Headless CI passed at 1bade34; desktop graphical and Android validation, broader smoke regression and newest checkpoint tests remain open.
- [ ] Verify legacy experimental city's off-thread mesh preparation, collision-ready admission and map cache/marker repair. This mode remains an isolated WIP, not the final terrain-aware city.
- [ ] Rich continuous landscapes, vegetation, distant terrain LOD, natural biome transitions and streamed resources/wildlife. Coastal v2 relief and bounded real harvestable ecology passed focused headless CI at 1bade34. Harvest checkpoint/reload code passed focused CI at d506ac4. Distant tiled visual LOD belongs to a separate agent; wildlife and graphical polish remain open.
- [ ] Integrate terrain-aware WFC/BSP settlements, roads, physical underground areas, animated Goblin faction and persistent NPCs with shared gameplay navigation and combat.
- [ ] Finish Codex's section/persistence integration: bounded cross-section edit staging and grouped mesh/collider publication implemented, seam regression passed focused CI at d506ac4. Live mining/construction, precise actor clearance, safe picking, crash recovery and ordinary RPG regression testing remain open.
- [ ] Verify desktop graphical playtest and actual Android controls, maps, performance and persistence.

### Preserved previous roadmap (historical)
## Current development direction

Immediate priority is a small playable desktop Outpost integration and smoke test, preserving the RPG rather than extending isolated demonstrations. The 29 November resume checkpoint in [DEVELOPMENT_TODO.md](DEVELOPMENT_TODO.md) identifies City Lab physics changes and an **unverified** experimental real-game city connection, exact tests and safe isolated launch setup. Neither a complete integrated prototype nor Android device verification has been established. Preserve the separate Goblin faction branch and defer broad engine work until the prototype is safe.

The experimental changes are now preserved on `wip/playable-world-integration`. Short headless startup checks and a visually inspected GL Compatibility capture reached the real game's starting area; the distant city and actual gameplay traversal remain unverified. See the resume checkpoint for the evidence and outstanding work.

- [ ] Finish the City Builder and purposeful procedural architecture, including accessible interiors, roads and semantic population markers.
  The city preview now has route-following placeholder inhabitants with separate persisted progress; physical NPC collision and full settlement simulation remain open.
- [ ] Connect section-backed terrain rendering, physical collision, picking and navigation, then persistent world modification.
  A tested mesh/collider publication boundary and unloaded-space-safe voxel path search exist; neither is connected to the playable streamer or actor controllers yet.
  An asynchronous physical-stream coordinator passes a 16-section headless stress run with 32 staged interior edits. Multi-section edits, physical actor integration and persistence remain required before it is safe for gameplay.
  A conservative admission gate supports registered player/NPC bodies and capsule-constrained step-aware path queries; focused physics tests cover two bodies, a one-block ascent/descent, a taller wall and an alternate route. It is not connected to gameplay controls or city NPCs.
  Explicit isolated journal checkpoints reconstruct staged edits and collision on reload; normal game save integration is still open.
- [ ] Integrate the preserved Goblin faction work once settlement and voxel foundations are ready.
- [ ] Deliver an isolated playable Outpost world prototype and validate it graphically; see [DEVELOPMENT_TODO.md](DEVELOPMENT_TODO.md).

Read this roadmap and the development TODO at the beginning of each session; update both before ending.

Keep each version playable. Models and coding must be original and suitable for Android hardware.
