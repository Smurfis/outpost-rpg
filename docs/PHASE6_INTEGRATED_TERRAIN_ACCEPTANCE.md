# Phase 6 — integrated terrain acceptance and regression repairs

Base d48bf563, durable cave preview. Branch fix/phase6-integrated-terrain-acceptance.

## Source review fixes
- e63df596: correct invalid indentation in restored game boot. Shared boot policy requires multi-owner streaming for every multi-area record and separately requires the debug cave permit for cave receipts. Existing single owner behavior remains. Prepared real-slot recovery fixture has a blocked lane for actual flag-off multi-owner boot. Existing disk policy fixture tests the two independent gates and preserves original environment values.
- Surface extension now recognizes a prior persisted cave area for actor safety; new surface proposals still reject natural caves. No default feature flags or release changes.

## Run locally on exact HEAD
Use the previously pinned Godot 4.7.2 with actual Voxel Tools native library. On Windows, from repo, run:
```powershell
pwsh -File tools/run_phase5_acceptance.ps1 -Godot "PATH_TO_GODOT_CONSOLE" -Live -CrashPairs
```
Follow with -Desktop and -FullCity separately. Do not test on a real save; all runner slots isolated. For actual previously committed recovery-v2 multi-owner slot, run `--headless --path . --script res://tests/outpost_column_recovery_live.gd -- blocked` then normal multi-owner or cave lane as applicable, restoring debug permit only on disposable user data. The blocked lane deliberately produces the game's expected invalid-checkpoint error and must emit LIVE MULTI OWNER BLOCKED PASS.

## Still outstanding
No local Godot or PowerShell runtime available in this session. No actual compile, physics, desktop or Android result yet. Preserve phase4 construction, legacy island ocean, mine renewal, original population, exact checkpoint chain and original RPG identity. Source-only checks do not constitute acceptance. Codex may fix and optimize. Run the complete exact-head suite and repair failures before any production promotion. Wet cave and submerged editing remain excluded. Verify real dry-cave acquisition, process-kill boundaries, population and coastal parity.

## First actual Linux acceptance — 03b2c0f3
Run 48587448046, job 149297768612, artifact 16425026442. Pinned Godot 4.7.2 import passed; actual native collision accepted=2 rejected=0 unavailable=false; native origin shift/edit, async frame, automatic origin and far logical stream markers passed. Seven focused tests passed (5c policy, 5d navigation, 5e access, 5f water, 5g stratum, 6a physical reach, 6 regional topology). Both single/multi durable migration fixtures failed at durable scope migration. Runner stopped before later fixtures. Source repair candidate normalizes only JSON envelope version and checks exact string fields/count rather than comparing parsed numeric types as dictionary identity; adds focused malformed envelope checks, failure stage diagnostics and canonical receipt digest assertions. CI now prints failure logs and collects all independent policy failures in separate slots before rejecting the suite. Root cause remains provisional until rerun; do not mark migration accepted. Original failing run preserved.

## Second actual Linux acceptance — d50de2d4
Run 48588746772, job 149302424112, artifact 16425723814. Native collision and import still passed; 10/15 independent policy fixtures passed. Durable scoped migration (both slots, appended receipt recovery and lost-marker checks) passed; cave population and island water passed. Remaining failures: 6-live-topology-refresh (fixture restored conflict using base_at_xyz, which includes edits), 6-native-cave-policy and 5b-owner-candidate (negative constant shift parse at candidate line 55), 6d-render-diagnostics (negative constant shift parse at continental world line 1876), 5a-cave (headless shader default parameter not explicitly initialized). Repair candidate uses shared signed section_coord at both compile failures, explicit isolated native-room defaults, generated_at for fixture cleanup, includes ceiling changes in fixture report, and adds per-script --check-only preflight before running acceptance. No acceptance claim until the next exact-source run passes. No source topology, ownership guards, existing saves or release defaults altered.

## Third actual Linux acceptance — d8720974 (PASS)
Run 48591937801, job 149313968011, artifact 16426083607. All 15 independent fixtures completed successfully (zero failures, zero timeouts). Native collision accepted=2, rejected=0, unavailable=false; origin shift/edit, async origin frame, automatic origin motion and far logical stream all passed. The scoped disk migration, dry cave policy, off-tree candidate/native floor, shader and live topology worker fixtures are now verified in Linux CI. Preserve this commit as the accepted focused baseline. Runtime overlay was limited to the native addon, not clean Windows acceptance. No actual RPG scene traversal or process-kill pairs ran here.

## Next gate — live RPG and forced termination
Branch pushes now run the existing Live + CrashPairs lanes after independent policy success. Manual workflow dispatch remains selectable. Independent live groups collect their own errors (HUD, nav, stations, entrance, population, combined preview and crash pairs); prerequisite failure stops that group. All failure groups still fail the job and preserve logs. Crash fixture uses a dry synthetic room only for starting occupancy; actual building transaction, native collision, inventory, drops, tool wear and real kill/restart are exercised. No production activation, no real player save, no graphical/Android acceptance. Actual durable island cave acquisition and restart, full city route and desktop/mobile acceptance remain separate gates.
