
# Native Editing commands (local PC GM)

Launch native City/RPG/Outpost with `tools/play-voxel.ps1 -World City -GM` (or `OUTPOST_GM_MODE=1`). Aim at a loaded voxel, press Enter, and type a command. Shift while hovering shows its stable namespace and numeric ID; Shift still guards edges. Native GM speed 1–10x (session only, 1x default). Movement checks streamed/edge samples along the path; physics remains authoritative, and portal channel uses normal speed. Legacy GM console still has its prior speed cap.

## Editing
- `.edit pos1` / `.pos1`: blue targeted corner.
- `.edit pos2` / `.pos2`: red targeted corner. Interior is pale transparent blue.
- `.edit info`, `.edit clear` (or `.sel info`, `.sel clear`): selection info and reset.
- `.edit fill outpost:stone`: fill; `.edit fill air` clears.
- `.edit fill 70%stone,30%dirt`: weighted per-cell deterministic probability, not exact counts. Explicit percentages must total 100; comma-only lists are equal weights.
- `.edit walls wood`: vertical perimeter only; no floor/ceiling.
- `.edit replace dirt,grass 60%stone,40%wood`: match either source, then sample target pattern.
- `.edit undo`: reverse last submitted successful session batch, only if every expected after-value is unchanged.
- `.edit help`: category help. Short .fill/.walls/.replace/.undo aliases also work.

Stable names match existing model IDs, including directional ramps. Namespace outpost: optional; numeric IDs accepted. No material IDs reordered. GM batches use one durable intent, 128 cells/13 per axis, current edit reach, loaded chunks only, protected regions (including the authored Goblin City and approach), water, body/support, prop/nearby enemy guards. No inventory debit, XP or drops. Crash recovery replays only expected before/after states and fails closed on conflict. Old versions cannot replay new creator records; keep a backup and do not downgrade the same save after using Editing. Session undo is not a persisted multi-level history. No mobile GM console or protection bypass. Existing placement ghost is blue with transparent shape-matched fill, red when invalid. Selection is three mesh groups, not per-voxel instances. Actual live edit, rendering and high-speed traversal verification still required. Jump/build toggle and hold-to-bridge redesign remain separate.


## Admin inspection (desktop GM)
- `.fly on` / `.fly off` (or `.fly` toggle): move without gravity but collide with physical terrain and props. Turning off lands only at a loaded, clear floor within 12 blocks.
- `.noclip on` / `.noclip off` (or `.noclip` toggle): move through loaded voxel terrain. Disabling noclip restores collision only in clear space and retains flight.
- `.admin land`: safe local landing. `.admin return`: stream and return to the grounded start of travel; `.admin cancel`: cancel the return. If the anchor has become unsafe or cannot stream, remain in travel mode rather than teleport into an obstruction.
- WASD camera-relative, Space ascend, Ctrl descend, .speed 1–10 applies to travel; sweep loaded region, cap vertical and horizontal world bounds. No flying outside loaded terrain, no fall-through on collision restore.
- M → GM Tools: collapsed movement panel, same authorized commands, 1/2/5/10x presets, mode/status, land and return. Non-GM maps do not create the panel. Close map to move. Existing desktop launch -GM only; no mobile control or production cheat permission added.
- Travel does not award XP, reveal exploration tiles, start edits or participate in combat; physical simulation and progression resume on safe landing. Save/reopen uses durable grounded anchor, not a position inside rock or airborne. Mode and multiplier remain session-only. Existing map/city cutaway rules unchanged.
- Real native fixture verifies map activation, flight collision, noclip crossing, unsafe disable refusal, damage suppression, grounded checkpoint and return. High-speed long-distance traversal and actual graphical UI still require playtesting.


### Mobile admin test controls
- Local desktop `-GM -Touch` can test mobile controls; actual Android authorization requires the explicitly diagnostic export feature `voxel_admin_test`, never the ordinary Android package. No server permissions implied.
- GM Tools shortcut opens the expanded map and its scrollable admin panel. Flight replaces gameplay touch actions with held UP/DOWN and the same multi-touch joystick. Closing menu or changing mode resets held fingers. Gameplay controls return on landing. Native fixture can run with `--native-gm --native-touch`.


### Ordinary native building controls
- Mobile BUILD switches into construction; tap an exposed face for a single adjacent placement. BREAK returns to destruction, aim then hold HIT to mine/attack with existing durability. MAT opens a five-material radial menu; existing FORM/TURN select shape/orientation. PC RMB enters build/places, LMB enters break/mines, Tab opens materials. Jump in build mode requests the original swept physical pillar rise, only commits after the capsule has cleared the voxel, waits for the new collision; unavailable pillars fall back to ordinary jump. No face tap auto-hops.
- Hold BUILD + joystick or RMB + movement to extend horizontally from the current supporting cube. Direction is camera-relative and cardinal; never automatically climbs. Only full non-falling cubes support assisted bridging, no ramp/sand. Existing save, protection, wet-cell and inventory rules apply. Edge admission checks published collision before crossing, including a pending cell after release. A player can manually alternate jump and horizontal steps for stairs. No auto staircase. Existing touch aim/mining, camera, and shape controls retained.
- Radial wheel and mobile GM controls require graphical/device verification. Normal desktop/Android player sessions do not get GM permissions; only special diagnostic export may enable admin menu.

The focused native fixture also exercises a real jump pillar (no write before rise), then a one-block level bridge and physical traversal. Assisted bridging snaps movement itself to the cardinal target axis while held and temporarily limits movement to ordinary speed even if the GM multiplier is higher. Pending collision continues to guard the edge until publication or retreat.
