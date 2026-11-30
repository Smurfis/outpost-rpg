# Voxel engine research notes — 30 November 2026

User-supplied research ideas for Outpost. These are candidates for measurement,
not verified performance claims or an instruction to replace Voxel Tools.
Preserve the working native extension baseline and existing game branches.

## Chunking, streaming and LOD

- Evaluate 64×64×64 logical voxel chunks, stacked vertically, with a bounded
  load/unload radius around the player, prefetch and retention hysteresis.
- Compare 16, 32 and 64 mesh/data partitions independently. A 64³ chunk is
  262,144 cells; larger rebuilds and collider publication may be costly for
  frequent edits on mobile. Do not assume the logical chunk, mesh chunk and
  collision chunk must have the same size.
- Investigate multi-level distance LOD with doubled block size per level.
  Keep near editable terrain authoritative; coarse far meshes must not own
  collision or hide underground floors. Address LOD seams and transition
  consistency. The existing isometric camera permits a limited visible radius.

## Meshing and rendering

- Retain greedy meshing as a candidate; compare existing Outpost native C++
  greedy kernel, stock Voxel Tools block mesher and binary greedy meshing v2
  (research lead: tantan). Use occupancy bitsets and bitwise face masks rather
  than scanning every exposed face individually where suitable.
- User research lead: Ethan Gore's proposed single oversized triangle covering
  a rectangle, with the excess clipped/discarded. Investigate exact technique
  before adopting. Fewer submitted triangles may cost additional rasterization,
  fragment work, clipping and picking/physics complexity. Standard two-triangle
  quads remain the baseline; do not alter collision geometry for this experiment.
- Compare face count, triangles, memory, build/publication latency, GPU time,
  edits, AO, material boundaries and actual Radeon/Android frame times.

## Generation pipeline

- Generate shared heightmap and biome information in a deterministic prepass,
  then vertically stacked chunks consume it. Plan large cross-chunk structures
  from the heightmap and terrain suitability rather than independently placing
  pieces per chunk.
- Publish immutable structure descriptors into a thread-safe spatial index,
  keyed by world seed and region, with stable ownership and overlap rules.
  Worker jobs read intersecting descriptors and generate local blocks, avoiding
  duplicate buildings and order-dependent results. Apply persisted edits last.
- Consider contiguous flat 3D arrays, native std::fill for uniform regions,
  and reusable patterns for ore deposits/structures. Benchmark layouts,
  allocation and cache behavior. Godot scene/physics publication must remain
  thread-safe and appropriately budgeted on the main thread.
- For volumetric caves, evaluate a coarse 3D noise lattice with trilinear
  interpolation; test cave continuity at all chunk borders, narrow tunnels,
  entrances, topology and deterministic sampling. Compare direct sampling.

## Compact flags

Investigate separate packed bit masks for collision/solid occupancy, shadow
occlusion and water occupancy. Keep distinct semantics (e.g. glass, water,
ramps); masks are derived caches unless explicitly part of the authoritative
block format. Invalidate all affected masks on edits, including neighboring
chunk faces. At 64³, a one-bit mask is 32 KiB; three are 96 KiB before metadata.

## Research links and acceptance

- Finding-Fortune/Binary-Cellular-Automata:
  https://github.com/Finding-Fortune/Binary-Cellular-Automata
  (user-provided reference, not yet inspected; verify license and applicability).
- Binary greedy meshing v2 and tantan's implementation: locate exact upstream
  repositories, verify license and reproduce relevant benchmarks before porting.
- Ethan Gore single-triangle idea: locate exact source and validate geometry.

The suggested ~4× speedup is an unverified research hypothesis, not a measured
Outpost result. Benchmark each optimization separately with fixed seeds,
identical view distances, output parity, warm/cold runs, p50/p95/p99 timings,
peak memory and both renderers. Include repeated block edits and cross-chunk
structures. Prioritize stable gameplay integration and persistence; do not
fork/replace native meshing or change default chunk sizes based solely on notes.

## Additional user research notes — merged solids and lower-resolution water

- Investigate combining adjacent compatible voxels into larger render regions,
  reducing triangle counts through greedy meshing or coalesced cuboid surfaces.
  Keep the individual voxel cells authoritative for edits, materials and
  persistence. On destruction/placement invalidate and rebuild only affected
  mesh partitions and neighboring boundary faces; do not literally replace
  individual block state with one giant indestructible block. Consider whether
  merged collision shapes help separately, preserving exact picking and
  physical support. Benchmark edit latency, rebuild cost and visual parity.
- Investigate lower-fidelity/coarser water representation to make flowing
  water practical. Keep fluid state/simulation separate from opaque solid
  mesh grouping; consider coarse simulation cells or discrete fluid levels
  with a lightweight surface mesh. Compare water resolution near players
  versus distance, flow continuity across chunks, conservation, shoreline
  behavior, solid edits, swimming/collision and rendering cost. No chosen
  resolution or fluid algorithm yet.

Both are research candidates only, not requests to change renderer or water
behavior in the current integration milestone.
