# Original natural cave population — native admission (10 December 2026)

Base bbbb53a4, native cave ownership policy. Continue existing feature/phase6-native-cave-population at 51346f83 rather than recreating its six commits.

## Changes
Existing branch work adds opt-in guardian motion admission before move_and_slide and actual voxel step probes, retaining default dungeon/renewable mine behavior; native natural guard logical route, bounded physical search, edge checks, swept NPC reservations and release; original ore support and interaction guard, stable original object and encounter identities, deferred spawn tracking. Further changes:
- 5776f51f: original archipelago lifecycle calls deferred ore readiness and population unload.
- a2f53396 / 42c7732d: shared RPG target availability rejects unsupported population objects and unadmitted native guards.
- f93211f7: hide retiring ore, stop guard physics and cancel telegraph before releasing reservation.
- 7827a4b1: concealed native spawn tests actual ready occupancy rather than stale original rock; unknown native voxels do not establish concealment.
- 30c7665a / 02821068: focused fail-closed fixture and combined runner. Fixture uses synthetic island/closed admission and actual scripts; it is NOT proof of real live native population parity.

## Outstanding
All code uncompiled/unrun here. Check actual Godot runtime and original guard/ore placement, duplicate suppression, original loot quantities, HP/death save and restart, native floor ray and actual capsule clearance, step/slide/gravity reservations, unloading while pursuing, route retry budget, body dimensions, origin shift, native/legacy seam and visibility. Native pursuit intentionally refuses mixed owner seam motion until validated. Review reservations after blocked motion and actual slide, spawn capsule overlap, and stale reservations at death/unload. Original chest/portal/surface props use existing population gate; their native support/placement parity remains unverified. Permanent cave ownership remains disabled at durable writer and boot, so native population code is a staged integration, not a new playable cave release.

Next: island water/shore/swimming parity and explicit dry cave admission proof, then accepted durable cave promotion using existing scoped append and restart barriers. Preserve original mine renewal and protected release branches. Codex can correct/optimise with actual runtime evidence.
