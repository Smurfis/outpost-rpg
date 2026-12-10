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
