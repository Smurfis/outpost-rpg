# Outpost — Cube World / Trove voxel art direction and shader handover

**Audience:** Codex / Five Star Interactive  
**Scope:** research, experiment, implement and validate a substantial terrain and settlement visual overhaul in the isolated WFC-derived World Lab.  
**Starting point:** `feature/infinite-world-generation`, implementation baseline `96243cbf69890693118ed381347d3ab4e11fc699` (gradient and architectural pass `82c6978`). Fetch the latest remote head before editing; reconcile any concurrent work. Do not merge into Alpha, beta, main or stable, change production release keys, or overwrite live RPG saves. Avoid redundant worktrees and large local copies; clean up only temporary files you create.

## 1. Creative intent

The owner specifically wants the smooth, colourful block gradients seen in Wollay's Cube World and Trove, achieved in shaders. This is a major art-direction milestone, not merely a grain effect or a shader that compiles. Keep crisp cubic silhouettes but soft lighting, painterly colour transitions, warm sunlight, cool shadows, and readable contact shading where terrain or buildings meet. Avoid Minecraft-like heavy pixel textures, black borders on every voxel, checkerboards, uniform repeated dark bands, excessive grain, washed-out colour, and noisy rainbow blocks.

Treat these as three separate, composable effects:
1. **Geometry-aware contact shading / voxel AO:** shadows in concave intersections, around the foot of cliffs, stairs, building foundations and walls; exposed convex edges should not be arbitrarily darkened.
2. **Regional gradients:** broad organic colour changes over grassland, forests, dunes, rock and snow, including biome transitions; not independently random colours on every voxel.
3. **Block-face gradients:** restrained soft shading within visible block faces, material dependent; retain a clean, illustrated clay-like appearance. Do not confuse these with occupancy-aware AO.

Use screenshots of Cube World Alpha grasslands, hills, cliff steps, forest canopies, deserts and sandstone, and Trove highlands, rock and desert/frontier environments as visual targets. Reproduce the visual principles with original implementations and assets, not proprietary source or textures.

## 2. Research and viewing list

