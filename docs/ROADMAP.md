# Outpost roadmap

- [x] v0.2 phone-testable Godot prototype with walking and gathering
- [x] v0.3 inventory, recipe list, gathering tools and combat
- [x] v0.4 10 resource types, 13 recipes, four hands-on crafting stations
- [x] v0.5 original low-poly mesh pack, character movement/gathering animations, equipment slots and model preview
- [ ] Verify v0.5 touch layout, FPS, rig appearance and materials on actual Android Godot 4.7.2
- [ ] v0.5.1 improve art scale and camera, add resource and attack sounds, fix responsive mobile GUI issues
- [ ] v0.6 equipment tiers, drops on ground, NPC traders, quest journal, multiple zones and a cleaner town hub
- [ ] Later: authoritative dedicated multiplayer, persistent economies, player trading and PvP

## Current prototype milestones

- [ ] Consolidate the continuous voxel world engine, active section-backed rendering, collision, navigation, persistence and procedural settlements. See [world-engine status](WORLD_ENGINE_CONSOLIDATION.md).
- [ ] Integrate the Goblin faction and Cyclops in an isolated prototype, including licensed animated models, combat, settlement encounters and real temporary one-voxel terrain destruction. Follow the dependencies and acceptance checks in [DEVELOPMENT_TODO.md](DEVELOPMENT_TODO.md) and [the Goblin specification](GOBLIN_FACTION_ASSET_INTEGRATION.md).
  All nine source models load with animated tracks; the showcase and Scout close view have been captured. Full animation, combat and graphical validation remain open.
  An optional importer optimisation combines sibling geometry by bone and material; 50 animated Grunts fell from 8,100 to 1,700 draw calls in the desktop GL Compatibility benchmark. Android device profiling and combat integration remain open.
  A standalone Drummer healing component has a focused headless test; it is not yet connected to an encounter or graphically verified.
- [ ] Complete graphical PC verification and Android-compatible performance checks; treat physical-device validation separately.

At the beginning of each development session read this roadmap and [DEVELOPMENT_TODO.md](DEVELOPMENT_TODO.md); update both before ending. The Goblin milestone remains open until its graphical and gameplay acceptance checks pass.

Keep each version playable. Models and coding must be original and suitable for Android hardware.

## Parallel Goblin city population

- [ ] Validate isolated animated Goblin City Lab preview and integrate real model visuals with the continuous-world owner's semantic population and physical actor admission. See [handoff](GOBLIN_CITY_POPULATION_HANDOFF.md). New branch from 29789d5; no Godot runtime verification yet. No shared city or streaming script changed.

- [ ] Verify the new physical Goblin combat adapter and connect it to the mainland owner's unified actor retention and actual settlement markers. See [combat handoff](GOBLIN_CITY_COMBAT_HANDOFF.md). No live mainland integration or Godot verification yet.

- [ ] Verify Bomber red AoE/fire feedback, Wolf Rider directional charge and Cyclops slam/kick/boulder attacks, and the isolated section-backed temporary crater fixture. Implemented prototype code and test fixtures on Goblin city branch; no Godot execution or live mainland temporary overlay yet. See [combat handoff](GOBLIN_CITY_COMBAT_HANDOFF.md).
