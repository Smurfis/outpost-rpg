# Phase 5B — physical cave ownership candidate

## Continuation and intent
Base: Phase 5A 32157e8d. Implementation branch feature/phase5b-cave-ownership; candidate/fixture through b4fa8fe7. This is not a competing terrain engine. It extends the existing original-island snapshot, native mesher, regional page cache, and staged publisher. The owner asked us to integrate to the best of our ability and leave a durable development trail so Codex can review, change, optimise and build on the implementation. Do not preserve provisional code merely because another assistant wrote it. Preserve the accepted behavior and checkpoints, not implementation accidents.

## Implementation map
- fd914d9b: island_cave_ownership_candidate.gd, bounded topology/occupancy and actual off-tree native-collision validation.
- 89943318: legacy chunk coverage for cave roof/shadow/ground/collision.
- 8ff800a2: actual RPG staged candidate, guarded actor safety and developer commands, explicit durable commit refusal.
- 110e8585, 12084866, b4fa8fe7: native extension fixture with original seeded cave and real physical publication, rejection/cancel and floor raycast.
- 64bfe686: support static stepped caves adjoining a natural cave while excluding actual renewable mine footprint.
- c7d350c0: compare prepared padded occupancy, atlas metadata and revisions to current source, require native exact face parity.
- dae48e86: capture paired roof/shadow and preserved prop identities.

## Admission and transaction contract
A candidate requires a 48x48 aligned, bounded, unowned footprint outside protected Outpost, original topology snapshot equality, actual mine access footprint clearance (3-unit margin), natural cave presence, dry supported two-block headroom, existing ownership/actor/coop/edit guards, and loaded legacy chunks. Static stepped caves can coexist. Cave spans and upper air are accounted for under the existing 32-section cap. Cross-boundary cave columns are recorded and their generated apron must match the original source; this is NOT a live seam handoff. Any saved edit in candidate footprint or incompatible seam occupancy rejects the proposal without changing it. No player block, prop, legacy roof/shadow or collider is retired. No independent save or geometry owner.

Actual streamer stages candidate via stage_owner_handoff; generated occupancy, original atlas metadata, prepared node/revision and Voxel Tools exact collision face parity are checked. No fallback collider counts as success. The original scene remains authoritative. Cancelling disposes staged nodes and visibility requests. Existing surface acquisition path remains unchanged. Candidate readiness is diagnostic, not authorization to commit.

Development-only flags: OUTPOST_NATIVE_CAVE_PRESENTATION=1, OUTPOST_CAVE_OWNER_CANDIDATE=1, OUTPOST_MULTI_OWNER_ACQUIRE=1, OUTPOST_MULTI_OWNER_STREAMING=1, actual native section collision enabled and bound original topology/region cache. With a real isolated restored adventure, load the candidate's original chunks from safe adjacent land, stop movement, keep actors outside area+3, and issue .owner cave-stage X Z (aligned signed 48-block address). .owner cave-status reports candidate inspection; .owner cancel disposes. .owner commit intentionally refuses. No default enablement.

## Acceptance and remaining blockers
Run with real extension and isolated APPDATA/save:
- Godot 4.7.2 --headless --path . --script res://tests/phase5b_cave_ownership_test.gd
- tests/phase5_native_cave_presentation_test.gd
- original natural cave/mine renewal, native section collision and atlas tests, Phase 4A/4B exact-head acceptance matrix.
- In actual RPG, inspect candidate dry footprint with actual props, original cave network, nearby column seams, original roof+shadow and collision node identity. Revalidate after cancel, approach/unload, edit and topology change; prove no durable save change. Compare native face and physical raycasts, movement/step/jump, click-to-move, touch, camera orbit and shader visibility in both renderers. Native source test does not replace this acceptance.

CRITICAL: the existing ownership ledger binds all areas to a single global mine-cycle/topology digest. Renewing the unrelated Goblin mine can invalidate that binding even if a natural cave is unchanged. Do not work around by disabling renewal, ignoring digest, editing saved owner metadata, or silently falling back to legacy geometry. Before durable cave promotion, implement and test a versioned per-region immutable topology identity or a coordinated renewal rebinding transaction (including durable old-save compatibility and interrupted renewal). Prove native population/prop support and navigation, correct legacy roof bookkeeping and old shadow-only removal, atomic restart recovery, owned/unowned cave seam admission and current native room mask on actual owned cave. Protect authored mine/portal/castle, natural cave population and wet cells; keep existing excavation restrictions until 5C and 5F. A real cave acquisition fixture must never fake a durable owner.

CODEX REVIEW: candidate checks whole bounded section span and re-samples cave columns and halo, compares padded snapshots and native exact face coverage in a one-off readiness check. Profile CPU allocations and time; amortize via revision-bound receipts/worker validation if measured expensive. The candidate may reject natural footprints with low floors, too many sections, a populated legacy cave, stale prop nodes or insufficient halo. Report exact rejection reason and adapt within safety limits; do not increase cap or manufacture a flatter cave. Verify actual seed candidate availability before promotion. The status is informational and can become stale; always revalidate immediately at a future durable commit. No live acquisition, renewal rebinding, underwater excavation, general cave generation or RPG acceptance is claimed. No Godot executable was available in this environment, so all new code is uncompiled and tests unrun.

Next: Phase 5C persistent underground excavation foundation in a separate descendant lane, keeping existing production guards until the above ownership and water gates pass. Return to 5B promotion with actual runtime evidence and address the binding issue before activating native cave owners.