Primary technical references:
- [Ambient occlusion for Minecraft-like worlds — 0fps](https://0fps.net/2013/07/03/ambient-occlusion-for-minecraft-like-worlds/): per-corner occupancy AO, greedy merge compatibility and triangle diagonal selection. Read before designing the mesh attribute contract.
- [Godot spatial shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html): vertex/fragment varyings, material colour, local coordinates and renderer differences. Verify against the repository's actual Godot version.
- [How to Send Voxel Data to a Shader in Godot — MakerTech](https://www.youtube.com/watch?v=AAuqkMlNJGI): investigate efficient voxel data transfer to the shader.
- [GameDev.net discussion of shading where two block faces meet (2015)](https://gamedev.net/forums/topic/672572-how-to-create-shader-that-fades-based-on-two-different-connecting-surface-angles/): directly references Trove and Cube World. [Alternate Unity forum lead](https://discussions.unity.com/t/how-to-create-shader-that-fades-based-on-two-different-connecting-surface-angles/601878).

Visual and exploratory leads:
- [Voxel Terrain: Per-vertex Ambient Occlusion](https://www.youtube.com/watch?v=Ky-DRJwVaFM).
- [Fast Voxel Shader Showcase](https://www.youtube.com/watch?v=LhChws6ApZs) — previously identified as a possible Trove/Cube World-inspired example.
- [Cube World community terrain recreation and green-to-yellow colour discussion](https://www.reddit.com/r/CubeWorld/comments/v757g5/).
- [Further Cube World colour discussion](https://www.reddit.com/r/VoxelGameDev/comments/1y6mkg4/how_the_color_works_in_cube_world/).

The 0fps article and Godot documentation were accessible; MakerTech, GameDev.net and the community discussions were located in search results. Direct playback of the videos, the Unity forum alternate and the two additional video titles/contents were not independently verified during this handover; check availability and relevance before relying on them. Community observations are hypotheses, not verified descriptions of the proprietary original shaders. Capture links, timestamps, visual observations and techniques in the lab's research notes.

## 3. Existing code and known blocker — resolve first

Review these files:
- `scripts/world/voxel_block_gradient.gdshader` — current repeating local-cell gradient, grain and Lambert lighting; no occupancy-driven AO.
- `scripts/world/voxel_block_material.gd` — shader material factory.
- `scripts/world/city_lab_mesher.gd` — greedy 16-cube sections, palette and exposed faces.
- `scripts/world/expansion_chunk_mesh.gd` — local surface mesh, one-column neighbour halo and trees/water.
- `scripts/world/expansion_terrain_data.gd`, `scripts/world/world_geography.gd` — continuous integer-addressed geography, biome colour and site style selection.
- `scripts/world/city_lab_architecture.gd`, `scripts/world/terrain_city_lab_plan.gd`, `scripts/world/city_lab_region.gd` — WFC/BSP detail pass and reserved road lots.
- `scripts/world/terrain_city_lab.gd`, `scripts/world/expansion_world_preview.gd`, `scripts/world/expansion_dwarven_preview.gd` — renderer consumers.
- `scripts/world/city_lab_edits.gd`, `scripts/world/city_lab_prefab.gd` — Creator, overlay identity, seven existing material IDs.

**Verified baseline CI results:** [Terrain City Lab validation failed](https://github.com/Smurfis/outpost-rpg/actions/runs/46259018922) despite zero-failure test summaries, because the final log scan caught repeated runtime SCRIPT ERROR messages. At `city_lab_architecture.gd:113`, `_interior()` assigns an untyped Array from a ternary to Array[Vector2i]. Inspect and correct the assignment (e.g. typed initialization followed by explicit append/assign of typed values); ensure furnishings actually execute and add assertions for their presence. Do not silence log checks. [Android preview export succeeded](https://github.com/Smurfis/outpost-rpg/actions/runs/46259018915); that does not establish runtime correctness, visual quality, or physical device performance. Fix and rerun the full suite before treating this baseline as green. No runtime code is changed by this handover itself.

## 4. Geometry-aware AO implementation

Design a shared occupancy/face-lighting contract for city blocks and height-column terrain. Start with two adjacent side samples and the diagonal corner sample for each exposed face vertex; if both sides are solid the corner is fully occluded, otherwise count the obstructing neighbours. Convert the discrete accessibility levels into a tunable soft curve. Sample in the plane outside the exposed face, not inside the solid block. Handle transparent materials separately and do not count water as opaque stone. For terrain columns derive occupancy at the sampled Y from the column height; for full city meshes use the block dictionary. Explicitly document both conventions (surface height vs solid voxel index).

Supply the factors in vertex colour alpha or a dedicated UV2/custom attribute while preserving RGB palette and opacity. Use interpolated corner values in the shader, choosing a consistent triangle diagonal based on opposing AO sums or implementing a justified bilinear alternative. Retain material/normal/lighting signatures in the greedy merge key; merge only when the lighting can be represented without losing internal gradients. Benchmark mesh count and vertex count rather than assuming merging is free. Consider packing corner data or a lookup texture if the measured result justifies it.

Read neighbour halos across chunks and sections, including diagonal corner samples; where edits are possible, rebuild all affected neighbouring sections. Verify no dark seams, light leaks, missing faces, mismatched diagonals, or AO popping as chunks stream. Test isolated cubes, concave and convex corners, adjacent faces, flat fields, vertical steps and cave entrances. AO must be view-independent; optional SSAO on higher settings may complement it but cannot replace it. Validate culling and normals rather than leaving unnecessary double-sided rendering enabled.

## 5. Procedural material and biome palettes

Expose configurable colour ramps and material profiles, independent of layout generation. The following swatches are starting art direction, not mandatory final values.

| Terrain/material | Suggested colours | Character |
|---|---|---|
| Grassland / meadow | #496c39, #66954d, #a9cb75, #b2a367 | rich green through fresh spring green to dry yellow |
| Forest / dense forest | #2b5039, #47794a, #79a45c | deep emerald shadows and muted leafy highlights |
| Dirt / soil | #544638, #796044, #a38b66 | earthy strata below grass |
| Sand / dunes | #ac7944, #d4ab6c, #f2dcaa | warm orange, gold, pale cream |
| Sandstone | #a77a50, #c69b64, #deb47e | distinct warmer sediment layers |
| Mountain rock | #515965, #82878d, #b6b9ba | slate shadows, muted stone highlights |
| Snow / ice | #839db8, #d1e2ed, #f5f7ef | cool blue shadows, luminous snow |
| Tundra | #727f78, #a0b6aa, #c7dae0 | desaturated cold grasses and rock |
| Coastal | #b4ab7a, #cabb88, #e9d9a6 | pale sand, damp edge variation |
| Caverns | #343d46, #626d78, #929087 | cool shadows, mineral variation |
| Roads / pathways | #514332, #8a795d, #a29377 | worn earth and rough cobble |

Use continuous, seed-stable noise at several scales: broad regional fields (hundreds of blocks), local patches (tens of blocks), and gentle optional microvariation. Suggested starting scales only; tune from real captures. Incorporate moisture, temperature, elevation, slope, surface/depth, and blend weights near biome boundaries. Preserve the existing world geography, island sizes, dunes, forests, site coordinates, and save semantics. Do not turn climate blending into abrupt palette stripes or alter generation classification just to improve colour.

Keep macro variation anchored to exact global integer coordinates, computed on CPU or passed as a bounded, deterministic phase/attribute; avoid converting astronomical coordinates to float uniforms. Use local mesh coordinates for repeated block-level shading. Verify negative coordinates, very distant regions, adjacent chunks and origin rebases. Never use screen coordinates or time-dependent noise for permanent terrain colour.

## 6. Material-specific face shading and lighting

Experiment with soft vertical face ramps (lighter upper surface, gently darker lower edge), subtler horizontal gradients, directional lighting and controlled ambient tint. Grass, sand, stone, soil, wood, snow and fabric must have independent parameters. Do not force an identical effect across all surfaces. Sand should look smooth and golden, rock should feel weighty with recessed shadows, grass should remain vibrant, and snow should retain blue-tinted shade.

Separate macro palette, face gradient, AO and lighting controls so each can be compared independently. Blend effects without crushing blacks, double-darkening creases or making every single voxel visually outlined. Test gentle grain versus no grain; favour a clean look. Verify renderer-specific colour space and avoid double gamma conversion. Keep water on a suitable separate material if the terrain shader degrades it. Respect vegetation, foliage and existing water rendering.

## 7. Settlement and architecture integration

Preserve existing WFC lot solving, BSP keep, deterministic entrances, path reachability, terrain steps, Creator/prefab operations, edit overlays, and isometric interior cutaways. Retain the open-roof visibility until a validated roof-removal/cutaway solution exists.

- **Goblin City:** weathered timber (#896343), rough stone (#77796b), dark supports (#494139), rust-red accents (#863d31), green ground (#667451) and worn paths (#9b8866). Build on layered foundations, roof trim, recessed windows, uneven supports, striped market canopies and residential/workshop/storage roles. Keep main roads wide, residential streets narrower, grass shoulders and entrance approaches connected. Long-term character: forge, tavern, barracks, chieftain hall, mining warehouse, lanterns, barrels, scavenged materials and meaningful NPC activity; these are not already implemented or prerequisites for shader approval.
- **Dwarven City:** carved slate-grey stone (#686e76), deep stone (#424953), bronze (#c29343), warm structural trim (#ad9270). Apply the same material contract to the mountain entrance, spiral descent and linked city without breaking the gate-to-keep route.
- **Skeletal City:** faded bone (#c0b29b), decaying grey masonry (#929087), deep slate (#43454a), desaturated purple (#62617e). Currently a visual profile, not a full undead faction or independently implemented underground civilisation.
- Maintain woodland, sandstone, northern and coastal profiles; future human, elven, orc and other architecture must be extensible without rewriting the renderer. Keep structural material distinctions between foundations, walls, timber, roofs and trim. No automatic migration of old edit overlays; preserve profile-specific identities.

## 8. Shader comparison laboratory (required)

Create an isolated runnable scene using actual voxel meshes, not a static mockup. Suggested `scenes/voxel_shader_lab.tscn` and related scripts. Include a compact test strip plus explorable examples: flat grass, rolling green-to-yellow hills, stepped cliffs, sand dunes and sandstone, dense woodland, snowy mountains, rock/soil cross-sections, cave entrances, roads, Goblin housing and Dwarven/Skeletal masonry. Include identical concave/convex AO fixtures and a chunk-boundary fixture.

Provide live controls and reset:
- Baseline / gradient-only / AO-only / regional colour-only / combined candidate.
- Biome selector: Grass, Sand, Stone, Snow, Forest, with remaining profiles accessible.
- Gradient, contact shadow/AO, colour variation, grain, lighting, ambient tint and sun direction.
- Example initial UI values 35% gradient, 45% contact shadow, 25% colour variation (illustrative control values, not validated shader constants).
- Camera rotate/zoom, fixed comparison cameras, identical seed and lighting, optional split screen, debug views of normals/AO/biome weights/chunk borders.
- Preset save/export (small text config), clear default and reset; desktop and touch-accessible controls.

Capture actual rendered baseline and candidate screenshots at matching seed, angle, zoom and lighting. Include close shots of contact corners and wide landscapes across biome boundaries. Repeat with several seeds, both renderer targets where available, and Android-like resolution. Evaluate against the references and iterate, recording what changed and why. Headless imports and successful APK exports alone cannot prove visual quality.

## 9. Android-first performance and integration constraints

Use the repository's Godot 4.7.2 configuration and GL Compatibility path; verify actual renderer settings rather than switching the project to Forward+ for a prettier screenshot. Keep chunk-local meshes and the existing 16x16 surface chunk budget (desktop radius 3, Android radius 2); do not add a MeshInstance3D per block or introduce unbounded caches. Prefer inexpensive arithmetic, packed attributes, shared materials and small optional lookup textures. Benchmark before adding occupancy textures, dynamic lighting or high-frequency fragment work. Preserve exact world addressing and floating-origin rebasing. Investigate cull mode, overdraw, draw calls, mesh rebuild cost and shader ALU cost.

Offer Low/Medium/High profiles only if justified by measurements: low retains the art identity and inexpensive contact shading; medium adds higher quality blending; high may add optional richer effects where supported. Use the isolated World Lab APK application ID `com.fivestarinteractive.outpost.worldlab`. Do not alter Alpha/stable signing or releases.

## 10. Execution order and evidence

1. Fix the baseline typed-array runtime error; rerun existing tests and prove interior furnishing presence.
2. Research references and establish real rendered baseline screenshots and performance metrics.
3. Implement and unit-test AO occupancy/diagonal/merge contract on fixtures, integrate city and terrain.
4. Develop macro palette blending, material-specific gradients and lighting; expose controls in the shader lab.
5. Iterate visually with matched comparison captures across biomes and settlements; profile and tune quality presets.
6. Integrate the selected candidate into World Lab, re-run deterministic streaming, city, Creator, dungeon and mountain-route regressions. Export isolated Android preview; distinguish export verification from actual device playtest.
7. Commit focused changes to the feature branch using a non-force update; provide commit SHA, test results, comparison captures, settings, performance measurements, limitations and APK artifact link.

Existing test entry points:
```sh
godot --headless --path . --script res://tests/terrain_city_lab_plan.gd
godot --headless --path . --script res://tests/world_geography.gd
godot --headless --path . --script res://tests/expansion_world_preview.gd
godot --headless --path . --script res://tests/city_lab_dungeon_connectors.gd
godot --headless --path . --script res://tests/city_lab_dungeon_sector.gd
```

Also run the repository's complete Terrain City Lab CI workflow, headless scene launches, and isolated World expansion Android export. Add focused shader lab fixtures/tests and ensure the log scan catches script/shader errors. Record actual CPU generation/mesh time, frame time (median/p95), draw calls, triangles/vertices, memory and device/renderer/resolution details for baseline and candidate under identical conditions. If hardware or graphics capture is unavailable, report that clearly instead of inventing measurements.

## 11. Acceptance checklist

- [ ] Existing baseline runtime error fixed and full CI green; no suppressed errors.
- [ ] Convincing, visibly improved Cube World/Trove-inspired block gradients and soft contact shading, evaluated using real captures.
- [ ] Distinct, attractive material/biome palettes and smooth natural regional colour variation, especially grass and sand.
- [ ] Correct concave corner shading without excessive outlines, repeated bands, seams or light leaks.
- [ ] Stable across chunk borders, stream-out/reload, negative and far coordinates, and origin rebases.
- [ ] WFC/BSP districts, entrances, roads, Creator/edit overlays and dungeon/mountain routes preserved.
- [ ] Goblin, Dwarven and Skeletal visual identities maintained.
- [ ] Actual shader comparison lab with live controls, baseline and documented settings.
- [ ] Measured performance comparisons; no unjustified regression or renderer switch.
- [ ] Isolated APK export and physical Android validation reported separately.
- [ ] No Alpha/main/stable changes or production save migration.

Do not claim the milestone complete because a shader compiles or because a CI artifact exists. The owner wants Codex to go all out on the actual look, with an evidence-led iteration process and room for further visual feedback.

Related: [World expansion](INFINITE_WORLD_GENERATION.md) and [city architecture pass](CITY_ARCHITECTURE_VISUAL_PASS.md).
