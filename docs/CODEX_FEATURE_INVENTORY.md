## Phase 4B — guarded regional relocation candidate (5 December 2026)

Active relocation lane: feature/phase4b-guarded-regional-relocation, based on live ownership 774920d5. Read [PHASE4B_GUARDED_REGIONAL_RELOCATION.md](PHASE4B_GUARDED_REGIONAL_RELOCATION.md).

Implemented compatible-frame source retention during guarded arrivals, synchronized origin rebase, source+destination reservation transfer, original archipelago source population retention, exact destination population requirements, verified Outpost staging for incompatible owned-island departures, and timeout rollback. Added pure policy and extended live adventure fixtures. No intermediate arrival checkpoint; 32-section cap unchanged. Only opt-in column recovery path uses the new coordinator. Incompatible far-mainland departures still use the existing frozen-hero route; fully general two-frame publication remains unimplemented.

Uncompiled/unrun. CODEX REVIEW: verify actual source/target collision, safe staging, rollback, ownership, frame and actor synchronization, far round-trip and prior Phase 4A/4B/visual/Android acceptance. Preserve original RPG and procedural world. Next independent development: gardening bench, soil/path 0.9-height mechanics and procedural plants/saplings; keep those features separate from unverified multi-owner activation.

## Phase 4B — live ownership integration candidate (5 December 2026)

Active integration lane: feature/phase4b-live-ownership-integration, based on bounded seam residency 638eae57. Read [PHASE4B_LIVE_OWNERSHIP_INTEGRATION.md](PHASE4B_LIVE_OWNERSHIP_INTEGRATION.md).

Implemented public checkpoint routing for additional ownership, opt-in synchronized native column startup, RPG player/NPC movement reservations, original island population gate, native construction halo checks, explicit additional adjacent owner preparation/commit and restart workflow. Added public checkpoint and live restored-adventure regression fixtures. Default world and old single-owner recovery remain intact by design; new activation requires development flags. The additional-owner catalogue activates on restart, not seamlessly in the same session. Cross-origin teleport is provisionally refused when experimental column pins remain. Existing 32-section budget unchanged.

All new code uncompiled/unrun. CODEX REVIEW: compile, validate actual candidate acquisition/retirement, shared collision, player/prop/population behavior, exact-commit crash recovery, visual and device acceptance. Do not describe this as verified live two-region traversal. No protected-branch changes or APK. Next: verify/integrate relocation and full live ownership acceptance; independent gardening work may proceed without replacing original world.

## Phase 4B — bounded neighbouring-region seam residency (5 December 2026)

Active streaming lane: feature/phase4b-bounded-seam-residency, based on visual recovery 846ab748. Read [PHASE4B_BOUNDED_SEAM_RESIDENCY.md](PHASE4B_BOUNDED_SEAM_RESIDENCY.md). Existing world generation, art, original RPG, save format, 32-section physical cap and earlier checkpoints remain unchanged.

Implemented complete per-column natural/saved-edit coverage, mandatory-first residency planner, shared physical collision walls with synchronized close/open transitions, and adapter to the existing real native stream/page cache/actor and edit pins. Two neighbouring owners can plan a local seam window without retaining both full 48x48 footprints. Added synthetic/shared-wall and real native-stream fixture (including edit eviction/reentry). All new code uncompiled/unrun. Native fixture uses isolated owner/actor callbacks, not actual live durable ownership. Next: integrate exclusive checkpoint writer and live ownership/legacy-retirement adapter, batch actor movement and population readiness, preserve staged-edit/jump transaction guards. Verify all preceding Phase 4A/4B/rendering acceptance gates before enabling production. See CODEX REVIEW notes; no release or APK.

## Restored-world rendering candidate — 5 December 2026

Active visual lane: fix/outpost-classic-voxel-lod-shadow-dec05, based on Phase 4B foundation 0849de70. Read [CLASSIC_MOUNTAIN_RENDER_RECOVERY.md](CLASSIC_MOUNTAIN_RENDER_RECOVERY.md). Owner authorized continuing integrations while preserving current Outpost identity and far travel. Do not replace terrain generation, original archipelago, RPG content or save format.

Stepped distant mainland LOD now wired into restored visual streamer; same source heights/palette, bounded async publication, seam exclusions, tree anchors and A/B baseline. Candidate desktop shadow bias and reversible GM sun/bias diagnostics supplement existing shadow/water toggles. Regression fixtures added. All new rendering code uncompiled/unrun. The reported moving-line cause remains unconfirmed. Profile orbit, mesh cost and temporary handoff gaps; preserve actual contact shadows and compare GL/Vulkan at original mountain/forest location before accepting. Phase 4A and Phase 4B checkpoints unchanged; no live multi-owner activation or release.

## Phase 4B — isolated regional ownership foundation (5 December 2026)

New development lane: feature/phase4b-regional-ownership-foundation, directly descended from 44a8ac70. Phase 4A verification remains on fix/phase4a-regression-recovery-dec05; do not conflate these lanes. Read [PHASE4B_REGIONAL_OWNERSHIP.md](PHASE4B_REGIONAL_OWNERSHIP.md) for implementation files, acceptance and CODEX REVIEW decisions.

Implemented in isolation: canonical monotonic multi-owner ledger, append-only durable v6 checkpoint transition and restart replay, matching-owner ordinary checkpoint adapter, budgeted independent recovery scheduler and two-sided native edit halo readiness. Two regression fixtures cover the contract and simulated filesystem interruption boundaries. All new scripts/fixtures uncompiled and unrun.

Outstanding: wire the single authoritative live checkpoint and owner exchange only after Phase 4A acceptance; actual multi-region native collision and barrier integration; resolve 32-section cap (two 18-section footprints already exceed it); real cross-region edit/travel/eviction/restart and process-kill tests. No live gameplay path or persistence semantics changed. No release, merger or APK.

## Successor development checkpoint — regression recovery

The audited inventory below is preserved verbatim from e5976c4b. The new development lane is fix/phase4a-regression-recovery-dec05, directly descended from 50a87786. Code/fixture changes through de8945a0 are uncompiled and unverified. See NEXT_SESSION_HANDOFF.md for the new acceptance gates. All original audit recovery refs remain untouched.

# Consolidation inventory — 5 December 2026

## Resume point

Use wip/phase4a-windows-acceptance-dec05 at 50a87786 for the latest fixture and wheel code. Its parent 76017689 fixes the HUD touch-release parse failure at d7811744. Before this documentation checkpoint, the construction head was 34 commits ahead and zero behind consolidation 2dd87dc9. The lineage already includes fa2f9866 (edit persistence), df4dd93e (controls) and a1ac84da (mining). Do not merge them individually. Keep neighbouring ownership, caves and water gated.

## Recovered evidence

Windows Godot 4.7.2, sequential processes and isolated APPDATA. Evidence is in D:/Projects/outpost-test-evidence/{phase4a-d781-run1,phase4a-checks,phase4a-crash-d781}. No tests were launched during the audit. Logs have no embedded Git/build fingerprint. Attribution below uses the actual checkout sequence; the final WIP snapshot has not been certified as one immutable build.

- At d7811744 the condition, target and mining unit scripts passed. Actual RPG startup failed parsing hud.gd:3522. The typed fix at 76017689 booted and transferred the area with seven retained members.
- With the fix, build_controls, build_jump (1.668-block rise), jump_place, jump_place_cancel, bridge_side, placed_mining, placed_tool_mining and a separate tool_wear_reload passed. Bridge assertion verifies the cells above and below stay air. Initial OpenGL and Vulkan Mobile desktop pointer runs passed on Radeon.
- The evolving working copy based on 76017689 produced 12/12 forced-termination/restart pairs: sand and stone_tool, place and break, staged/published/after. Each injection log has a termination marker; every corresponding independent verifier passed its voxel/material-total oracle. The stone verifier also checks tool condition. Replay using tools/test-construction-crash.ps1 from 50a87786 with the existing Godot console executable and a NEW evidence directory.
- Later WIP runs passed simulated touch hold/cancel and second-finger ownership (mobile-final), jump-two-finger, desktop jump-pointer, strengthened Vulkan capture and the Windows-message OpenGL fixture. Window messages exercise the OS input route; no physical mouse operator or Android device was verified. Stone took 145 physics ticks by hand and 72 with the pickaxe. Successful single-edit request-to-callback samples ranged from 257 to 387 ms; these are elapsed latencies, not FPS or component profiling.
- Keep failures visible: early touch-timing failed before the fixture switched to elapsed wall time. surface-gl failed after 25 mining ticks at crack stage 1, although windows-message passed later. classic-mainland stopped at tests/outpost_classic_restoration_test.gd:157 calling missing peer_hides_point, before the mainland edit assertion. Earlier screenshots were inspected; selection outline and shadow acceptance on the final capture series still require review.
- Next: instrument GL target loss, reconcile the obsolete/missing connected-room API with its intended contract, verify the exact WIP tree on Windows, inspect the final paired captures, then test on an Android device. Keep 100-use type-wide construction condition provisional. Gate multi-area ownership on acceptance. No release or APK.

