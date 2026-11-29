# Goblin faction asset integration — Codex handover

Status: implementation requested for next prototype; asset files and runtime behavior are NOT yet integrated or tested. Base: feature/world-engine-consolidation. Do not merge into Alpha, beta, main/stable or alter release channels. Preserve Codex's local-only village/NPC changes; inspect and integrate them deliberately if available. Remote consolidation already includes terrain-aware city lab and skeletal city history; infinite-world-generation has one divergent commit to review, not automatically merge.

## Asset manifest and proposed gameplay roles

Original creator: @yair, Blockbench Workshop. Verify the license and download availability independently for each exact listing before use; retain original license/copyright/attribution notices and source metadata. CC BY 4.0 was previously identified for the king and grunt; do not assume it applies to all other models. Do not import unverified or unauthorized assets. Use normal authorized download mechanisms, no bypassing login/payment. Keep unmodified sources and derived files traceable; record SHA-256 and changes.

| Model | Source | Proposed role |
|---|---|---|
| Bigbelly Goblin King | https://blockbenchworkshop.com/model/yair/bigbelly-goblin-king | Throne-room commander and ranged boss |
| Rustshiv Goblin Grunt | https://blockbenchworkshop.com/model/yair/rustshiv-goblin-grunt | Basic melee infantry |
| Fusepot Goblin Bomber | https://blockbenchworkshop.com/model/yair/fusepot-goblin-bomber | Telegraph explosive area attack |
| Bonerattle Goblin Shaman | https://blockbenchworkshop.com/model/yair/bonerattle-goblin-shaman | Ranged caster, heal/support |
| Snarlfang Wolf Rider | https://blockbenchworkshop.com/model/yair/snarlfang-wolf-rider | Mounted patrol and charge |
| Drumthump Goblin Drummer | https://blockbenchworkshop.com/model/yair/drumthump-goblin-drummer | Rally, buffs and alarms |
| Twigbow Goblin Archer | https://blockbenchworkshop.com/model/yair/twigbow-goblin-archer | Ranged infantry |
| Goblin Scout | https://blockbenchworkshop.com/model/yair/goblin-scout | Recon and patrol |

Optional matching assets (separate scope, verify first): Ironwall Hobgoblin (royal guard), Cogpack Goblin Tinker (engineer). Do not block core eight on optional models.

## Implementation order

1. Inspect existing Blockbench model importer, enemy definitions/scenes, animation system, city prefabs, spawn placement, local village work, credits and existing licenses. Reuse established systems. Check git status and branch ancestry before changes; do not destroy or overwrite local work.
2. Acquire authorized sources. Preserve metadata; import via existing pipeline or extend it with regression tests. Check rig hierarchy, pivots, coordinate handedness, scaling, texture filtering (nearest), material consistency, animation duration/loop flags, bounds, held props and hitboxes. Export optimized Godot-ready scenes; avoid per-frame mesh rebuilds. Never redistribute raw sources if the actual license prohibits that. Add accurate third-party notices and an accessible in-game Credits section with author, title, source and license links, supplied notices and modification statements. Do not present third-party assets as studio originals.
3. Register data-driven goblin archetypes and visual adapters with fallback to current models when missing. Normalize actual animation names after inspection, not assumed names. Wire attack/release and command events exactly once; hurt must not duplicate attacks or interrupt death. The king listing shows Idle, Walk, Run, Attack, Command, Hurt, Death; use the actual imported clips. Prefer the authored death animation, release rewards once, then optional existing crumble. Validate facing, movement, pick/collision and animation transitions.
4. Build a small playable faction showcase using real combat/AI where available. Grunt melee, archer projectile, scout alert, bomber telegraph with escape time, shaman support, drummer bounded aura, wolf rider charge with windup. Reuse shared combat authority; no unbounded spawned entities. Boss: palace arena, wand projectile, bounded guard call with cooldown, clear three-phase progression (100–70%, 70–35%, below 35%; tune after playtest), reset behavior and exactly-once rewards. Use existing boss/target HUD when available; avoid overlapping distant overhead labels. Keep item rarity separate from boss challenge.
5. Hook into the WFC city by semantic building and path markers, not arbitrary coordinates. Barracks/grunts, towers/archers, entrances/scouts, temples/shamans, workshops/bombers, plazas/drummers, patrol routes/riders, palace/king. Reserve throne chamber, paths and exit clearance before solving. Seed stable site/entity IDs, deterministic spawn choice and streaming ownership; avoid duplicate NPCs and patrols across unload/reload. Do not silently assume the unverified newer village NPC code exists; implement against actual interfaces. Keep changes behind a development flag or isolated preview if the active expansion renderer/nav integration is not ready.
6. Test import, animation clips, spawn determinism, AI and boss phase transition, reward idempotence, collision, navigation, stream-out/in, old saves, missing asset fallback, and graphical PC capture. Benchmark draw calls, skeletal animation, memory and active actor budget using actual Android-compatible renderer; cull/distance-throttle actors and share materials where valid. Do not claim Android device verification without it. Commit incremental tested changes only to feature branch; report unresolved download/license/import blockers and exact commit IDs.

## Definition of done for next prototype

Eight actual licensed models imported and visible (or explicitly report any unavailable), functioning animation and combat roles, at least one city patrol and a playable king encounter with bounded reinforcements, attribution accessible in game and bundled, visual capture plus regression results, no release branch modification. Prioritize a working PC prototype over speculative full multiplayer, new terrain or broad AI rewrites. If source downloads require user action, document exact missing files and keep existing game functional.
