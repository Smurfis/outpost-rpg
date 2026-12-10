# Durable regional ownership migration — part 2

Base d318c858, regional topology proof. New branch feature/phase6-durable-regional-ownership. No protected branch modifications.

## Implemented
- afe3ac5b / 86b72e2f: v3 reservation record and v2 canonical ledger. The six record fields are version, world_seed, generator_version, surface_trial, areas, receipts. Each sorted aligned area has exactly one versioned proof; strict bounds/shape/digest/order validation. Old v2 reservation/v1 ledger and historical digests retained. No new cave acquisition authorization.
- 50d15b9d: regional record builder uses exact hydrated legacy source and global binding before capture. Scoped source verification compares actual region identity, not historical mine cycle; old records still use exact global binding.
- 904fbd7d / a9ac2812: append-only scope migration intent/marker in existing .owner.add.* namespace, after all legacy additions committed. Old code rejects unfamiliar scope suffix rather than silently accepting downgrade. Migration copies latest valid matching *disk* v6 checkpoint, modifies only island_ownership, verifies all page references, and replays exact bytes to backup and main before marker. Never delete a durable intent to recover. Marked migrations do not replay historical inventory; missing marker with newer scoped checkpoint fails closed. One-time same-area migration only.
- 382c15c7 / 5a112551 / 2b0f5c2d / 30ddd691 / b2f3caab: integrate boot validation and optional migration before mixed stream attachment, scoped checkpoint recovery and ordinary save path, area catalogue and whole-area coverage verification. Ambiguous migration failure keeps ownership closed and blocks saving. Scoped ordinary save requires attached current physical topology.
- 3945391d / 7a66e2f4: disk-backed test with one and two existing owners, real immutable edit page, changed current inventory, migration, simulated interruption after backup write, recovery without flag, later progress, old format/unanchored/lost marker rejection. Integrated acceptance runner.

## Activation and compatibility
OUTPOST_REGIONAL_OWNER_MIGRATION=1 is an explicit developer-only startup migration switch. Do not enable in existing user/release saves until accepted on a copied test slot. Existing unbound reservations cannot be migrated; first-owner committed anchor and exact old source required. Existing scoped saves recover with flag off. Existing OUTPOST_MULTI_OWNER_STREAMING requirements still apply. No owner removal, no scoped owner addition (deliberately blocked until scoped append transition is implemented), no durable natural cave acquisition. Global mine cycle dependency remains in the *running stream* guard and worker snapshot. After renewal, a scoped save can be validated against the newly hydrated source on restart if all region proofs match, but uninterrupted live ownership/streaming is NOT implemented. Do not disable mine renewal or ignore the guard. Existing source proof cost requires profiling, especially whole-area coverage checks.

## Acceptance
Godot 4.7.2 with matching native extension, isolated fresh APPDATA:
```
--headless --path . --script res://tests/phase6_regional_migration_test.gd
--headless --path . --script res://tests/phase6_regional_topology_test.gd
```
Or use tools/run_phase5_acceptance.ps1 default policy run. All code/fixtures uncompiled and unrun here. Test single/multi owner actual boot migration, genuine old checkpoint/backup compatibility, all interrupted write boundaries (real process kills), corrupted intent/marker/page, immutable original history, exact new proof matches and old global mismatch rejection, ordinary inventory and region edits, native recovery barriers and collision. Fixture simulates partial disk state, not actual process termination or live actor recovery. Review Windows atomic rename semantics and GDScript compile issues. Preserve old saves; never remove sidecars or manually change topology identity.

## Next — atomic live worker refresh
Preflight old and proposed topology, protected owned/apron regions and resident sections/actors/edits. Discard obsolete generation epoch, invalidate changed generated-only sections and mesh dependencies, update live/private source and worker snapshot without replacing unaffected colliders or saved pages. Bind committed mine journal cycle to current stream only after successful durable renewal, preserve restart safety, re-enable normal motion and publication. Add actual runtime tests with independently admitted owner actor, renewal commit and forced interruption; finish scoped owner addition and candidate cave population/water acceptance separately. Codex may optimise or restructure all provisional code against actual engine evidence.
