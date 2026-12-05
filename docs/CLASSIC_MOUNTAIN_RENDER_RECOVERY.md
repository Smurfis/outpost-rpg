# Classic Outpost mountain view and moving-line rendering recovery

Base: feature/phase4b-regional-ownership-foundation at 0849de70. This is a distinct rendering candidate, not an ownership activation or world regeneration. Phase 4A/4B acceptance remains open.

## Owner acceptance

Preserve the actual restored RPG: original island/archipelago, paths, terrain palette, resources, caves, settlements, ocean, HUD, character, camera controls, terrain collision, editable voxels, current saves and existing far-travel behavior. Do not replace it with a voxel demo or increase the physical section budget to conceal a visual problem.

Symptoms: from high mountains and when looking down/rotating, distant terrain looks like a smooth mesh rather than blocks; the user also reported fine moving diagonal lines on bright land, with severe woodland/orbit performance loss. No exact reproduction capture from this branch exists yet.

## Implemented rendering candidate

- Existing distant_terrain_lod_mesh.gd uses interpolated triangular heightfields; voxel_native_distant_lod.gd is a separate native-profile-only proxy, not the restored mainland route.
- New distant_terrain_voxel_proxy.gd draws horizontal plateaus and vertical exposed cliff faces from the *same* expansion terrain data and palette. Both near/far LOD share a four-block boundary lattice; coarse tile interiors use an eight-block plateau. The higher tile alone owns each proxy-to-proxy cliff. Optional existing natural physical-neighbour curtains are inset by 0.02 to avoid coincident cliff planes. No collision/occupancy/edit changes.
- Existing distant_terrain_lod.gd retains its cache, tile cap, asynchronous single worker, one-publication budget and ownership exclusion. Cache keys/worker jobs include stepped mode and seam masks. Seam neighbours are derived before camera filtering to avoid needless orbit rebuilds. A retiring physical column removes any adjacent stale proxy cliff tile before publication; the normal budget rebuilds it.
- continental_lod_bridge.gd selects the stepped renderer for restored Outpost only. OUTPOST_SMOOTH_DISTANT_LOD=1 restores the prior geometry for controlled A/B runs with the same save/seed. Legacy/direct LOD callers default to the old geometry. The separately scoped native laboratory is not changed.
- Renderer camera budget exposes default (0.1 depth / 2.0 normal), balanced (0.15 / 2.5), normal (0.1 / 3.0) and strong (0.25 / 3.5) shadow biases. Restored desktop defaults to balanced, unless OUTPOST_SHADOW_BIAS_PROFILE overrides it. Normal shadow budgets, cascade counts, lighting colors, world clock, torch and cave policy unchanged. This is a provisional anti-acne tuning, not a proven cure.
- GM .render bias default|balanced|normal|strong|status and .render sun freeze|run are session-only diagnostic tools. Freeze affects only outdoor sun orientation, not the day/night clock; cave override remains active. Existing .render shadows on/off and .render water on/off remain available.

## CODEX REVIEW / potential optimizations

- Confirm that the smooth landscape the user sees is the restored mainland LOD rather than another visual path. This patch removes slope interpolation in that route; it is not proof of the reported screenshot's cause.
- Fixed lattice terrain uses at most 112 triangles per tile including walls (plus up to 240 tree triangles); flat tiles need 32 top triangles. This raises worst-case far-LOD triangle count versus the older 24-triangle coarse heightfield. The tile/radius/worker budgets are unchanged; region batches remain bounded at four tiles x (112+240) triangles. Measure frame time, worker and upload time, render instances and memory on Radeon and Android. Greedy same-height/same-palette merging is welcome if it preserves boundary vertices, top appearance, tree anchors and exact ownership exclusions.
- At physical handoff, retiring adjacent cliff tiles can briefly expose a gap during budgeted rebuild. Consider separable seam surface publication or an atomic visual-only replacement to eliminate the transient without overlapping native geometry.
- Bias tuning needs real renderer evidence. Shadow acne can move with the sun, but water mask depth/overlapping geometry and other shader/atlas faults remain plausible. Do not globally disable shadows or water, change the day/night cycle, increase render cost blindly or alter the original terrain material identity. Restore the original bias if the candidate detaches contact shadows.
- No new code has been compiled or run in this environment.

## Reproduction / verification order

1. Run tests/distant_terrain_voxel_proxy_test.gd, tests/render_shadow_bias_profile_test.gd, tests/distant_terrain_lod.gd, tests/distant_terrain_lod_continuity.gd, tests/renderer_lod_async.gd, tests/outpost_continental_lod_live.gd, tests/render_shadow_diagnostic.gd and tests/render_water_diagnostic.gd. Use the recovered Godot 4.7.2 runtime, isolated APPDATA, exact commit and renderer recorded. Unit/fixture passes cannot replace a graphical acceptance.
2. Launch the actual restored Outpost adventure, same save/seed and launch flags, on Radeon OpenGL and Vulkan Mobile. Visit original island, coast, mainland mountain and dense forest. Capture the same position and camera at four yaw angles, high and low terrain viewpoints. Compare baseline OUTPOST_SMOOTH_DISTANT_LOD=1 and stepped default. Confirm visible block silhouette, no persistent seams, floating trees, holes, mixed ownership or changed physical floor. Check existing far travel/save/reload and construction.
3. At the exact original line-artifact location and orientation, record .render bias status, then compare .render shadows off/on, .render water off/on (one change at a time), .render sun freeze/run, and .render bias default/normal/balanced/strong. Keep camera and render scale fixed; repeat with orbit. If neither water nor shadows changes the symptom, inspect depth overlap, material/mesh winding, atlas sampling and physical/LOD handoff rather than escalating bias.
4. Record screenshots and median/p95 frame time on the target laptop. Preserve contact shadows, terrain detail and original art; validate on actual Android before shipping. Re-run Phase 4A acceptance and the existing region tests after combining verified lanes.
