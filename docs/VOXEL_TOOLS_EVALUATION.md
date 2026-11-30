# Voxel Tools evaluation — isolated first milestone

This branch preserves the recovered Outpost renderer (a1bd9ae). Source fork
https://github.com/Smurfis/godot_voxel is pinned at 4b29b078 as a submodule.
The initial runtime is the upstream v1.7x GDExtension, **not** a build of that
master revision. Do not attribute upstream binary results to our fork.

## Install locally (Windows, PowerShell)

Close Godot. In the evaluation worktree, fetch/pull the branch with --ff-only.
Download the official GDExtension archive from
https://github.com/Zylann/godot_voxel/releases/tag/v1.7x (not custom engine v1.7).
List asset names with:

    gh release view v1.7x --repo Zylann/godot_voxel --json assets --jq ".assets[].name"

Extract the extension archive into a temporary directory, inspect its contents,
then copy its addons/zylann.voxel folder into the project addons directory.
Verify addons/zylann.voxel/voxel.gdextension and the Windows x64 libraries exist.
Keep binaries local for now; do not stage the archive, addon or caches wholesale.
Record the exact asset name and SHA256 (Get-FileHash).
Create an empty third_party/.gdignore locally if it does not already exist,
so Godot does not import the source submodule's development project.
Open the project once in Godot to register/import the extension.
Upstream marks the GDExtension build as less tested than its module build.

## Run the isolated scene

Use the Godot 4.7.2 executable, not a new engine installation. In the editor
open res://scenes/voxel_tools_lab.tscn and run the current scene (F6).
Do not use F5: the project's existing main scene remains unchanged.

For explicit renderer selection from PowerShell, set $godot to your actual
Godot console executable path and use:

    & $godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 res://scenes/voxel_tools_lab.tscn
    & $godot --path . --rendering-method mobile --rendering-driver vulkan res://scenes/voxel_tools_lab.tscn

Run one instance at a time. The lab uses a separate SQLite database under
user://voxel_tools_lab/world_seed64012_v1.sqlite, not existing Outpost saves.

Controls:
- WASD relative to fixed orthographic camera; Space to jump.
- B toggles break/build mode; right mouse breaks the targeted block or places
  against its face. 1 and 2 select the block material.
- In build mode, double-tap Space while airborne to attempt an attached block
  beneath the character. Placement requires loaded cells, reach, adjacent
  support and player clearance. This is not yet a mobile input implementation.
- F5 saves; Escape or window close requests save and exit after the completion
  tracker finishes. Wait for the completion marker before reopening.

## Automated persistence check (two separate processes)

With the extension imported, use a fresh unique test slot (do not reuse a
previous write slot). Use a console executable and check each exit code.

    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    & $godot --headless --path . res://scenes/voxel_tools_lab.tscn -- "--voxel-lab-test=write" "--voxel-lab-slot=$slot"
    if ($LASTEXITCODE -ne 0) { throw "write failed" }
    & $godot --headless --path . res://scenes/voxel_tools_lab.tscn -- "--voxel-lab-test=read" "--voxel-lab-slot=$slot"
    if ($LASTEXITCODE -ne 0) { throw "read failed" }

Each process must emit VOXEL LAB TEST PASS (write/read respectively) and
VOXEL LAB SAVE COMPLETE, and exit zero. The fixture waits for an actual terrain
physics ray hit, edits two sentinels, verifies voxel values, waits for save
completion, and requires the same values after a fresh process. It is not a
crash-consistency or on-foot chunk unload test. Keep test saves isolated.

## Acceptance and next work

- [ ] Parse/import with no extension; existing main scene remains unaffected.
- [ ] Run two-process persistence test using official v1.7x Windows runtime.
- [ ] Verify GL and Vulkan visuals, floor collision, manual break/place,
      building underneath, movement over chunk seams, save and revisit.
- [ ] Compare stock block mesher versus existing Outpost greedy C++ kernel
      with identical voxel fixtures, face/material/AO parity, triangle count,
      end-to-end publication time and real Radeon frame times.
- [ ] Evaluate 16/32 mesh block sizes and bounded camera streaming; keep
      collision/simulation ownership independent of visibility.
- [ ] Add deterministic volumetric caves, prop and voxel trees, structural
      detachment, mobile building, and adapt the existing Outpost actor/camera.
- [ ] Evaluate Android build/export and device performance before integration.

The initial terrain uses a heightmap and two basic block materials, a placeholder
capsule controller, no survival inventory, no caves, and no existing city or
RPG integration. The test bounds are deliberately finite horizontally and
vertically; no large-world precision promise. Voxel Tools owns this lab's
terrain exclusively. No production streaming, shader, culling or save changes.

Runtime verification has not been performed in the chat environment, which
has no Godot executable or extension binary. This is an implementation
checkpoint, not a claim that the scene passes. No changes to the source fork
or existing Outpost release branches.
