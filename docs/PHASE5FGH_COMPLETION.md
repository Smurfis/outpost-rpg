# Phase 5F–H — water, cave presentation and acceptance

Base: 71a3607b (Phase 5E). This branch consolidates the remaining Phase 5 implementation work without replacing the original island/ocean/settlement, adding a separate fluid-save format, or promoting protected branches. Codex must review and improve the code against the actual engine and native extension; the preserved commits and fixtures are an implementation trail, not a mandate to retain provisional designs.

## 5F — Water connectivity
- be0b6f61: optional bounded ocean-connected fill through submerged passages (including rising connected chambers) rather than the legacy downward/horizontal four-cell flow. Publish only complete results.
- e199048e1: live water calculation tied to current synchronized section revision receipts, invalidate on relevant publication/edit/window change; prevent stale water visuals and uncertain dry resume/navigation.
- 978563e1: experimental shallow mainland dry-side reseal via existing build transaction, real reach, supported occupancy, inventory and actor/collider checks. No underwater player construction or new deep wet allowance.
- e3e2ac47, 379b3310: bounded sealed-dry proof; unknown or out-of-window connected air cannot count as a dry floor. Clear stale remembered underwater checkpoint upon invalidation.
- f06de377: preserve original -2.82 sea plane, top cell 0.18 and existing ocean material. No new water IDs or persistent fluid overlays.
- 1c842fb8: pure water fixture checks legacy flow, connected U-shaped passage, reseal/drain/reopen, unknown boundary and unchanged sea plane.

Experimental flag OUTPOST_CONNECTED_WATER=1. Default legacy flow remains. Derived water is local, not infinite hydrostatic simulation; radius 7, depth 12, bounded work of 180 queued cells per tick, existing section cap. Connected mode has no artificial directional current. Unknown unready air is sealed for fill, but cannot certify a dry chamber. Existing island ocean renderer/swimming remains untouched; transfer of original island cave water is still blocked by Phase 5B ownership and native population parity. Existing shallow edits may open a breach; new experimental placement can reseal a shallow wet target from a physically reachable dry position. The 5C deeper allowance stays dry-only. Confirm the legacy shallow mining guard permits the intended actual breach; no claim of unrestricted excavation.

## 5G — Terrain presentation
- 496a23a3/a75a9871 (see exact git log): shared bidirectional step clearance for connected room, select nearest occupied stratum for single-band cave shader and guard generated rim geometry.
- 4e7a9de2: mainland cave aperture tied to synchronized section revisions and active owner; OUTPOST_PHYSICAL_CITY_VIEW=1 disables legacy capped city substitution for full physical mask comparison. Default city view remains unchanged.
- ea98fd09: reject stale mainland picks and avoid legacy projected cave fallback in physical caves.
- fa4fcea7: stacked-floor and signed vertical seam regression fixture.
- 011fce5f: restored map records native visited floors only when current permanent physical readiness is present; original legacy cave discovery and diorama retained.

No new lighting art, geometry redesign, minimap redesign or shader performance claims. Existing atlas, water shader, camera angle, original ocean art, shadow settings and HUD preserved. Earlier mountain/LOD diagnostics remain in ancestry. Review full physical city view shadow pass, cave cutaway/lighting, native atlas caps, logical map projection during rebase, map floor layers and distance-LOD seam on real renderers. Legacy capped city visual and CPU picking parity remains a separate acceptance concern.

## 5H — Acceptance and consolidation
c5a03a8b adds tools/run_phase5_acceptance.ps1. From the repository with imported assets and the exact native extension:
```powershell
powershell -ExecutionPolicy Bypass -File .\tools\run_phase5_acceptance.ps1 -Godot "D:\path\to\Godot_console.exe" -Live -FullCity -CrashPairs
```
Default runs policy and synthetic/native candidate tests. -Live enables the actual RPG fixtures, -FullCity adds full descent/reload/return, -CrashPairs enables deliberately killed break/place pairs and verification. Separate temporary APPDATA/LOCALAPPDATA/XDG directories, logs and JSON results; do not use a real player save. Start with default, resolve first failure before full matrix. Runner does not compile/import assets or impose a process timeout; use a console binary, monitor first run and add watchdog if needed. No execution in this environment (Godot and PowerShell absent). All new and prior unaccepted implementation fixtures require compile and actual runtime verification.

### Release gates
- Phase 4A and 4B exact-head Windows acceptance, original HUD/click/tap/build controls, actual origin rebase/rollback/save recovery.
- 5A/5B original native island cave atlas, collision, durable owner acquisition with mine-cycle-safe topology binding and saved edits, props and renewal. **Still blocked.** Do not turn off mine renewal or relax ownership guards. No durable cave promotion in this branch.
- 5C/5D real dig from dry surface to tunnel, PC/mobile break/place, support and tool wear, actor traversal, automatic detour, blocked/unloaded route recovery, signed seam, process-kill/restart.
- 5E exterior approach and full original city route, actual large actors and accessible buildings, population retention and reload.
- 5F live physical coastal breach and reseal from dry ledge, swimming/buoyancy/drowning/shore exit, section unload during flood, source re-admission, edit rollback, save while flood invalidated, restart derives water from committed terrain only. Pure flood fixture is not live proof. Island coastal legacy regression required.
- 5G GL Compatibility and Vulkan Mobile visual capture of original surface, camera orbit and cave room at each stratum, atlas/shadows/LOD, pick/collision alignment and original diorama; Android controls and performance acceptance.
- Record exact HEAD, engine/native build, target device, logs and actual FPS/frametime results; compare against existing 60 standard / 144 low target. Do not claim targets or acceptance passed. Reconcile failed fixtures, preserve verified original behavior, then integrate with release only after explicit acceptance.

### CODEX REVIEW
Connected mode intentionally clears invalidated results and may temporarily lose buoyancy while a local section changes; test and consider revision-bound retention of an old proven wet component where safe. Avoid promoting uncertain dry areas. Current dry proof cache tied to receipt; profile bounded query cost, water mesh rebuilds and repeated readiness checks. Full physical city view may cost more than the original capped representation; optimise only after measured visual parity. Check GDScript warnings-as-errors, exact fixture API compatibility, native collision tag and prior 5A–E generated code; do not skip compile failures. Phase 5 implementation lane ends here; release/runtime acceptance remains open. No protected release branches modified.
