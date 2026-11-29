# Outpost development TODO

Updated: 29 November 2026. Read alongside [ROADMAP.md](ROADMAP.md), [World Engine Consolidation](WORLD_ENGINE_CONSOLIDATION.md), and the complete [Goblin specification](GOBLIN_FACTION_ASSET_INTEGRATION.md). Check repository state at the start of every session and update this register before ending it.

## Dependency order and current state

The Goblin specification branch starts at `8634458`, based on consolidation commit `1adfeca`. The separate world-engine branch has since advanced to `d9eb86b` with shader and AO work. Integrate it deliberately on this feature branch, after inspecting both trees; do not interrupt or modify the world-engine worktree. The expansion prototype's 3D sections and journal are foundations; its active world preview still uses sampled-height movement. The section-backed impact arena needs coordinated mesh, collision, picker and navigation publication before physical destruction is accepted.

The 17-building village and reported NPC mechanics are requirements, not verified source code. Existing live Alpha/main saves and release channels must remain isolated. The Goblin King is an import/animation preview only; advanced encounter mechanics are deferred.

## 1. Asset integration

- [ ] Verify license and authorized download for all nine exact model listings, retain original files when permitted, and record source, revision and SHA-256.
- [ ] Attribute each creator and license in bundled and in-game credits, including modifications.
- [ ] Import eight goblins and Oneeye Cyclops through the existing Blockbench importer; preserve rigs, textures, animation timing, proportions and equipment.
- [ ] Inspect each model and its clips in actual Godot graphical sessions, with captures and missing-asset fallback tests.

## 2. Goblin combat

- [ ] Configure Grunt and Scout melee and patrol through existing combat and AI.
- [ ] Add Archer arrows and Shaman magic projectiles through existing hit authority; test obstruction, release and single damage.
- [ ] Implement Drummer periodic allied healing with a green ground indicator, vertical-layer filtering, no resurrection, no self-heal and non-stacking overlapping pulses; test cleanup on death.
- [ ] Add Bomber telegraph/attack and supported Wolf Rider combat and patrol.
- [ ] Implement bounded individual line-of-sight aggression; blocked and distant goblins must not gain omniscient aggro.

## 3. Voxel destruction

- [ ] Create a bounded temporary voxel overlay separate from permanent edits, storing original material/revision and expiry. Reject protected terrain and restore safely around actors.
- [ ] Build a section-backed arena with synchronized occupancy, mesh, collision, picking and navigation publication and section boundary invalidation.
- [ ] Connect Cyclops club contact and boulder impact to the shared terrain impact service; each attack damages terrain once, at most one original surface voxel deep.
- [ ] Test overlapping impacts, refresh, restoration, unload/reload, permanent edit conflicts, actor occupancy and protected construction. Never generate resource rewards from impacts.
- [ ] Capture before, impact and restoration views; measure section rebuild and Android-compatible rendering costs.

## 4. World integration

- [ ] Reuse faction relations and ally the Cyclops with goblins; respect LOS and leash.
- [ ] Create stable seeded spawn identities and semantic building markers for settlements; support streaming without duplicated enemies.
- [ ] Add appropriate building placements, patrols and mixed encounters behind a development flag until world navigation and publication are ready.
- [ ] Preserve or implement the reported village gatherers, guards, caches and renewable stockpiles with persistent progression.

## 5. Prototype verification

- [ ] Run graphical PC combat and terrain walkthroughs and inspect screenshots; include save, streaming, picking and navigation regressions.
- [ ] Profile actor count, draw calls, animation, terrain update spikes and memory; verify Android-compatible renderer and report device testing separately.
- [ ] Commit tested increments to the Goblin feature branch and push; leave Alpha/main/stable untouched.

## Session notes