## Other development lanes

Portal/dungeon/wallet (88a28135), gardening (2fd61333) and Goblin roles (24e2b15e) have scoped handoffs; underground Diorama (303ec3c4) is held. Performance WIP 5726b08d is separate from construction. Native terrain evaluation, lighting, renderer, physical city, world-engine and faction branches below are source candidates. Each needs parity with the restored RPG before integration. Release reference a1bd9ae remains on codexbackup-pointend-november. Historical notes below are superseded for construction progress.

## Local preservation

13 registered worktrees, 27 original local branch tips, zero commits reachable only from those tips after fetch. No stash entries. Two histories outside the local branch tips were recovered (mine renewal and the three-commit cinematic ident chain). Recovery refs below are unverified archival snapshots. Original dirty files and staging were retained.

| Worktree | Finding |
|---|---|
| root alpha | Five frame PNGs and project settings archived separately |
| alpha-combined | Interaction script relocations, renderer notes and settings archived |
| alpha-v1061 | Original 323-file staged tree preserved (303 additions, 20 modifications), including minimap, currency, navigation and tests |
| alpha-v1063-fixed, alpha-v1064-test, alpha-v1073-8b4-test | Distinct editor/config snapshots archived individually |
| consolidated-playtest | Native import marker archived; installed Voxel Tools and local evidence retained on disk |
| pre-voxel-rpg | Two modified sources and new crash runner on 50a87786; unrelated status-output file left alone |
| alpha-v1073-8b3-test, goblin-faction, promote-alpha-stable, title-fix, world-engine-consolidation | No tracked diffs; local import metadata, extracted art, logs, saves or captures retained as applicable |

Four loose historical controls-session scripts/notes archived together. Generated imports, shader caches, saves, extracted third-party textures, downloaded runtimes and stray terminal output were excluded from uploads. No other worktree was switched or cleaned.

## Branch index

