# Gardening — physical section shape publication

Base: feature/gardening-soil-and-growth-foundation at 68a23b88. Independent of the unverified multi-owner terrain integration at 9304f622. All new code and fixtures remain uncompiled and unrun in the assistant environment.

## Implemented

- Sparse logical 0.9-height shape metadata alongside existing compact material occupancy. Existing IDs 0..7 and regional edit page format unchanged.
- Existing worker snapshots copy the exact shape metadata for the current section and six face neighbours. Preserve unaffected original greedy quads; split only quads containing lowered cells. Add fractional tops, sides and neighbour-owned 0.1 lips. Use the existing soil atlas and original base mesh material. No coplanar soil overlay or second floor.
- Main-thread publisher creates one mesh and matching concave collider for shaped sections. It retains the original native full-cube path for unaffected sections. Shaped collision is explicitly labelled shape_aware_collision, not voxel_tools_collision. This is a partial-height fallback in the existing native-world streaming pipeline, not native Voxel Tools custom-model support.
- request_surface_edits uses the existing bounded staged edit, worker revisions, old resident retention, face-neighbour pin set and atomic batch publication. Late guard failure leaves authoritative occupancy/shape state unchanged. Ordinary material/crater edits may not invalidate a lowered floor. A single ordinary block placement above unplanted lowered support can restore it to full grass (material 1), place the chosen block above and debit only the selected block in the existing RPG completion callback. Jump placement on lowered support is conservatively refused.
- Opt-in gardening_live.gd coordinates actual mainland plot checks, garden actions, inventory deltas, active-world clock and visible crop models. State is stored in the existing player checkpoint, and stream shape metadata is derived from that state before first publication. Normal checkpoint writes are refused during pending garden edits. On checkpoint failure the garden retries the combined save without replaying the operation. Existing material-only journal refuses to serialize nonempty shape metadata.
- Valid stored garden state is restored even without the action flag; malformed/incompatible garden data refuses further checkpoint writes. No independent garden save file.
- Existing ecology avoids allocating resources over cultivated footprints. No original island route, cave, coastline, procedural generator, protected castle or HUD redesign.
- tests/gardening_stream_publication_test.gd exercises the actual section worker and main-thread publisher using controlled flat occupancy across a signed seam: fractional floor raycasts, lip ownership, equal-height seam, late guard rejection, one collider per section, compound placement with one debit, shared regional checkpoint reload and section eviction/reentry. Fixture supplies controlled occupancy and synthetic permission/placement accounting; it does not prove actual RPG command/input acceptance.

## Isolated developer entry points

Use OUTPOST_GARDENING=1 and OUTPOST_GM_MODE=1 on the restored adventure, with a dedicated APPDATA/test slot. Existing gardening bench, hoe and seeds remain ordinary RPG items. Developer actions queue work for the physics boundary. They do not grant items or bypass ground/actor/ownership checks.

- .garden status
- .garden till X Y Z [X2 Z2]
- .garden path X Y Z [X2 Z2]
- .garden water X Y Z [X2 Z2]
- .garden plant berry_seeds|herb_seeds X Y Z [X2 Z2]
- .garden harvest X Y Z [X2 Z2]
- .garden restore grass|dirt X Y Z [X2 Z2]

Coordinates are logical solid ground cells, not feet coordinates. Rectangles are bounded to 16 cells and four affected sections, with one common elevation in this developer interface. All cells must be within the original building reach and on synchronized, editable, dry mainland ground. Equipped active hoe required for till/path; watering currently requires a nearby loaded open-ocean source. A planted crop prevents ordinary support cover or explicit fill. Sapling promotion remains separate. No pointer/touch drag controls wired yet.

## CODEX REVIEW — acceptance and optimisation

1. Compile the exact tree with Godot 4.7.2 and real native Voxel Tools runtime; resolve any typed GDScript/API issues. Run gardening_state_test, gardening_surface_geometry_test, outpost_gardening_equipment_test, gardening_stream_publication_test and prior physical stream, section publication, regional checkpoint and Phase 4A fixtures. No runtime passes claimed.
2. Verify geometry/collision parity on actual OpenGL, Vulkan and Android; affected base quads may have changed AO after splitting, and fractional fallback lips use original atlas material rather than the exact base terrain shader. Profile memory/publication latency. Prefer native custom shape meshing if the exact collision and face validation can be expanded without altering ordinary IDs or introducing duplicate colliders. Preserve cutaway, shadow and renderer diagnostics; no city/cave/island shape activation until parity proven.
3. Verify the live command path on real mainland natural surfaces and at signed section seams. Exercise hoe equip, till, plant, harvest/regrow, dry/rewater, full-grass restoration, actual inventory and protected prop/cave/water/actor rejection. Existing garden guard requires current visible halo; rejected commands may need manual movement/retry. Test actual resource/portal footprints and old saved state.
4. Audit the pending garden save contract and failure recovery across the full RPG: ordinary crafting, loot, storage, death, teleport, pause and quit may mutate other game state while retry is pending. Require strict shared snapshot isolation if needed; verify process-kill before prepare, after shape publication, before checkpoint replacement and after durable replacement. Keep the original checkpoint authoritative, never replay a harvest. Check all 12 construction crash pairs again on accepted integration.
5. Crop visuals use bounded visible-only nodes; profile and batch by section/mesh into MultiMesh. Moisture texture refresh is deferred until a nearby actor-safe edit; logical clock/growth and geometry height remain authoritative. Improve watering policy using actual water tools and loaded-water receipts; tune timings. Full-grown trees need the existing ecology/prop ownership and harvesting contracts, not a separate resource tree implementation.
6. Next: integrate proper PC face picking and drag selection and mobile tap/hold/drag using original radial/quick-tool UI, then original-island shape parity (preserve original paths, coastline, cave footprints and native owner checks), real crop/tree resource integration, full persistence and graphical acceptance. Never silently enable multi-owner activation or merge protected branches.

No release build or APK. This is a candidate implementation, not a verified playable gardening release.