- 29 November 2026: fetched `origin/feature/goblin-faction-asset-integration` at `8634458`, read its full specification, and created `.worktrees/goblin-faction` on `feature/goblin-faction-prototype`. The existing Blockbench importer and its fixture are present. No model has yet been downloaded, imported or tested in this worktree; no combat or terrain-destruction acceptance gate has passed.
- Source listings for the King, Grunt, Bomber, Shaman, Wolf Rider, Drummer and Cyclops display CC BY 4.0; independently verify Scout and Archer, confirm actual download access, and retain exact notices before importing. Listing claims of ownership are not independently verified. Source manifest links are in the specification.
- The Cyclops listing's normal download endpoint returned HTTP 401 without an authenticated session. Do not bypass access controls; obtain the authorized `.bbmodel` through the signed-in workshop download. Access and license verification for the other exact files remain open.
- The owner supplied all nine `.bbmodel` files on 29 November. All nine source listings identify @yair and CC BY 4.0; source links and SHA-256 hashes are recorded in `assets/third_party/yair_goblin_faction/ATTRIBUTION.md`. The files are copied under shorter names. The download-access blocker is resolved.
- Initial Godot import exposed old-format Scout outliner and texture errors. A local importer fix addresses those errors, but `tests/goblin_model_import.gd` still reports four Scout animations with zero tracks; the other eight contain their expected named tracks. Investigate importer cache/reimport and old-format animation binding before committing the import. Godot's headless editor import returned zero despite script errors in its first run; inspect logs as well as exit status. No graphical model or animation verification has passed yet. The actual model meshes range from 60 to 241 MeshInstance3D nodes each and require Android draw-call profiling.
- Follow-up: the four missing Scout tracks were stale imported-scene cache data. Reimporting after the legacy embedded-outliner fix restores UUID bindings and all four clips; `goblin_model_import.gd` and `blockbench_import_pipeline.gd` both pass. Explicit null cube faces are omitted and emissive textures use alpha scissor, fixing the white Scout eye overlay in the inspected GL Compatibility capture. The showcase displays all nine with animation and rotation controls. Individual clips, held props, pivots, scale and transitions still need visual review before the asset integration task is marked complete. Initial enemy inspection found the existing `scripts/enemy.gd` implements basic melee, not this faction's complete projectile/LOS/healing schema; inspect other combat systems before connecting archetypes. Android device tests and combat remain open.
- Sequential graphical Grunt baseline (`tests/goblin_render_benchmark.gd`, Godot 4.7.2 GL Compatibility, 960x540, AMD Radeon integrated graphics): 1/10/25/50 animated creatures produced 162/1620/4050/8100 draw calls; measured frame waits p50 20.01/20.00/39.95/59.89 ms and p95 20.53/20.51/40.65/60.72 ms. The roughly 20 ms steps can include frame pacing and must not be interpreted as isolated GPU timings. Combining static mesh siblings under their existing animated bone and material is a candidate, but must preserve animation targets, transparency and transforms; no optimised result is verified yet.
- Importer option `bbmodel/combine_bone_meshes` now combines visible mesh leaves sharing an animated parent and material, baking local transforms. Group nodes, pivots, animation targets, hidden meshes and distinct emissive/transparent materials remain separate. Default is false for existing imports; nine Goblin `.import` configurations enable it. The same benchmark produced 34/340/850/1700 draw calls at 1/10/25/50 creatures (79.0% fewer); p50 19.94/19.93/20.04/19.95 ms, p95 20.41/20.89/20.83/20.63 ms. Static-memory deltas for a later identical baseline run were 4.81/7.61/17.02/36.05 MiB versus 3.27/2.06/4.83/10.18 MiB combined. These are Godot static allocation deltas, include lazy loading and exclude GPU memory; neither they nor frame waits are isolated GPU timings. Instances of each imported scene share mesh resources.
- Nine matched attack-pose captures were rendered and visually inspected, with per-pixel comparisons in `tests/goblin_capture_compare.gd`; mean channel difference in the model region was below 0.000001 for each. `tests/goblin_model_import.gd` checks all animation track targets; the original Blockbench fixture also passes. This is not a full visual inspection of every animation or Android test. See `artifacts/goblin_faction/optimisation/` for pairs. Further work: distance-based animation throttling, frustum-aware processing, simulation tiers and measured distant LOD. Combat and physical destruction remain unimplemented.
- Added an isolated Drummer aura component against the existing guardian `alive`, `hp` and `max_hp` contract. A focused headless test passes for eligible allies, vertical separation, duplicate pulses in one physics frame, maximum health and death. It is not yet attached to a Drummer actor or validated with live Area3D overlap, terrain-aligned graphics, animation timing, or real combat; the Drummer task remains unchecked. Full combat lab and section-backed terrain publication remain open and must precede the playable world integration.

## Goblin city population parallel increment — 29 November 2026

- [ ] Verify the new isolated semantic population adapter and City Lab visual preview in Godot. See [handoff](GOBLIN_CITY_POPULATION_HANDOFF.md). Model selection, fallback, cosmetic animation and door patrol tests added but not run (remote connector only, no Godot runtime). No live settlement or combat acceptance criteria passed.
- [ ] Coordinate with continuous-world integration owner to attach real models to admitted physical city actors after publication; retain existing actor identity, route/save and collision ownership. Actual current marker planner on integration branch must replace the preview snapshot. Validate scale, facing, headroom, persistence and streaming; do not modify shared terrain/LOD/game/player scripts in this branch.
- [ ] Connect the combat-controlled animation and existing attack schema once physical city population is ready. Keep King/Cyclops placement explicit; Drummer, projectiles and temporary voxel destruction remain open.

## Physical city combat adapter — 29 November 2026

- [ ] Run new `tests/goblin_city_combat.gd` in Godot. Physical actor, ranged projectile and bounded semantic population controller committed; actual runtime verification pending. Test stand-in hero and flat floor are not mainland acceptance evidence.
- [ ] Integrate unified player/NPC section retention and terrain-aware city marker publication with continuous-world owner. Current player-only admission replaces reservation set; independent NPC reservations are unsafe. See [combat handoff](GOBLIN_CITY_COMBAT_HANDOFF.md).
- [ ] Connect real RPG combat feedback, step-safe routes, stable site-scoped death/reward records and graphical gameplay. Drummer attached in the new actor code, but live overlap/visual pulse and staggered stacking still unverified. Bomber special, Wolf Rider, Cyclops and King deferred; temporary terrain destruction remains blocked on overlay/precise physical edit contract.

## Bomber, Wolf Rider and Cyclops increment

- [ ] Run special combat fixture and inspect actual authored animation release, red lines/corridors/circles, dodgeable Bomber blast, Wolf charge and Cyclops slam/kick/boulder; all three have committed prototype attack logic, not runtime-verified. Wire actual existing fire particle service through optional `bomb_effect` hook; remote fire-torch preset missing, existing voxel-particle fallback used.
- [ ] Run temporary impact planner and physical two-section arena regression. Validate physical crater walk-in/out, actor occupancy guard, seam collision, safe restore, protected construction and graphics. Planner/arena code is committed; no live mainland edits, no runtime test results. No permanent journal shortcut. Coordinate async temporary overlay + shared actor admission with world owner.
- [ ] Verify large capsule fit, explicit outdoor markers, combat navigation and actual city encounters, performance and Android device. King and future bomb terrain destruction remain deferred. See updated combat handoff. All acceptance gates remain open.
