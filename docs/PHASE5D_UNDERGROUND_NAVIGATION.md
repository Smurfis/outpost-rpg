# Phase 5D — underground navigation and route invalidation

Base: 75fa137f (Phase 5C). This extends the original click/tap controls and physical actor admission; no parallel movement engine or new world generator. Codex is authorised to improve, replace or optimise provisional implementation while preserving Outpost's intended controls and accepted checkpoints.

## Implementation trail
- f05e7d74, fd92bd73: shared bidirectional step clearance for BFS and bounded NPC search, one bounded multi-goal perimeter search, admissible local heuristic.
- d08a5137, 41059645: live native floor, support, headroom and owner readiness; temporary crater exclusion, original flood test, reused solver.
- bababf2a, 734e4fcc: native click plan for cave entry/exit, logical 3D floor centres, bounded approach goals; force native on replan, never fall back to roof/surface routing.
- 22e45b16: player native waypoint anchor, real vertical/grounded arrival, current edge readiness and blocked-route state; scene-space origin shift accounted for.
- 839e6711, 9b615e34: common PC/touch control path retains target and destination, bounded 0.35s retries and 8s blocked timeout, respects existing 22s route timeout.
- d7a17396, 172d929c, 069dcef8: continental Goblin route search and optional actor edge-readiness hook, large actor flat footprint guard and vertical arrival. Existing City Lab hook callers remain compatible; projectile segment checks unchanged.
- 1275181b, 62ebe280: signed horizontal/vertical seam, ascent/descent clearance, multi-goal and live occupancy mutation policy fixture.
- a875a4f9: extend actual RPG Phase 5C isolated native room fixture with accepted route, real staged construction obstruction, safe stop and alternate physical floor traversal.

## Contract
Unknown/unpublished sections do not provide route nodes. Both sides of a cardinal one-voxel step require real support and headroom through the higher floor's body band. The readiness callback covers the extra cells across section boundaries. Native owner routes must use current physical publication and the original column bridge when applicable; no legacy projected cave-floor fallback on native routes. The permanent route excludes temporary crater cells and known wet floors; current movement and capsule collisions remain authoritative. A route does not reserve the whole world or cause NPCs to expand residency. Player replans only while the existing destination remains active. Manual steering, modal cancellation, auto-step, gravity, collision and normal overworld controls remain unchanged. Rebase shifts scene-space route anchor with waypoints.

## Acceptance
Run exact HEAD Godot 4.7.2 with native extension:
- --headless --path . --script res://tests/phase5d_native_navigation_test.gd
- In a fresh isolated APPDATA: --headless --path . --script res://tests/phase5c_excavation_live.gd -- prepare
- In that same isolated slot: --headless --path . --script res://tests/phase5c_excavation_live.gd -- navigate
- Repeat 5C edit/crash fixtures in separate fresh slot, Phase 5A/5B and Phase 4A/4B gates, existing player controls, cave and city/large actor fixtures.
- In actual RPG exercise mouse/tap from above ground down a real excavated stepped tunnel and back, signed seams, low roof, stacked floors, blocked/alternate route, build/break while walking, streamed-out next floor, floating-origin rebase, manual cancel and resource/enemy approach. Test Goblin pursuit, retreat, death/retire, route loss and replan under terrain edits, actual large actor constraints. Both GL and Vulkan plus Android.

## CODEX REVIEW / limitations
No Godot binary available here; all code and fixtures uncompiled/unrun. Live fixture uses controlled fixture-only room generation and direct shared control planner (not synthetic mouse/touch events). It checks route stop and a subsequent alternate click, not automatically finding a detour around a still-reachable target. Runtime validation of a real staircase, automatically selected alternate detour and actual NPC traversal remains outstanding. Native replan is conservative when actor is between steps or publication unavailable; 8-second retry and old overall route timeout provisional. Route validation is next-edge based, not an eagerly rebuilt global graph. A farther edit is detected when its edge is reached; measure repeat searches and cache current section receipts if expensive. Existing 4096-node player and 3500-usec NPC search budgets retained; interaction perimeter candidate sampling and repeated native owner checks need profiling. Physical interaction range/LOS and station-specific legacy planner still need parity checks; route perimeter ray may conservatively reject some collidable resource targets. Authored original cave owner promotion remains blocked by 5B's global mine-cycle binding and population/water gates. No new ownership or save format, cave layout or release promotion. Next Phase 5E: original physical underground settlement integration and entrances; preserve existing city plans, terrain owner, actor footprints and actual navigable access; no duplicate city generator.
