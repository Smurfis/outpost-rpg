# Phase 6A — integrated desktop acceptance preparation

Base: 6614fe5c (combined Phase 5). This is the start of roadmap Phase 6, not a release or terrain expansion. Previous independent and accepted checkpoints remain unchanged.

## Implementation
- a241ecf9 / 3031d11f: extracted the existing conservative actor/support clearance into a shared static check, used by both temporary Cyclops impacts and permanent player mining. The optional encounter controller no longer decides whether building/mining works. Non-finite actor coordinates fail closed; no clearance margins relaxed.
- c759a227 / d016e419 / d2685b6d: native cave interaction approach planning and actual game.target_in_range share a physical sightline rule. The target's own collider or a child/pick owner may terminate the ray; other solid terrain/props and visual cut edges cannot authorize interaction. Original non-native/legacy paths unchanged. Existing enemy melee check remains.
- 25823eec: real physics fixture checks own target collider, unrelated body, rock obstruction, deceptive terrain metadata and removal.
- 81e0dbfc / 9e3d160c: existing combined Phase 5 runner now validates explicit success markers, fixes false failure on the 5B zero-failure summary, rejects parser/runtime errors, distinguishes intentional injected kills from timeouts, and records SHA, engine executable hash/version, per-test timing, logs, isolated save slots and end-of-run tracked cleanliness. Includes Phase 6A reach fixture. e2574f09 exercises real excavation with optional encounters disabled.

## Run order
Use a clean exact HEAD and the installed matching Godot console binary/native extension; import project assets first. From repository:
```powershell
powershell -ExecutionPolicy Bypass -File .\tools\run_phase5_acceptance.ps1 -Godot "D:\path\to\Godot_console.exe"
```
Resolve the first failure, commit, and rerun at the new exact head. Add -Live, then -FullCity and -CrashPairs as appropriate. Default timeout 900 seconds; full descent/return at least 3600 seconds. -AllowDirty is diagnostic-only; manifest will not classify that as exact-head evidence. Preserve temp directories and logs. Manifest exactHeadEvidence only establishes clean tracked HEAD identity, not successful runtime acceptance or extension binary identity. Record native extension hash separately. Existing Phase4A/4B original live ownership/input/crash fixtures, GL/Vulkan graphical comparison and physical Android acceptance remain required. No code has been compiled/executed in this environment. No Godot or PowerShell installed; no push workflow run existed for base 6614fe5c. A fixture creation is not a pass.

## CODEX REVIEW
Test actual cave resources, stations and enemies at reachable and obstructed positions, melee visibility, same-cell/stacked floor cases, target moving while path blocked, and legacy/dungeon interaction regression. Shared sightline uses a single conservative body ray on layer 1; test object-specific collision heights and other layers, and improve without permitting through-wall actions. Test actors with and without encounter controller, and maintain exact inventory/drop/tool accounting. Runner uses controlled argument quoting and process watchdog; validate on Windows PowerShell with installed console binary. Earlier Phase 5 code and fixtures still require API/compile review. 5B original cave durable ownership is still blocked by mine-cycle binding, native population and water acceptance; do not bypass this to make tests green.

Next Phase 6B: reconcile original restoration HUD, wallet, XP values, circular portrait, diorama and PC/mobile control behavior against accepted playtest; compare UI/performance branches selectively, not wholesale merges. Continue integration in separate descendants, preserve protected release branches. Actual PC, renderer and Android device evidence remain release gates.
