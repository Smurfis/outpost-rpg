# WFC dual-renderer playtest

Base: consolidated desktop playtest 14bfa1b2. One shared world/gameplay path; only startup rendering method and driver vary. No Android or release settings changed.

## Windows launch

Reuse the existing worktree and installed Godot binary.

```powershell
.\playtest.ps1 -Renderer OpenGL
.\playtest.ps1 -Renderer VulkanMobile
.\playtest.ps1 -Renderer VulkanForwardPlus
```

Optional -GodotPath selects the existing binary; -SaveSlot benchmark_gl selects an isolated disposable save root. Default retains the original .playtest-saves path. -PrintCommand prints the launch plan without starting Godot or creating directories. All three use identical existing continental, city, encounter and LOD flags. If Vulkan fails to start, explicitly relaunch OpenGL. Actual engine fallback may differ from the requested API; no blind auto-retry on gameplay failure.

Enter .renderer in GM chat to see actual backend, adapter, API, average frame interval (inverse reported FPS, not GPU time), primitives and reported VRAM. .perf retains existing process/physics/draw calls/section/NPC/batching diagnostics and adds actual renderer, average interval and primitives. Headless is explicitly marked, not evidence of GPU support.

## References and architectural choices

- Minecraft Java 26.2 documents optional Vulkan and fallback to OpenGL: https://www.minecraft.net/da-dk/article/minecraft-java-edition-26-2 . Keep explicit selection and known-good compatibility defaults.
- Hytale uses modular animated block models and documents OpenGL support: https://hytale.com/news/2025/12/an-introduction-to-making-models-for-hytale and https://hytale.com/news/2026/5/pre-release-patch-notes-update-6 . Keep shared meshes, textures, animation and attachment contracts independent of API.
- Wollay describes a Vulkan engine for Cube World Omega: https://wollay.com/2023/05/25/new-blog-and-new-project-cube-world-omega/ . Study compact world geometry, memory locality and procedural world presentation without replacing Godot.
- Trove lists OpenGL 3.2 or DirectX 10 in its official requirements: https://trovegame.com/game/faq/ . Treat scalable actor visibility, shared equipment/materials and bounded effects as Outpost design goals, not verified proprietary Trove algorithms.

## Validation gate

Compare OpenGL, Vulkan Mobile and Forward+ on the same machine with identical resolution, VSync/FPS cap, world seed, save checkpoint, camera orientation and lighting. Warm each run, visit .home, .mountain, .city, .goblins and .cyclops; wait for publication before sampling. Record .where, .renderer and .perf at each location; repeat the route to detect accumulation. Measure p50/p95/p99 frame times with a graphical profiler, not just instantaneous FPS. Inspect voxel surfaces/water, minimap, cutaway, picking, actor animation, combat warnings and collision. Check actual API (no silent fallback counted as Vulkan pass). Compare bounded visible sections/actors and stable process memory on repeat traversal. Separate device tests on Android, including thermal behavior, are required before changing defaults.

Next: inspect shaders for backend-dependent features; batch geometry and cull by section/room before any GPU compute; separate simulation and render visibility; consider renderer-specific material variants only where needed. Automatic player-facing settings/fallback and optional native/GPU optimizations remain deferred until hardware evidence. Do not create a new engine or duplicate world state.

Tests: tests/renderer_launcher.ps1 checks all launch plans and default save behavior; tests/renderer_probe.gd verifies read-only command and headless/GM gating. Neither proves graphical parity. No graphical or runtime test executed by this agent yet.

Further research and implementation: [Minecraft/Sodium-inspired renderer work](MINECRAFT_RENDERER_RESEARCH.md).
