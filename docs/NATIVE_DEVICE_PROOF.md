# Native device proof build 02

The user screenshot showed legacy Coastal Fields, legacy rectangle portal and
HUD, not the native scene. Previous unified APK's embedded project.binary
was inspected and contains the expected native title path and separate
com.fivestarinteractive.outpost.voxel.unified ID; the installed app identity
has not been confirmed. Do not assume the user's installation or overwrite
Alpha.

This build is deliberately labeled Outpost Native 02, separate package
com.fivestarinteractive.outpost.voxel.native02. It bypasses the title for
this diagnostic build, directly opens City native terrain, enables hub,
water, telemetry and mobile touch. Persistent identity banner reports
protected Outpost vs editable wilderness. The latest gold oval portals,
coloured stars, confirmation modal and channel are included from 5c2e91e
(all four checks passed). Water remains session-local.

CI exercises the configured main_scene and real native placement, journal
commit, breaking and water outside the hub before export; then verifies APK
embedded startup scene, package ID and portal assets. Actual Android device
execution remains a separate check. No changes to Alpha, main, stable or
the original unified branch. The title screen is retained in source and
can be restored after confirming the correct native build on the device.
