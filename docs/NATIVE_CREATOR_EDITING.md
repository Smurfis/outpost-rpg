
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
