# Player floating notifications

Base: consolidated desktop playtest, 14bfa1b. No release branch changes.

The existing HUD toast method routes ordinary feedback through a three-label pooled screen-space service. The service follows the local player via active camera projection; menu/no-camera feedback uses a plain screen-space fallback. The existing major announcement banner, zone titles and loot feed remain separate. Legacy message prefixes supply initial severity; new callers should use explicit error/warning methods. Gathering receipts now aggregate by resource ID. Experience gains and consumed-item healing now use the service; healing reports actual HP restored, not the advertised potion capacity. Existing combat damage numbers are deliberately left alone until their entity anchoring and pooling can be tested. No new autoload or terrain changes.

Validation: run Godot headless with --path . --script res://tests/player_floating_notifications.gd after editor import. Test desktop and Android visually: invalid build, bag full, repeated gathering, camera orbit/zoom, inventory modal, narrow screen and level-up announcement. Confirm the existing crafting and combat notifications remain visible and no overlay intercepts input. Headless and device verification have not been run in this connector session. Long wrapped messages and camera edge stacking need graphical review.
