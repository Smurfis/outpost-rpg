# Outpost World Lab voxel shading pass

This is the isolated `feature/world-engine-consolidation` World Lab. The live Fractal Island renderer and Alpha app are untouched.

## Run

```powershell
$env:APPDATA = Join-Path (Get-Location) '.test-appdata-shader-lab'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& 'C:\Users\smurf\Projects\outpost-rpg\.worktrees\godot-runtime\Godot_v4.7.2-stable_win64_console.exe' --path . --rendering-method gl_compatibility res://scenes/voxel_shader_lab.tscn
```

The lab builds actual 16-column terrain chunks and a city-mesher fixture from seed 64012. Select a biome and switch among baseline, face ramp, AO, regional colour and combined modes. The sliders tune gradient, contact, colour range, grain, tint and sun direction. Rotation, zoom, reset and preset export are available in the panel. The debug selector shows AO, normals or material IDs. Presets are written to isolated `user://voxel_shader_lab_preset.json`.

Automated matched captures:

```powershell
& 'C:\Users\smurf\Projects\outpost-rpg\.worktrees\godot-runtime\Godot_v4.7.2-stable_win64_console.exe' --path . --rendering-method gl_compatibility --resolution 1280x720 --script res://tests/voxel_shader_lab_capture.gd
```

## Technique and research

- [0fps voxel ambient occlusion](https://0fps.net/2013/07/03/ambient-occlusion-for-minecraft-like-worlds/) informed the two-side-plus-corner accessibility rule, greedy-lighting signature and diagonal selection. We sample in the plane outside each visible face. The four values are packed into two bits each during city meshing, then unpacked to vertex colour alpha. The face remains opaque because the shader uses alpha only as a data channel.
- [Godot spatial shader reference](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html) informed the attribute/varying contract and GL Compatibility material implementation. `UV2.x` carries the material profile; RGB remains the existing authored palette. A shared shader material avoids per-block instances.
- [MakerTech voxel data transfer](https://www.youtube.com/watch?v=AAuqkMlNJGI) was a research lead. This pass uses per-vertex attributes, avoiding a per-voxel shader lookup texture. The video was not used as a correctness source.
- The GameDev.net/Trove discussion and community colour comments in `OUTPOST_VOXEL_SHADER_HANDOVER.md` are visual leads, not evidence of Cube World's proprietary implementation.

Terrain height convention: a column of height `h` is solid at integer voxel Y values below `h`; the top surface is at Y=`h`, and AO tests occupancy at that height. City convention: a block at integer position `(x,y,z)` spans `[x,x+1] × [y,y+1] × [z,z+1]`; outside-face samples start at `block + normal`. Water does not shade terrain corners as opaque stone. A one-column terrain halo provides edge and diagonal samples. City edits dirty all touching sections, including diagonal AO neighbours.

## Visual iteration

1. The original local-cell shader produced repeated diagonal shading on every flat top. The first combined capture amplified that into a grid. The final candidate removes the top-face ramp and uses exact-coordinate regional palette fields instead; side faces keep a short vertical ramp.
2. Early chunk capture showed bright grass but little regional range. Four global field samples per chunk now provide a smooth, seed-stable painterly colour sweep at a cost much smaller than per-column noise sampling.
3. The city capture retains WFC/BSP structure and roads. Stone wall recesses show AO; exposed upper edges remain light. The AO debug capture confirms dark concave corners and white open faces. Back-face culling was enabled after inspecting the graphical city and forest captures; no missing exterior faces were observed.

The historical before captures are `artifacts/world_engine_consolidation/city-baseline.png` and `forest-baseline.png`. The new world captures and matched biome comparisons are under `artifacts/world_engine_consolidation/shader/`. Matched lab baseline images use the **new palette** with effects disabled; they isolate the shader contributions rather than restoring the old art direction. Captures were rendered in Godot 4.7.2 GL Compatibility at 1280×720 on AMD Radeon(TM) Graphics. Seeds 64012 and 64013 were captured. A physical Android display has not been checked.

## Measurements and limits

The forest load-and-capture fixture loads 49 chunks. On the same laptop, the pre-overhaul snapshot measured 45.5 ms average chunk generation, 61.1 ms maximum, 20.0/111.8/148.5 ms p50/p95/worst frame intervals, 53 draw calls and 4.5 MiB estimated vertex data. The final candidate measured 49.3–51.3 ms average chunk generation across two runs, 55.7–68.5 ms maximum, 20.0/119.4–125.0/144.4–147.6 ms frame intervals, 50–53 draw calls and 4.5 MiB estimated vertex data. These are loading-phase measurements, not steady-state FPS. AO increases city quads from 11,998 to 16,890 in seed 64012 because greedy merges preserve corner-lighting signatures. The extra CPU and geometry cost remains a performance limitation for large cities.

The lab shows the proposed material language; the source world preview still uses a height-column terrain renderer and a small 2×2 example. It is not evidence of finished dense continental scenery, dynamic shadows on Android, or the live Fractal Island camera. The forest and desert captures remain visually sparse because the expansion prototype's geometry is sparse or flat at those sampled positions. Additional art review on large landscapes and an on-device Android performance/colour check are needed before production adoption.