Fetched remote feature/integration/planning and recovery refs below. Each row gives the checkpoint and its commit description. Except where evidence is identified above or in the historical inventory, verification is unknown in this audit; review the branch-specific tests and dependencies before integration.
- docs/ingame-ui-visual-polish-brief @ ca5f68dc — docs(ui): restore markdown code formatting and asset paths
- docs/v1074-consolidation-handoff @ 29fab444 — Record block-aligned foliage reveal and preserve supporting canopy visibility
- feature/alpha-1016-circular-hud-and-action-cluster @ b4af519c — test(alpha): assert circular HP, transparent unboxed HUD, full-bleed XP and separated right-arc touch targets
- feature/alpha-ability-menu-medallions-20261110 @ c952656b — Update top menu visual regression for approved gold circular medallion
- feature/alpha-affix-rarity-name-colours @ f76f94fb — Test distinct Brutal/Titanic name colours plus canonical rarity tints and live changes
- feature/alpha-albion-inventory-window @ e6805b90 — Update legacy gameplay smoke to inspect new 3D inventory avatar
- feature/alpha-approved-circular-android-icon-20261110 @ c2263e73 — Alpha: use approved circular pixel-art launcher badge on Android
- feature/alpha-baked-title-background-repair @ 73002f2d — build(alpha): remove baked backdrop voids and verify installer permission actually packaged in APK
- feature/alpha-blockbench-model-import-pipeline-20261111 @ 25c378e7 — fix(alpha): relocate blocked camp supply chests instead of silently removing them
- feature/alpha-build-channel-switcher @ eb4cb78e — docs(alpha): specify safe side-by-side Stable and Alpha APK testing
- feature/alpha-character-crafting-inventory-polish @ c4bb708b — test(alpha): restore bottom XP with radial level jewel and enforce actual player portrait, inventory filtering and craft stages
- feature/alpha-coastline-shallow-pixel-water @ aee3ed4a — Check coast-aware water vertex data and preserve Android opacity
- feature/alpha-compact-combat-arc-20261110 @ a0f2a529 — Test equally spaced, Interact-centred Android combat arc
- feature/alpha-crafting-station-tap-autowalk-hud-tidy @ b2a72565 — test(alpha): accept user-requested menu position beside minimap, not obsolete footer
- feature/alpha-cubeworld-voxel-style @ a72f6dff — Use the same deterministic foliage colours for real-tree minimap markers
- feature/alpha-default-settlement @ d4d5102f — Document large-world macro-region implementation, old-world compatibility and remaining infinite-streaming constraints
- feature/alpha-diablo-enemy-target-healthbar @ 012025ff — Fix empty-radar HUD assertion to account for other nearby wildlife
- feature/alpha-dungeon-interactions-affixes-minimap-20261111 @ d3bb98a2 — ci(alpha): preflight existing dungeon archetypes, collider seams and circular world minimap before legacy suite
- feature/alpha-enemy-target-portrait-20261110 @ 399aa023 — Enemy portrait: wire live target and maximum HP (scripts/enemy.gd)
- feature/alpha-enemy-target-portrait-rarity-20261110 @ cec5ae16 — Document enemy target portrait integration and Alpha handoff
- feature/alpha-floor-telegraphs-whirlwind-three-ticks @ b91a81f5 — Polish locked telegraph-facing visuals and run new combat suite in CI
- feature/alpha-gold-player-portrait-transparent-quests @ 7cdee6c6 — test(android): expect intentionally narrower 326px transparent portrait HUD
- feature/alpha-heroic-armorbreak-whirlwind-masterylevels-20261111 @ 2c84b09b — test(alpha): ensure Whirlwind sword-following ribbon actually creates drawable mesh geometry
- feature/alpha-illustrated-terrain-mushrooms @ add7642d — Add regression smoke checks for illustrated terrain UV metadata
- feature/alpha-ingame-hud-compact-pass @ de54eeb1 — test(alpha): reapply simulated ultrawide chrome after native-size wallet collapse
- feature/alpha-mushroom-cliff-final-polish @ f1e8dc22 — Run voxel cliff and gatherable mushroom regression in Godot CI
- feature/alpha-native-apk-switch-and-title-cleanup @ f2515b13 — test(alpha): verify trusted native APK URLs, consent-gated installer and settings progress controls
- feature/alpha-native-apk-updates-clean-title @ fae0e8a3 — build(alpha): request user-approved APK installer permission for in-app update flow
- feature/alpha-pc-chat-gm-commands @ ca836c39 — Run Alpha chat/GM and desktop-mobile control regressions in Godot CI
- feature/alpha-pixel-water-illustrated-pass @ ecdc433e — fix(alpha): keep animated water ripples named for island UX regression
- feature/alpha-pixel-water-jess-hammer-inspired @ 9e2b52c5 — docs(water): credit 2D pixel water reference and record Android QA
- feature/alpha-portrait-logo-swim-vfx-polish @ 804425f3 — ci(alpha): run real touch, swimming and portrait regression before APK merge
- feature/alpha-pyrolux-lite-installer @ d5299ca8 — Document licensed PyroLux setup and Alpha integration constraints
- feature/alpha-pyrolux-runtime-apk @ 64fe9834 — Document bundled PyroLux Alpha runtime integration
- feature/alpha-ranger-portrait-character @ 08b7596b — Add smoke tests for approved ranger portrait HUD and voxel character
- feature/alpha-ranger-world-illustration-pass @ c05f7a1e — Add headless smoke checks for painted sand, world props and pixel portal
- feature/alpha-settings-and-crafting-escape @ 4d5918c6 — test(alpha): moving title glow follows current action, no permanently lit Play backdrop
- feature/alpha-station-context-craft-modal-ui @ 6a51fa47 — test(alpha): Android phone expects new station-specific Albion recipe+detail screen
- feature/alpha-station-tap-nav-damage-dismiss @ 3e671e05 — ui(alpha): centre POWER above INTERACT and tuck secondary skills in without moving utility buttons
- feature/alpha-structured-changelog-history-20261112 @ 99aa8f76 — Use explicit safe release author parsing
- feature/alpha-textured-foliage-renderer-20261110 @ 52a9cc95 — test: update Cube World foliage expectations for dedicated tree atlas
- feature/alpha-touch-controls-crafting-title-qa @ b173f1a1 — test(alpha): title adventure UI expects clear channel/build label instead of obsolete -dev
- feature/alpha-transparent-world-loading-logo-20261110 @ 4ca3ef49 — CI: verify transparent loading layout in Godot smoke tests
- feature/alpha-wood-gold-context-action-radials-20261110 @ 1e46bc06 — Align pixel UI medallion assertion with approved image-backed golden ring
- feature/android-hud-safe-area-reflow @ 6cca78cc — polish(ui): keep circular captions inside rings; dismiss menu after navigation
- feature/android-in-app-updates-stable-signing @ 450913ff — test(android): verify title update banner and download button react to a newer release
- feature/android-playtest-combat-resources-vfx @ c9320784 — docs: maintain honest Android feedback QA checklist, unfinished art and world streaming acceptance gates
- feature/android-tent-app-icon @ 82cdb9d1 — build(android): use isolated Python venv for icon generator and Godot-compatible preset comments
- feature/approved-ingame-hud-crafting-pass @ 9b1cd48d — polish(ui): separate recipe title and real readiness badge for legible mobile cards
- feature/automatic-mine-renewal @ 16eb2e9e — Automate physical mine renewal lifecycle
- feature/bags-carry-weight-camera-drag @ 9a60fb56 — test(camera): generate touch positions in game viewport coordinates (not headless root window size)
- feature/coastal-beach-biome-texture-atlas @ ef65e93d — fix(terrain): preserve coastal atlas tile IDs 16-19 in greedy mesher UV2
- feature/combined-fullscreen-inventory-hud-gold-v1035 @ ccfe85f1 — fix(android): respect visible scrollbars for inventory and chest touch lists
- feature/consolidated-playtest @ 14bfa1b2 — Fix typed pose assertion and run model batching validation before long traversal
- feature/continuous-world-integration @ 275aa8a4 — Keep disabled curtain readiness array explicitly typed in live LOD
- feature/coop-guardian-ai-phase5b @ 7542226a — test(lan): verify host NPC motion reaches the remote client's dungeon avatar
- feature/coop-host-encounters @ 2d9588eb — test(coop): verify full two-process chest payout reaches both LAN peers once
- feature/coop-voxel-integration @ 7a67d25a — feat(coop): integrate LAN party dungeon previews with pixel HUD and streamed voxel world
- feature/day-night-offhand-torch @ fadf01eb — perf(atmosphere): throttle procedural sky refresh to protect Android frame pacing
- feature/diablo-controls-shrimp @ f69a85c2 — Continue focused gathering and combat after approach
- feature/distant-terrain-lod @ 0e1411fd — Run isolated Godot LOD acceptance tests and profiling in CI
- feature/distant-terrain-lod-handoff @ e0ae1fb9 — Carry isolated LOD handoff: .github/workflows/distant-terrain-lod-validation.yml
- feature/dungeon-portals-material-symbols @ bfc04eff — docs(dungeons): explain safe test-save isolation and respawn
- feature/dungeon-room-archetypes @ b97cb2e2 — feat(dungeons): deterministic room archetypes and shared pixel-atlas chamber decoration
- feature/dungeon-seam-safety @ 2d1735e8 — fix(dungeons): bridge doorway seams with continuous floor and guarded stone parapets
- feature/fields-biome-monument-portals @ 13257297 — fix(controller): probe beyond capsule edge so normal joystick walking auto-steps 1-block ledges
- feature/five-star-cinematic-voxel-ident @ 44e7e09e — test(ci): exercise Five Star cinematic scene in Godot 4.7.2
- feature/five-star-item-rarity-ui-20261122 @ 055bf7d4 — ci(ui): run five-star item rarity regression in Godot smoke workflow
- feature/fractal-compact-wallet-carry-chat @ 341817cb — Match responsive wallet collision checks to gold-silver-copper-gems visual order
- feature/fractal-gm-map-islands-toggle @ 5cc34392 — Run full fractal integration checks for GM island map ring toggle
- feature/fractal-islands-quality-crafting @ 19ff0222 — Guard equipment stat lookup when a weapon has no crafted rarity roll
- feature/fractal-natural-cave-entrances @ 59ae9c1c — Carve narrow one-voxel hillside ramp outside each elevated cave mouth so all islands are enterable
- feature/fractal-structured-changelog-20261112 @ 17371fc6 — Test fractal changelog on Godot 4.7.2 CI
- feature/fractal-voxel-creature-death-crumble @ 608db31c — Update old smoke checks to validate source-coloured creature and player crumbles instead of generic shard deaths
- feature/fullscreen-hud-controls-mana-bag-close @ 0e5622ba — Merge pull request #92 from Smurfis/feature/gameplay-hud-bottom-xp-portrait-level
- feature/gameplay-hud-bottom-xp-portrait-level @ c4008a5d — test(hud): verify character level by portrait rather than bottom XP strip
- feature/goblin-city-population @ d86f4bbc — Record Goblin special attacks, warning effects and physical crater verification gates
- feature/goblin-faction-asset-integration @ 86344588 — Specify Cyclops slam and boulder temporary voxel destruction prototype
- feature/goblin-faction-prototype @ 29789d55 — Add isolated goblin drummer healing component
- feature/goblin-mine-builders @ c8abc89e — Stage physical mine barricade construction and pause renewal on re-entry
- feature/greedy-fields-atlas @ 3c632ae6 — feat(voxel): merge flat same-atlas planes with repeat-safe shader and original fallback
- feature/greedy-voxel-terrain @ 37b81823 — perf(terrain): atlas-preserving greedy meshing for chunk top planes and cliff wall runs
- feature/held-axe-pickaxe-models-20261110 @ 133adadc — fix: orient pickaxe geometry outward for correct Godot backface culling
- feature/hud-compact-receipts-toast-torch-20261109 @ 540d2403 — fix(hud): dock compact loot receipts below quests, slim alerts and shift torch right
- feature/hud-first-touch-menu-fix @ a6a56363 — feat(mmorpghud): immediate Menu taps and interactive rarity-framed loot feed
- feature/hud-quest-compact-polish @ 49806f02 — docs(ui): explain compact HUD, exact sizing, gesture invariants and Android review gates
- feature/hud-topbar-touch-zones-camera-stability @ 7ca75eb4 — fix(android): reliable single-tap topbar, level orbit camera and stable minimap zone palette
- feature/hud-v2-expandable-wallet @ e28c3bc8 — feat(hud): replace persistent resource strip with compact expandable wallet
- feature/hud-v2-fullwidth-bottom-xp @ 62a440e7 — Merge Alpha's HUD V2 gather/status foundation with edge-to-edge XP
- feature/hud-v2-leave-menu-input-styles @ 73f3d1e3 — test(android): render Leave popup for a frame before touching versions and save routes
- feature/hud-v2-menu-skills-update-loading-joystick @ 5c67ea32 — fix(android inventory): place sole red close at exact window top-right and assert bounds
- feature/hud-v2-wallet-status-gather @ 3cf2a08e — feat(alpha): stage data-backed Last Gathered and status-effect HUD cards
- feature/hud-world-gather-mastery-ci-review @ bde071fc — docs(hud): describe world-space gathering and real skill mastery icon architecture
- feature/hud-world-gather-mastery-orb-enemy-context @ bde071fc — docs(hud): describe world-space gathering and real skill mastery icon architecture
- feature/infinite-world-generation @ f3f60c05 — Document complete Cube World and Trove shader overhaul handover for Codex
- feature/isometric-interior-camera @ efa7db44 — Persist and verify the physical mineshaft lifecycle
- feature/lan-coop-party-instances @ 51dd57b8 — test(network): use wall-clock waits so host remains available for delayed client process
- feature/merge-dungeon @ 527ac089 — test(dungeons): make portal arrival assertion deterministic without frame race
- feature/minimap-safe-hud-placement @ da6b4ce5 — test(hud): update legacy top-bar expectation for approved wallet and minimap-safe flyout
- feature/mmorpg-item-icon-unified-inventory-crafting @ b823ea39 — feat(ui): unify rarity-framed item art and quantity badges in inventory/crafting
- feature/mobile-hud-wallet-floating-joystick @ 65c62e20 — docs(ui): wallet/menu/mobile controls implementation and genuine-vs-future currency boundaries
- feature/native-android-crash-diagnostics @ aa596625 — Investigate native Android post-load crash with real GL dwell gate and ADB capture
- feature/native-android-playtest @ a6ccdab6 — Resolve upstream relative Android native library paths and verify ARM64 ELF
- feature/native-creator-editing @ 80c5341b — Guard cardinal bridge motion and add real jump-pillar and level-bridge regression
- feature/native-lighting-budget @ 106d6154 — Add scoped native torch shadow budget and render-pass profiling
- feature/native-outpost-03 @ 51668bb6 — Match Native 03 startup success marker to APK verification gate
- feature/native-outpost-04-fixes @ f3d7bcd7 — Preserve mobile bridge gesture, capture touch release and move optional debug tools into GM map
- feature/native-outpost-05-startup @ 7a7d622b — Correct emulator APK library verification workflow syntax
- feature/native-outpost-06-crash-isolation @ 4fd57350 — Record Android lifecycle stability gates and validate
- feature/native-outpost-device-proof @ ccc97cb9 — Integrate animated Cube World wolves and corrected starter quest regression into Android proof build
- feature/native-outpost-unified-android @ 3718d374 — Package unified Outpost title, native terrain editing and flowing water for Android
- feature/nightfall-torch-lighting @ 34fde287 — fix(nightfall): declare procedural sky outside conditional so legacy lighting also parses
- feature/outpost-classic-world-ui-restoration @ 9bd3297f — Record corrected native crash chronology, exact ocean geometry and deferred worker verification
- feature/outpost-fractal-perlin-cave-tunnels @ 253c562c — Merge localized 3x3 overhead cave roof cutaway and matching click picking
- feature/outpost-v1074-consolidation @ 2dd87dc9 — Restore pointed block outline and verify desktop terrain editing in RPG
- feature/parallel-gardening @ 2fd61333 — Define isolated parallel feature implementation and integration contract
- feature/parallel-goblin-roles @ 24e2b15e — Define isolated parallel feature implementation and integration contract
- feature/parallel-underground-diorama @ 303ec3c4 — Place underground Diorama candidate on hold at owner's request
- feature/physical-underground-city @ ae5d2d74 — Track staged voxel break and collectible rubble integration
- feature/pixel-fantasy-ui-v2-campfire @ a10b8b1b — Alpha: station tap-to-walk, damage interrupt and compact combat/menu/toast layout
- feature/pixel-ui-crafting-overhaul @ c52a3ede — assets(ui): commit complete transparent pixel UI art pack and integration guide
- feature/player-floating-notifications @ e4a2b373 — Test notification tracking, modal fallback and viewport edge layout
- feature/player-status-hud-redesign @ 0a974b19 — Fix Outpost title artwork selection and adventure/settings UI (#53)
- feature/portal-dungeon-wallet-polish @ 88a28135 — docs: define scoped portal, dungeon UI and wallet handoff
- feature/reference-first-voxel-integration @ 8bb9aa54 — Feed immutable original terrain snapshots into opt-in Voxel Tools collision adapter
- feature/skeletal-city-mountain @ 2ca06fbf — Add branch CI for Godot multilevel mountain spiral layout tests
- feature/smart-action-island-combat-camera @ 122a0944 — docs: explain smart tool swipe, island water, camera visibility and future boat work
- feature/smooth-stepping-hold-camera-xp-enchant-skills @ e4e3b927 — fix(consumables): keep typed array population compatible with Godot Array append API
- feature/terrain-aware-city-lab @ 0440b457 — Add landscape mobile exploration controls and hide desktop Creator tools on Android
- feature/terrain-chunk-streaming @ b448a478 — test(fields): expect streamed per-cell decor instead of old monolithic scenery mesh
- feature/title-art-visual-bridge @ c94b3e1d — build(android): package separate illustrated-title v0.5.0 preview APK without replacing user's icon edition
- feature/title-loading-exit-cleanup @ 20f36900 — test(title): update old clipped-slogan assertion for deliberate two-line text
- feature/title-menu-ambient-polish @ 59ac8232 — docs(title): describe approved intro/ember/menu polish and real nighttime-art follow-up
- feature/title-screen-approved-png-art @ 68408146 — docs(title): mark approved PNG art integrated and retain true-alpha/font/Android TODOs
- feature/title-screen-overhaul @ e5e87c1d — feat(title): ship illustrated art assets, asset regression and integration TODO roadmap
- feature/title-screen-pixel-polish @ e08dfdb9 — docs(title): approved concept composition, implemented art layers and Android/future TODO
- feature/title-selected-art-adventure-ui @ 2472aa62 — fix(hud): replace visible Co-op tile with working Bag destination, keep six menu actions
- feature/title-widescreen-android @ 8682559c — docs(title): explain temporary ultrawide layout and remaining device validation
- feature/ui-translucent-panels-no-pixel-holes @ 25d313f8 — ui(alpha): port legacy nine-slice HUD, inventory and crafting surfaces to translucent StyleBoxFlat
- feature/v05-art-equipment-gathering @ 165b8d57 — test: select unowned pickaxe for craft cancellation after axe equipment check
- feature/v4-dungeon-progression-economy @ 1b42d80b — test: cover compact HUD and Android mouse fallback; fix stochastic crit smoke assertion
- feature/visual-crafting-v04 @ f85446f4 — test/docs: verify visual crafting steps, four workstations, 13 recipes and save-safe completion
- feature/voxel-art-direction @ b9cc4b6a — docs(integration): record included PNG atlas and mandatory asset-merge verification
- feature/voxel-boar-appearance @ b115e3e5 — test(boars): identify enemy instances by group, not Godot auto-suffixed sibling names
- feature/voxel-building-input-feedback @ df4dd93e — WIP: gate manual physics jump and provisional Android jump to construction mode
- feature/voxel-construction-jump-placement @ 76017689 — Type the touch release decision so the restored RPG compiles
- feature/voxel-edit-persistence-and-building @ fa2f9866 — WIP: voxel edit persistence, mining and building integration
- feature/voxel-mining-consistency @ a1ac84da — Record Phase 4A mining consistency and unverified acceptance gates
- feature/voxel-tools-evaluation @ e1c9e39f — Replace prototype boars with animated Cube World wolves and fix quest receipt regression
- feature/voxel-weapon-pose-polish @ fc338046 — test(voxel): avoid nonexistent save-path property in legacy baseline
- feature/voxel-world-visual-minimap @ ec5af457 — merge: reconcile voxel world and camera-relative minimap with updated title art main
- feature/wfc-dual-renderer-support @ a1bd9ae7 — WIP: Preserve underground aperture implementation
- feature/workshop-item-cards-polish @ 886c56c0 — docs(ui): document follow-up crafting card, tabs and icon art changes
- feature/world-engine-consolidation @ 91961b8c — Document playable world integration handoff
- fix/alpha-compact-character-equipment-drag-20261110 @ 6c0bae84 — test(alpha): align title loading regression with newly approved frameless transparent loading screen
- fix/alpha-dedicated-tool-swap-quest-hud-20261110 @ a94292bf — Adapt Android HUD hitbox checks to dedicated Tools control and absent swipe arrow
- fix/alpha-endless-ocean-wallet-controls-home-20261110 @ 28ee43bc — test(alpha): rely on actual capped Controls scroll bounds rather than temporary geometry diagnostics
- fix/alpha-export-official-godot-fallback-20261109 @ 92114c12 — fix(ci): verify official Godot asset digests and fall back on temporary 504
- fix/alpha-horizontal-wallet-safe-spacing-20261110 @ a69d6187 — test(alpha): verify wallet fits 16:9/20:9 without blocking Bag and keeps exact large balances
- fix/alpha-mobile-radial-continue-guide-20261111 @ a48cfd4e — test(alpha): verify mobile touch now follows safe specialised station route
- fix/alpha-play-protect-hold-installer @ ad42f122 — test(alpha): permanently exclude blocked v1012 and require paused installer pending review
- fix/alpha-radial-progress-layering @ 6d67a8e0 — fix(alpha): render live radial XP over painted silver level frame rather than underneath
- fix/alpha-right-circular-level-clean-pyrolux-resizable-stick-20261110 @ f987f993 — test(alpha): ensure inventory stays on screen, all gear slots visible, starter sword shown and tool drag/drop works
- fix/alpha-shore-foam-blue-boxes-20261109 @ 896a9c22 — test(alpha): protect against box-shaped ocean foam overlays
- fix/alpha-single-widescreen-title-backdrop @ 35b68bde — test(alpha): reject duplicate widescreen corner banners and verify single panorama fills 20:9 viewport
- fix/alpha-skills-close-large-joystick-mastery-orb-20261110 @ 8c40c6e3 — test(alpha): exercise both Skills close buttons with real Android touch, Back key, and enlarged joystick geometry
- fix/alpha-streamed-coastal-water-swim-physics-20261110 @ 1b38dd40 — test(alpha): validate horizontal 20:9 currency row rather than obsolete expanded Wallet overlay
- fix/alpha-title-opaque-sky-five-star-aspect-20261110 @ 169be792 — Tidy title repair documentation
- fix/alpha-title-splash-changelog-update-links-20261111 @ b3cda9b9 — test(alpha): expect frameless Cancel title footer rather than obsolete Home artwork
- fix/alpha-title-white-portal-confirm-tool-arc-20261111 @ 7033a17d — fix(alpha): keep normal title art independent from recoloured hover/pressed pixels
- fix/alpha-v1061-diorama-finish @ c04fb34c — test(android): assert compact receipt and torch placement in touch mode
- fix/alpha-v1061-shoreline-geometry @ 2856ff1a — ci(alpha): run targeted coast/foam/ocean checks independently of legacy smoke
- fix/alpha-v1061-title-widescreen-border-20261112 @ 6d4eeca0 — Run title-only Godot layout smoke checks independent of unrelated gameplay suite
- fix/alpha-v1064-mob-facing @ 79a68293 — Cover imported model forward axes and wolf melee facing in creature test
- fix/alpha-white-button-changelog-scroll-20261111 @ f8096c2c — test(alpha title): update obsolete crest shader assertion after repaired transparent PNG migration
- fix/android-opaque-terrain-water-depth @ 7de61189 — ci(android): require depth-safe rendered ground and ocean shaders
- fix/android-playtest-traversal-touch-pass1 @ 34fb7c84 — ci(android): exercise reported real-device movement, melee, world text and crafting regressions
- fix/android-world-loader-title @ 059b5dec — release(android): publish verified loader-fix APK directly to GitHub Releases
- fix/chrome-external-apk-downloads @ 3fe90016 — Document channel selection integrated into main alongside Chrome downloads
- fix/classic-surface-gameplay-parity @ dc4e50e4 — Exercise the real title Play action and reject protected hub/demo portals in restoration tests
- fix/dungeon-currency-overload-slowdown @ 11555225 — Run dungeon carry-overflow slowdown regression in Godot CI
- fix/flat-minimap-bag-close-camera-drag @ 16e47da2 — ci: exercise flat-shaded map, Android camera gestures and working bag dismissal
- fix/fractal-island-camera-cutaway @ 18a8a210 — Replace invalid bool() calls with proper Godot Variant bool comparisons
- fix/fractal-islands-crafting-discard-tombstones-20261112 @ 180e03d9 — Cover cleared craft receipt and historic spear quest during grave save reload
- fix/fractal-isometric-cutaway-picking @ 11a5eac3 — Prioritize reachable cave chest screen hotspots when visible targets sit behind roof colliders
- fix/fractal-tiny-overhead-block-cutaway @ 79af5644 — Prove 3x3 ceiling-only cutaway never reaches floor, walls or distant camera corridor
- fix/minimap-camera-drag-performance @ 43341be0 — merge: apply camera drag and cached minimap fixes over newest title screen main
- fix/title-art-transparency @ c447d18d — Repair title and loading screen backdrop
- integration/alpha-v1063-all @ 12bc70b1 — Exercise mobile HUD explicitly in Android touch smoke test
- integration/alpha-v1073-8b3 @ 8d4d3286 — Integrate automatic mine renewal (8B.4) into Alpha v1073 test branch
- integration/android-voxel-title-pixel-ui @ 22356f22 — test(ui): isolate crafting journey from saved inventory using existing New Adventure startup flag
- integration/android-voxel-title-review @ 9bf6cadf — assets(integration): use upstream shipped pixel atlas with nearest filtering and procedural fallback
- integration/greedy-nightfall-android-review @ 2134a308 — integration(android): combine greedy atlas terrain and craftable nightfall torch with merged regression workflow
- integration/native-voxel-lighting-dec01 @ f3d66896 — Check the shipped clean title backdrop while retaining source asset coverage
- integration/nov6-unified-overhaul @ 61edfdba — feat: integrate Alpha portrait, radial XP and crafting UI into latest Android mainline
- integration/pixel-art-dungeon-portals @ 3ca12440 — test(dungeons): use SceneTree root directly in portal integration smoke
- integration/title-screen-mainline-safe @ 58bf7ef3 — fix(title): preserve crisp backdrop sampling for title art regression
- integration/v05-android-stable-main @ bae93490 — test(voxel): update obsolete cliff expectation to approved low-cost water horizon
- recovery/audit-dec05-alpha-ui @ a53a888a — Archive local alpha-ui worktree state for inspection (untested)
- recovery/audit-dec05-controls-notes @ 8deccfb7 — Archive historical local controls handoff and development helpers without running them
- recovery/audit-dec05-ident-history @ 6a5e5a73 — test(ci): exercise Five Star cinematic scene in Godot 4.7.2
- recovery/audit-dec05-native-import-marker @ 85aac8a4 — Archive local native-import-marker worktree state for inspection (untested)
- recovery/audit-dec05-renewal-history @ fb173d26 — Automate physical mine renewal lifecycle
- recovery/audit-dec05-v1061-minimap @ a1d8322e — Archive local v1061-minimap worktree state for inspection (untested)
- recovery/audit-dec05-v1063-config @ bfa9a920 — Archive local v1063-config worktree state for inspection (untested)
- recovery/audit-dec05-v1063-controls @ 91a8cb2b — Archive local v1063-controls worktree state for inspection (untested)
- recovery/audit-dec05-v1064-config @ 2a2e0578 — Archive local v1064-config worktree state for inspection (untested)
- recovery/audit-dec05-v1073-8b4-config @ 410ab93c — Archive local v1073-8b4-config worktree state for inspection (untested)
- recovery/pre-voxel-outpost-reference @ 3c5978df — Build isolated signed original RPG reference APK without native Voxel Tools
- rescue/alpha-v1061-minimap @ 0f39bb1d — Alpha: Heroic Strike, Armor Break, Whirlwind AoE and mastery unlock labels
- rescue/diorama-map-wip @ 5cae3656 — WIP: preserve unfinished Diorama map implementation
- wip/low-sacrifice-perf-20261203 @ 5726b08d — Test render diagnostic state and resource regrowth
- wip/phase4a-windows-acceptance-dec05 @ 50a87786 — WIP: preserve Windows construction acceptance fixtures and radial pointer ownership
- wip/playable-world-integration @ 2cbeb9ff — WIP: fix startup and record smoke test limits

### Local refs before documentation publication

- alpha @ c467bf27 [behind 307]
- feature/alpha-step-dust-hit-flash @ 6e3fcda8 
- feature/automatic-mine-renewal @ 16eb2e9e 
- feature/consolidated-playtest @ 40c846ee [ahead 49]
- feature/diablo-controls-shrimp @ f69a85c2 
- feature/diorama-map-foundation @ 43476461 [behind 294]
- feature/goblin-faction-prototype @ 29789d55 
- feature/isometric-interior-camera @ 25ec690c [ahead 43]
- feature/outpost-v1074-consolidation @ 2dd87dc9 
- feature/voxel-construction-jump-placement @ 76017689 
- feature/voxel-edit-persistence-and-building @ fa2f9866 
- feature/voxel-tools-evaluation @ eb66617c [behind 11]
- feature/wfc-dual-renderer-support @ a1bd9ae7 
- feature/world-engine-consolidation @ 91961b8c 
- fix/automatic-mine-renewal-gameplay @ 9a9e7800 
- fix/fractal-mobile-traversal @ 253c562c 
- fix/title-art-transparency @ c447d18d 
- integration/alpha-v1063-all @ 6f69e5db [behind 3]
- integration/fractal-all-test @ 8fb65cb5 
- integration/fractal-to-alpha @ bd722aca [behind 195]
- integration/native-voxel-lighting-dec01 @ f3d66896 
- integration/promote-alpha-stable @ a6d60d04 
- main @ c6da1eab [behind 286]
- recovery/audit-dec05-alpha-ui @ a53a888a 
- recovery/audit-dec05-controls-notes @ 8deccfb7 
- recovery/audit-dec05-ident-history @ 6a5e5a73 
- recovery/audit-dec05-native-import-marker @ 85aac8a4 
- recovery/audit-dec05-renewal-history @ fb173d26 
- recovery/audit-dec05-v1061-minimap @ a1d8322e 
- recovery/audit-dec05-v1063-config @ bfa9a920 
- recovery/audit-dec05-v1063-controls @ 91a8cb2b 
- recovery/audit-dec05-v1064-config @ 2a2e0578 
- recovery/audit-dec05-v1073-8b4-config @ 410ab93c 
- rescue/alpha-v1061-minimap @ 0f39bb1d 
- rescue/diorama-map-wip @ 5cae3656 
- wip/low-sacrifice-perf-20261203 @ 5726b08d 
- wip/phase4a-windows-acceptance-dec05 @ 50a87786 
- wip/playable-world-integration @ 2cbeb9ff 

# Codex feature inventory and recovered planning notes
Companion to CODEX_MASTER_CONSOLIDATION.md. This is the initial owner-reviewable inventory, not an exhaustive recovery or a completed checklist. Reconcile with actual source and additional chat exports.

**Owner clarification (3 December): P0 is the original playable Outpost with Voxel Tools generation and the already-developed build/break system integrated, retaining the original terrain, paths, textures, HUD, radial buttons and RPG interactions.** Consolidate each working/helpful feature branch; keep all planning notes, but advanced construction-specific systems and Creator Studio are not part of this immediate deliverable. Do not expose a Play Voxel Tools button or another playable world.

## Recovered authoritative reference
Owner and Codex have identified the actual last consolidated pre-Voxel Tools playtest at `a1bd9ae787c8c8c01c2a2d1b3b58a6bae5d38b79`, preserved on `codexbackup-pointend-november`. Use that playtest and its launch configuration as the gameplay reference, PR #178 / dc4e50e as the implementation base, and v1074 only for earlier feature evidence and branch-audit coverage. Do not overwrite the backup. First unfinished milestone: native ownership of the original RPG terrain, with all original mechanics and the established build controls.

## Scope lock (latest owner instruction)
No HUD or map changes except the existing build button/toggle and the previously designed radial build HUD buttons. Retain original HUD/map/minimap/panels and interactions as in the accepted playable RPG. Recover original behavior if broken, not a redesign. All other UI/map designs below are retained as reference only; defer their integration. World camera/cutaway and internal compatibility changes are separate; don't change map presentation. Castle purchase via existing guide dialogue is an approved world interaction, not an added HUD. This supersedes earlier planning and branch consolidation priorities.

## Latest clarification
Underground Diorama depth layers and peer-in concept are future ideas only, not a current parallel task. Keep M as the original Diorama. Owner reports old restored world lacks apparent build functionality: verify existing restoration-mode build toggle and radial controls in normal Play; complete live island ownership and actual original-world editing before any new features. Preserve old world and all approved textures, paths, mechanics and UI.

## A. Gameplay and identity [P0]
- [ ] Original consolidated playtest title (earlier v1074 assets as reference), Five Star ident, loading, Play and Continue; old camp and updated approved station placements, guide, original quest/progression/combat, tools/equipment, crafting, bags/weight, fishing/swimming, day/night/torch, resource interaction, original dungeon completion, VFX (step dust, hit flash, fall/crumble).
- [ ] Old seed 64012 archipelago, actual original islands, coastline and cave IDs, original terrain textures/grass/trees/undergrowth, water mask, shallow/deep tint, waves/foam, ocean horizon, seabed, swim and oxygen, fishing; integrate expanded islands and mainland without replacement or overlap. Preserve original props as RPG resource nodes (not dungeon breakable crates).
- [ ] Original camp is the default; retain the castle as an optional buyable prefab upgrade offered by a button in the existing guide interaction. Reuse already-developed castle geometry and new bench locations, preserve old terrain and paths, keep clear access. No dependency on a future prefab editor. Validate occupancy and purchase atomically, persist ownership and placement across Continue, never charge twice or overwrite legitimate player edits. Price/currency and exact footprint still need balancing/approval. Original safe zone protected; no mobs or hub portal cluster. Preserve newer oval gold ring/steps, colored rarity stars, transfer flash, timed portal concept; wilderness portals on supported sites with clear approaches, real dungeon lifecycle.
- [ ] Washed-ashore first objective Find the Outpost; spawn on reachable beach, walk to ORIGINAL camp; decouple quest from castle existence; preserve Continue and old saves. Additive intro, not another mode.
- [ ] Preserve original circular diorama and expanded M map exactly; keep them functional with native terrain, without new map UI or feature changes. Deferred reference only: underground explored-only networks, floor/depth scrolling, current lit passage, dim other explored networks, no mobs, Y discovery storage and no omniscient x-ray. Do not implement new map presentation in this pass.
- [ ] Preserve the existing original HUD exactly, including original currency appearance, bag/menu, joystick, radial abilities/shield, quest ribbon, clock, oxygen, XP, skills, inventory, equip. Only add the established build toggle/button and radial build HUD buttons. Compare screenshots at 1848x832 and smaller aspect ratios. Deferred reference only: currency transparency redesign, GM chat styling, new notifications and other HUD changes. Do not port these as new features in this pass.
- [ ] PC LMB move/interact/attack and existing click-to-move unchanged; RMB context/build action and existing build/break toggle are the intended changes, preserve RMB drag/MMB orbit where already supported (arbitrate click vs drag), Shift block, abilities 1/2/3, Q/E consumables. Mobile tap-to-move, joystick, one-finger world drag orbit, second finger orbit while moving, fixed pitch, smooth focus, tree reveal, camera clearance, independent optional rotate/zoom lock.

### Portal art and future network — later owner clarification
- [ ] Verify active branch `7f45b67`: retain oval frame, swirl/energy and rarity stars, remove steps, sword and pedestal; unchanged dungeon entrance and lifecycle. Tests updated but not run by ChatGPT. Owner requested original tilted M Diorama restored; GM teleport defaults off and can be explicitly toggled. No underground peer-in or other map redesign.
- [ ] Future Portal Essence: eligible broken wilderness portal drops essence; craft personal portal using essence plus other materials, placement supplies linking portal, name endpoints and select destination from index of own named portals. Stable owner-scoped IDs, persisted cross-region links, owner controls locked/friends-only access, safe physical arrival, server-authoritative permissions, anti-duplication and recovery. Recipe, drop amount, public access and regeneration/destruction rules undecided. Planning only until core integration complete.

## B. One native voxel terrain [P0/P1]
- [ ] Voxel Tools native extension pinned and built for PC/ARM64 Android. Keep stock mesher fallback; current integration largely native collision adapter over existing RPG stream, not proof of complete native terrain ownership. Establish single authoritative occupancy/edit database and one collider per section; no second lab world, no duplicate terrain.
- [ ] Recover fork Smurfis/godot_voxel, submodule third_party/godot_voxel, branch outpost/untextured-greedy, evaluation roadmap and OUTPOST_CODEX_HANDOFF.md. Experimental greedy merge eligible uniform opaque cube faces; retain material boundaries, UV tiling, AO, light, shape/rotation, ramps, slabs, water, cutout foliage, exact collision, streaming and save. NativeGreedy opt-in until verified. Hide interior faces; merge compatible adjacent blocks into larger coplanar render surfaces/greedy quads, retaining authoritative individual block IDs and editability. Breaking one cell splits/rebuilds only affected merged faces and neighboring seams, not the whole merged volume. Preserve UV repetition/texture alignment and exact collider; verify a single block breaks and the remaining larger surface remeshes, then merges again on replacement. Inspect existing greedy implementation before inventing another. Investigate binary greedy v2/Tantan/Ethan Gore quad references, do not assume faster without profiling. Earlier proposed 64³ chunks; benchmark versus current 16³ section/padded snapshots before choosing; avoid wholesale rewrite. Async generate/mesh workers and bounded publish, local edits rebuild neighbors/seams only.
- [ ] Preserve all original and new terrain material IDs and visual atlas (grass top/side, dirt, stone, wood/planks, sand, snow, leaves, ores); gradient face shading and corner AO from city shader. Cutout foliage, opaque logs, coast atlas, garden tiles, correct lighting on GL/Vulkan. Distant terrain visual-only; near terrain collision and edits authoritative.
- [ ] Mixed shapes: keep original path positions and terrain silhouette, import the new path architecture guide and existing route implementation. Full blocks, sand/path slabs and slopes; collision/picker/nav match shape, block placement restores full grass when building on path. Paths/hoed soil top at 0.9 height relative to 1.0 block. Preserve water occupancy and correct shore collision. Test crossing seams, digging/placing, saving/restart, ramp/slab/fluids.
- [ ] Inventory-backed in-world building/breaking: retain original PC LMB move/interact/attack (no unconditional LMB mining); use RMB for the contextual edit action selected by existing build/break toggle. Audit already-implemented bindings and keep existing gestures if compatible; do not invent a second tool UI. Mobile reuse designed radial/buttons: tap place in build mode, stationary hold on exact same block break, drag orbit cancels break before commit; after mining commit finger consumed until release. One toggle, smart tool chooses held item/tool, main hand shows selected tool/block. Preserve normal RPG interaction outside build mode. Target highlight/outline, reach, collision guard, durability/hold progress, no instant breaking except GM. No accidental place after cancelled swipe.
- [ ] Existing optional mobile build assist (port if already working; advanced construction expansion deferred): forward bridge and jump-place under feet; build stairs by moving forward and jumping, allow intentional pillar if approved, prevent automatic stairs after pillar and vertical-after-horizontal exploit; need front placement and movement, test against legacy bridge clearance. Double-jump assist idea requires owner decision.
- [ ] Blocks crack/flash then crumble into collectible material blocks; inventory pickup, merged drop stacks, physics and capacity, no duplication/repeated destroy. Ores occupy rock pockets: fill underground solid gaps with deterministic veins of tier/biome/depth-appropriate ore (clarify intended blank-fill policy; never fill walkable tunnel voids/rooms or player builds). Breaking ore produces actual pick-up-able ore items, not only direct inventory increment. Use existing resource/drop art and XP yields, appropriate tool and durability. Preserve older surface ore nodes and dungeon ore rewards.
- [ ] Terrain regeneration: recover original mine renewal and mountain/city/Cyclops crater rules; regenerating mountains must be real editable Voxel Tools terrain, not fake overlay. Distinguish natural terrain, temporary impact damage, player-authored edits, dungeon renewal; never regenerate through actor or delete persistent construction. Define regeneration cadence/eligibility/ownership with owner. Test region unload/revisit/restart and simultaneous edits. Player-made tunnels initially; preserve existing authored cave/mineshaft and city routes, do not fill them with ore or regenerated walls. Procedural cave expansion remains staged design.
- [ ] Water/build interactions: placement displaces/reconciles local water; break admits flood only through connected water, no dry-ground ocean mask, test drain/refill, shoreline/region seam and save. Keep legacy appearance; do not confuse distant ocean proxy with water physics.

### Surface-first vertical generation and water — owner clarification (3 December) [P0 architecture]
- [ ] Reuse existing surface-first/implicit-solid architecture, rather than eagerly allocate all blocks below visible land or seabed. Terrain generator must answer deterministic occupancy/material/height queries without creating a mesh or physics body for every underground cell. Untouched deep rock stays compact uniform/macro data or implicit generator state. Surface mesh/collider is the solid floor over hidden rock; underwater seabed is solid but water itself is not a solid floor. Exposed cliff faces, known cave entrances and authored city geometry are real surfaces.
- [ ] Existing source evidence on PR #178: scripts/world/voxel_section_store.gd stores uniform or dense sections; scripts/world/expansion_voxel_world.gd emits uniform deep rock/air snapshots; scripts/world/voxel_section_mesher.gd _uniform_macro() handles untouched uniform sections (at most six faces for known uniform neighbors) and mixed-boundary fallback; scripts/world/outpost_continental_world.gd _plan_window() follows surface or underground actor stratum. These are reusable primitives, NOT proof all deep generation is lazy or the entire old island is native editable. Audit further-span tests/benchmarks, macro_jobs/macro_boundary_jobs, generator limits, prior native evaluation experiments.
- [ ] Allocate/resolve only local surface shells, exposed sides, active cave/tunnel walls, edits, actor collision footprints, and the bounded neighboring halo required for correct meshes. For a mining ray or break, materialize the targeted section and necessary seam neighbors before committing the edit; reveal the newly exposed faces, use deterministic rock/ore, update the mesh and collision atomically, preserve local player footing and inventory. Untouched solid volumes remain compact even when the exposed shell changes. Cave generation stores deterministic site/void descriptions; don't instantiate/render every segment of a long tunnel, only near occupied/exposed regions. Never treat missing/unloaded data as air or an open water path.
- [ ] Keep larger compatible greedy surfaces/macro spans, split or remesh on a single edit and remerge when compatible again. Retain individual block semantics. Do not turn the entire mountain into a single destructible block or fake a hollow collision shell players can fall through. Local collision must agree with resolved occupancy; only exposed/interactable geometry needs publication. Use voxel native terrain/edit backend with original textures, paths, ramps/slopes and actual collider ownership.
- [ ] Tall-world goal: increase usable vertical range, terrain spans, mountains and long caves without proportional memory, node count or mesh work for unexposed depth. Keep bounded section/halo budgets, prioritize local actor height and visible surface over full-height column ranges; existing _plan_window() may request every section between low/high samples, so audit this for very tall cliff ranges. Verify with sparse tall mountains, cave entrance, deep mining, seam edit, save/reload, long tunnel travel; compare allocations, resident sections, mesh faces and frame p95 as height/depth increase. Do not claim infinite vertical generation or a performance win without measured results.
- [ ] Preserve existing surface swimming behaviour: move along water above the sand/grass/seabed, enter/leave water at traversable shore edges, maintain existing float target/oxygen/escape behaviour. No new free vertical underwater swimming mechanic in the immediate integration. Water is a separate fluid/visual occupancy layer, not a solid collision slab. Preserve the original ocean mask and shallow/deep water appearance; no water over dry land.
- [ ] Reuse connected flood system: scripts/world/outpost_continental_world.gd _flood_air(), _ocean_column(), flooded_at(), flood_float_target(), flood_current_at(), _water_edit_published(), _tick_flood(). Existing bounded connectivity, water levels/current, invalidation on edit and sealed breach, and float target are established code paths; locate corresponding player escape/oxygen and flood tests in branch audit. When breaking a submerged wall/floor opens a sea-connected void, water pours/fills only verified connected air below water level, including newly materialized cells; keep sealed/dry caves dry, stop stale flow when sealed, allow existing escape via flotation/shore or valid step/exit. Reconcile fluid simulation and rendering after terrain edits, unload/reload and region seams, preserve original surface-only swimming controls. Don't create a full-depth water grid or flood ungenerated regions. Test dry excavation, flooded breach, sealing, escape and no clipping/fall through seabed. Exact flow/vertical escape rules beyond existing behavior require owner approval.
- [ ] Acceptance: actual original RPG, near-shore sand/grass and long/tall mainland terrain using native voxel edits. Travel across large surface spans, break through intact ground, reveal real rock/ore and cave where present, build/seal, flood and escape, continue after saving. Capture visible gameplay and memory/frame/section metrics; compare with compact unedited baseline. Reuse existing mechanisms before new engine work.

## C. Goblin Mineshaft, mountain and cities [P0/P1]
- [ ] v1074 earlier mine (.tp 192.5 65) timber entrance, descent, actual collision/caves, ore/crates/strongbox, Goblin waves, clear and renewal. Auto scheduler horizontal movement check; required Goblins+strongbox only, optional ore/crates not required; unclaimed optional loot forfeited; narrowed entrance, unrelated enemies/stale targets no block, .mine status read-only. Preserve Builder role and barricade tests, save/reload.
- [ ] .mountain gateway at (728.5,42.45,720.5), connected natural mountain approach, dwarven-style organic circular spiral descent (not long square corridor), city under mountain with temple, keep, gatehouse/plaza, walkways sized for actors, epic cavern entrance. Existing WFC layout/city physical terrain, source plan and city shell. Owner wanted about 2x city scale, larger buildings/walkways, not pasted-on settlement; retain known location first, refine in stages.
- [ ] Same voxel floor/collider for player, Goblins and inhabitants. One-block step and footprint pathing, actor section admission, shared reservations, avoid spawn in terrain/blocked doorway, persistent identity. Recover physical streamer tests and 16-section stress results; actual gateway→keep→return, not teleport-only proof.
- [ ] Recover underground aperture/cutaway and light: preserve connected occupied floor and visible passage, camera and picker share mask; don't hide whole mountain/tunnel network or expose unrelated/unexplored floors; cave/temple lighting, occlusion and cut surfaces, correct GL/Vulkan. WIP a1bd9ae not verified finished. Walk with camera rotate and attack.
- [ ] Replace green plank placeholders with attributed @yair Blockbench models (CC BY 4.0): Grunt, Bomber, Shaman, Archer, Scout, Drummer, Wolf Rider, King, Cyclops. Preserve optimizer/batching (reported Grunt 162→34 draw calls, verify). Animation, facing, collision, attacks, loot, actual live enemies. Shaman/Archer projectiles, Drummer AoE ally heal green telegraph (no resurrect), red attack-line/fire effects, Wolf Rider, Cyclops thrown rock/slam and one-block crater cracking then collectible drops and regeneration. King commands/allegiance to Cyclops; faction leadership later.
- [ ] Worker/Builder Goblin repairs player-mined entrances, fills door holes, blocks entrance during regen; only valid repair jobs, respect occupancy and player edits/protection rules, no entombment, keep legitimate route open after renewal. Builder distinct role, existing c8abc89 work audit. Repeatable procedural camps/settlements with real repair, combat/population, paths and terrain, stable site IDs, WFC footprints excluded from LOD.
- [ ] Long-term Skeleton City/Goblin City separate sites, faction reputation, infamy, nemesis-style promotions, dynamic island quests/gathering tiers/expeditions (2.5x reward concept), boss bars/stars. Reference/planning unless implemented; do not invent completion.

## D. Expansion, performance, true infinite travel [P1]
- [ ] Preserve original paths and import new path architecture guide (locate exact filename in all branches and docs, add source anchor to ledger); extend beyond original archipelago with large islands/continents, dense woodland/undergrowth, deserts/dunes, snow mountains, ridges/valleys, caves/overhangs/volumes and paths to POIs/castles/settlements like Cube World. Seed-stable route plan, path blend, terrain edits and road repair, no floating props or paths through walls. Real near physical terrain; LOD handoff PR #162 vegetation, curtains, haze, excluded WFC settlements and harvested trees, bounded caches. Keep quality settings.
- [ ] Regional save infrastructure from PR #178: exact signed 64-bit cells, fractional local player pose, immutable 256x256 edit pages, atomic inventory + manifest, previous valid checkpoint fallback, bounded 64 resident regions and 32 physical sections (verify actual limits), no full disk scan on each tick. Preserve terrain edits, inventory, drops, resources, sites/NPCs, exploration/map, water and cooldowns; migration from old saves only explicit non-destructive.
- [ ] Floating origin: shift physics, player, camera, NPCs, navigation, route, terrain, water, LOD, picker, markers coherently; no visible seam or teleport. Verify east/west tests c743c2c, north/south, negative boundaries, repeated crossings, save/Continue, edited seams and far coordinates. Latest exact footprint changes 77d9deb need testing. Legacy Vector3/Vector3i bridge and ±32768 live bound still present; do not label true infinity until remove bound with exact regional ownership for all systems. Avoid fixed huge allocations; generation only nearby. Numeric limits remain finite in practice.
- [ ] Renderer profiles OpenGL Compatibility and Vulkan Mobile on Radeon Ryzen 5500U, Android; inspect .renderer/.perf, avoid 20 FPS→severe stutter in Goblin zone. Record p50/p95/worst frame, main/worker time, draw calls, memory, section churn. Retain dual-renderer lighting, adaptive distance, LOD vegetation/curtains/haze, shader/cutaway culling, packed/compressed meshes, native batching where measured. No default force-lock camera; optional GM controls. Reuse renderer labs not ship them.
- [ ] Android native crash evidence libgodot_android.so and libvoxel.android.editor.arm64.so, repeated instruction address; symbolicate exact build, preserve startup traces and crash logs. Previous flat-screen graphic gate failed despite process survival. Test on actual Android ARM64 with correct UI, repeat launches, resume, no native crash, correct first frame. No unverified Alpha.

## E. Gardening, path and ecosystem [P1/P2]
- [ ] Recover yesterday's garden tiles dry/moist and 0.9 path top, Gardening Bench recipe/registration, hoe (3 wood+2 stone), herb/berry seeds x2 and bag/weight. Actual hoe equip/use, soil occupancy/collision, drag selectable span of land (including at distance if safe), autotile connected edges and moisture, seed planting, procedural crops/saplings and growth, watering/harvest/regrowth, persistent state and protections. Garden bench must be a real reachable station in original camp, not castle-only. Test save/reload, grow and harvest; no instant remote grief.
- [ ] Block trees break per block; prop trees original harvest system, future Hytale-like toppling then collectible blocks, planted saplings procedural, canopy occlusion, LOD suppression on harvest. Don't conflate both tree kinds.
- [ ] Ocean boids fish, fishing rings, boat/trinket concept, rowboat/ripple effects: planning/optional after original swimming/fishing restored. Replace boar with approved Cube World pack only after asset licensing/import/animation reviewed.

## F. GM and deferred creator/asset planning [P1/P2]
Existing useful GM controls may be consolidated. WorldEdit expansion, Creator Studio, standalone construction tools, asset editors and marketplace are reference-only for the immediate core integration; preserve the work without spending this session on them.
- [ ] Restore .tp X Z (map-click teleport only if already part of the accepted map; no new map interaction), .mountain/.goblins/.city/.cyclops, .mine status, .perf/.renderer, .cam/.camera lock/unlock, speed 5x cap, fly/noclip. Autocomplete and new mobile admin menu remain deferred if they change HUD. GM gated, normal play no dependence. Verify actual syntax.
- [ ] WorldEdit pos1 red/pos2 blue, translucent blue selection volume lighter between, percent material syntax and concatenation, block IDs small grey tooltip on Shift, Editing command category. Preview, limits, undo or recover checkpoint, no destructive production edits. Exact coordinate and selected-cell validation.
- [ ] Flatland Creator Studio as developer/optional creative tool, physical construction and select/export prefab → registry → load into normal world/WFC/settlement. Preserve material IDs, pivots, local coordinate origin, rotations, collision, metadata and version. Recover native creator editing. Castle/prefab references and original world identity remain distinct.
- [ ] Weapon editor with invisible grip/hand-joint marker; held tool/weapon previews; import/export Blockbench models, props and prefab metadata. Modular character architecture: independent limbs/feet, stable bone hierarchy, hand/back/belt/head attachments, toggle hair, interchangeable heads, humanoid/nonhumanoid races, procedural equipment and armor, naming conventions and Godot animation compatibility. Import prior Modular Character Architecture page/reference image. Advanced character/animation editor later, do not block playable game.
- [ ] Mod/asset store idea: JSON asset registry/editor, packs, ZIP mods, textures/models/maps/server hosting, self-hosted servers/server list, local single-player server architecture, faction claims/PvP portals/guild housing. Research/reference only unless explicitly implemented, not five-hour MVP gate.

## G. Source anchors for import
codexbackup-pointend-november a1bd9ae (authoritative recovered playtest); alpha 6e3fcda (earlier reference/audit boundary); automatic-mine-renewal 16eb2e9 / 9a9e780; wfc-dual-renderer-support a1bd9ae; consolidated-playtest 14bfa1b; wip/playable-world-integration 2cbeb9f; continuous-world-integration 275aa8a; world-engine-consolidation 91961b8 (shader d9eb86b); physical-underground-city ae5d2d7 / ef9db2f; skeletal-city-mountain 2ca06fb; terrain-aware-city-lab 0440b45; goblin-faction-prototype 29789d5; goblin-faction-asset-integration 8634458; goblin-city-population d86f4bb; goblin-mine-builders c8abc89; distant-terrain-lod-handoff e0ae1fb; infinite-world-generation f3f60c0; fractal-natural-cave-entrances 59ae9c1; isometric-interior-camera efa7db4; bags-carry-weight-camera-drag 9a60fb5; hud-topbar-touch-zones-camera-stability 7ca75eb; player-floating-notifications e4a2b37; voxel-tools-evaluation e1c9e39 / c8a52b8; native-creator-editing 80c5341; native-android-playtest a6ccdab; native-android-crash-diagnostics aa59662; native-outpost-06-crash-isolation 4fd5735; integration/native-voxel-lighting-dec01 f3d6689; outpost-classic-world-ui-restoration 9bd3297; fix/classic-surface-gameplay-parity dc4e50e (primary candidate, PR #178); reference-first-voxel-integration 8bb9aa5 (salvage only); recovery/pre-voxel-outpost-reference 3c5978d (isolated reference only). All feature names except explicitly prefixed live under feature/. Audit actual refs/PRs, not just these heads.

Original a1bd9ae playtest.ps1 environment: OUTPOST_GM_MODE=1, OUTPOST_CONTINENTAL_WORLD=1, OUTPOST_UNDERGROUND_CITY=1, OUTPOST_GOBLIN_ENCOUNTERS=1, OUTPOST_DISTANT_LOD=1, OUTPOST_LOD_VEGETATION=1, OUTPOST_LOD_CURTAINS=1, OUTPOST_LOD_HAZE=1, OUTPOST_PLAYABLE_WORLD=0. Optional profile switches RegionBatching, AsyncLod, CameraLod, PackedMesh, LowCostTerrain, SectionVisibility, VertexCompression, NativeMesher, AdaptiveDistance, GraphicsProfile, TargetFps, RenderScale, ShadowAtlas, CutawayCulling, ScreenOcclusion, GameplayCamera, CompactShadows. Convert verified settings into supported game/export profiles; not blindly enable all. New launcher must launch actual title and support explicit GodotPath/isolated SaveSlot/PrintCommand, no deleted worktree path.

## Owner review questions
1. Castle decision resolved: optional purchasable upgrade through guide, original camp default; use new bench placements and preserve paths. Price/currency, footprint and placement safety remain open. No mandatory castle replacement. Exact path architecture guide filename must be recovered by branch/doc audit.
2. Ore fill: deterministic ore veins within solid rock vs special generated cavities? Do not fill walkable passages.
3. Regeneration: natural mountain/ore cooldown and repair, preserve player-built structures and intentional tunnels? Define allowed reset zones.
4. Any missing post-v1074 design threads or local-only Codex work? Attach/export to ledger. Do not mark inventory exhaustive until owner reviews.
