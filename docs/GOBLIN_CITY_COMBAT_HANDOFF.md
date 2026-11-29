# Physical Goblin city combat adapter — integration status

Base: feature/goblin-city-population at a002718. Inspected integration owner head f6e02490202ea686edc91fd85afd229caa85be9a and existing player/enemy contracts. Mainland focused CI is reported passing through d506ac4, including bounded cross-section edit tests; broad updater/changelog regression and graphical/Android gates remain open.

## Implemented on this dedicated branch, unverified runtime

- goblin_city_combat_actor.gd: real CharacterBody3D/capsule, model selection, existing RPG-compatible alive/hp/max_hp/receive_damage/take_hit contracts, local LOS ray and limited aggro/leash, basic attack windup, ranged release, idle/walk/attack/death, optional Drummer component. No new player damage formula, no reward grants from actor itself. Provisional balance/release timing. Bomber uses temporary melee; Scout lacks authored death and uses short removal delay. Wolf Rider, King and Cyclops are deferred. Navigation is delegated to owner; no private route solver, and one-block steps still need shared step callback integration. Model fitting, actual clip timing, attack feedback, status effects and full transitions remain unverified.
- goblin_city_projectile.gd: visible arrow or magic orb, swept ray collision, bounded lifetime, single call to the existing hero.take_hit method on contact. Requires segment readiness callback; cancels at unavailable terrain, wall, or invalid target/source. Uses layer 1 (current hero and terrain contract); no friendly fire, no homing, no terrain edits. Release currently uses a provisional chest-height origin rather than authored weapon locator. No assumption that the boar enemy script implements projectile behavior. If another approved existing projectile service is found, replace the isolated transport with it rather than maintain duplicate projectile engines.
- goblin_city_combat_population.gd: bounded max 12 active actors and 24 in-flight projectiles per controller, one new spawn per 0.2 s, 24/32-unit spawn/retire hysteresis, stable semantic marker ids, no independent terrain ownership. Hooks handle registration, admission, path search, readiness, state restoration, retirement, defeated identity and durable reward ownership. HP restore is at marker home, not persistent exact route/position; owner must scope identities by world/profile/site. No live save writes or actual game rewards yet.
- tests/goblin_city_combat.gd: flat-floor actual physics fixture with imported models, local registration/readiness stubs, duplicate marker/non-goblin gating, melee, live Area3D healing, arrow wall obstruction, magic hit once, defeat and unregister checks. This is NOT a mainland stream or full RPG test. Existing model/import/aura/preview tests remain required.

## Critical physical mainland blocker and exact owner contract

Current outpost_continental_world.gd admit_motion collects player footprint and calls stream.set_actor_sections(held) with the player's sections only. NPC calls to voxel_actor_safety.try_motion independently also replace the retention set. They cannot be used in parallel without coordinating the player reservation. The integration owner must provide a unified retention coordinator for player, NPCs, pending moves and teleports and a safe actor removal lifecycle. Do not run two independent set_actor_sections callers, release player sections or spawn on distant visual LOD. Do not wire this controller into game.gd until the owner can supply the following hooks and a published terrain-aware settlement plan.

- register(body,radius,height): include body in shared physical owner; body starts disabled, hidden and not targetable.
- unregister(body): release only that actor's registration, retaining all other actors' coverage.
- spawn_ready(world_feet): require actual published floor, headroom/capsule clearance, no occupancy conflict and physics-ready coverage. Must not sample only visual LOD or raw procedural column heights.
- admit(body,horizontal_motion): reserve union of player and NPC swept physical footprints, require physics-ready terrain/support and reject unavailable movement; do not call the current player-only admit_motion from NPCs. Provide shared one-voxel step support before using sloped routes.
- route(body,world_goal): bounded safe path in actual physical occupancy, returns world-space foot-cell Vector3i sequence. No path through unloaded terrain. Never use the old standalone city fixture for live mainland placement.
- segment_ready(from,to): check every covered section against synchronized physical publication (including collision). Do not reserve distant terrain for projectile travel. Cancel at missing coverage.
- restore_state(id), retire_state(id,state), is_defeated(id), death(id): world/profile/site-scoped persistence, no repeated rewards across unload/reload, owner validates and commits state. Death callback must immediately mark defeated; handle reward idempotence and real RPG loot/XP through owner, not boar defaults.
- shutdown(): call before unloading a site, teleporting across regions or disabling its world; unregister every actor before destroying shared stream. Owner must enforce an overall active population cap across multiple sites.

The controller expects an identity-space world origin and is added to the live scene tree after settlement publication; configure with actual semantic marker list and world origin. Only configure Goblin settlements. Do not run legacy placeholder population simultaneously for the same IDs. Keep actor animations under combat control; do not attach the old idle/walk cosmetic adapter on top. Offscreen animation optimization for combat remains open; attack timing must not depend on cosmetic playback.

## Test command

After editor import, with isolated user data, run:
```
godot --headless --path . --script res://tests/goblin_city_combat.gd
godot --headless --path . --script res://tests/goblin_healing_aura.gd
godot --headless --path . --script res://tests/goblin_city_visual.gd
godot --headless --path . --script res://tests/goblin_city_population_preview.gd
godot --headless --path . --script res://tests/goblin_model_import.gd
godot --headless --path . --script res://tests/blockbench_import_pipeline.gd
```
Inspect logs, not just exit code. Actual player attack/UI feedback, graphical mixed combat, city navigation/steps and shared retention, persistent death/reward, unload, multi-site actor budget and Android still require tests. Drummer aura inherited from 29789d5 uses a flat indicator, same-frame suppression only; staggered aura stacking, visible pulse and terrain alignment remain open. Cyclops/bomb terrain destruction is not safe through current persistent-only request_edits API: it excludes occupied sections and lacks temporary overlay semantics. Do not use it as a shortcut.

No Godot executable is available in this chat container; no runtime or graphical tests have been executed here. This branch is not a playable mainland integration build. No edits to shared game/player/terrain/streamer/publication scripts, other agents' branches or release branches. Owner should integrate reviewed code after unified retention and actual terrain-aware settlement publication are ready.
