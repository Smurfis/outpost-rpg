# Phase 5C — persistent underground excavation

Base: f996e3ce (Phase 5B candidate). This branch extends the existing real RPG edit transaction, not a second terrain or inventory system. Preserve the prior checkpoints. Codex should actively change, optimise or replace provisional code when evidence warrants it.

## Implementation trail
- f06b16f2: dry excavation policy, signed face-neighbour section coverage, permanent exposed-face check.
- 7f4f7fa4, 7f9031fb, 0dc9b409: live experimental_building.gd integration, early request and preview/pick guards, exact material/origin receipt, physical reach, tool and selected-material revalidation.
- cf6944b4: invalidate remembered resume floor when edit changes its support or headroom.
- 9b87b95e: bounded policy regression fixture.
- 1151370e, 9c033b1b, 9212a3ab: real RPG isolated-save excavation fixture, actual generated starting rock and native face raycast, restart accounting, timeout.
- 66d02149, 9b4a8858: optional bounded preparation deadline, integrated into deep edits without granting jump-motion exceptions.

## Behaviour and scope
OUTPOST_DEEP_EXCAVATION=1 plus restoration and regional cache enables natural mainland edits deeper than the original six-block surface allowance, up to 24 blocks below original column height (provisional policy), at Y>=0, inside existing +/-128 vertical envelope. All other original depth, placement, collision, reach and inventory guards still apply. The protected Outpost, original archipelago and authored city, camp/prop reservations, wet/deep coastal additions and owner seam are not opened. The existing shallow coastal rules are unchanged. No new bedrock, new generator, fluid simulation, save version or release flag default.

Use the existing physical streamer. Require the actual loaded face-neighbour halo, permanent exposed occupancy, current source material and origin, and real physical line-of-sight from hero, not a camera-cutaway projection through solid rock. Removal retains conservative actor/support clearance. Placement keeps original capsule and other physics checks. Reject stale target, changed selection or invalid tool before publication. Existing worker preparation, batched visual/collision swap and regional journal mark remain authoritative. Inventory debit, drop creation and tool wear occur only through the existing successful edit callback; existing regional checkpoint commits them together. A 15-second provisional deadline aborts deep preparation without spending materials or granting old-collider movement receipts. Saved floor support/headroom edits clear the remembered resume point; ordinary safe-floor refresh may establish another. No new player-built cave owner is activated.

## Acceptance
Godot 4.7.2 with native Voxel Tools:
- --headless --path . --script res://tests/phase5c_excavation_policy_test.gd
- --headless --path . --script res://tests/phase5c_excavation_live.gd -- prepare
- Same live script with -- break timeout, then -- break staged / -- break verify staged, -- break published / -- break verify published, -- break after / -- break verify after.
- From the successfully broken wall repeat -- place timeout, -- place staged / -- place verify staged, -- place published / -- place verify published, -- place after / -- place verify after. A killed process is deliberate for staged/published/after. Use the same fresh isolated APPDATA for each sequence; never a real player slot. Fixture prepare seeds a small underground room in actual generated rock via regional cache for controlled starting geometry. All actual tested wall edits use game.building._request_terrain, not injected edits.
- Verify actual physical collision, signed seam, saved resume, inventory+drop conservation, wear, timeout and crash recovery. Exercise actual mouse/touch mining hardness, build preview, stepping into newly dug corridors, jump placement and ordinary shallow/owned-island regressions. The new fixture calls the transaction directly, not input events. Run Phase 4A/4B exact-head tests and Phase 5A/5B tests. Inspect both renderers and Android.

## CODEX REVIEW / outstanding
No Godot binary available in this environment. All new code and fixtures uncompiled/unrun. Do not interpret fixture creation as acceptance. Test the provisional depth/timeout on target hardware; improve prewarm and memoisation instead of bypassing physics. The new line-of-sight check is intentionally conservative and can reject apparently visible cutaway cells; profile per-pick/per-preview costs and check seam readiness, support orientation, native fallback shape semantics and UI feedback. Test real player excavation from surface down into room rather than only seeded test-room edits. Cave air clearance is not a full structural stability simulation. Actual native owner promotion for original island caves remains blocked by global mine-cycle binding and population/water acceptance (Phase 5B doc). Do not relax those guards or turn off mine renewal. No changes to generation or production release branches. Phase 5D: cave-aware player/NPC navigation, readiness across vertical sections and route invalidation after live edits, using original gameplay controls. Continue without losing original HUD, world, mine or camera identity.
