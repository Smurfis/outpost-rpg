# City architecture and voxel gradient preview

Built on the WFC-derived infinite-world lab. The standalone City Lab defaults to Goblin. The global atlas retains biome generation, while deterministic eligible sites may select Goblin or Skeletal architecture; mountain sites retain Dwarven descent and receive matching city details. Skeletal is a new visual profile, not a new undead faction or AI system.

- WFC districts and BSP keep are unchanged. Style pass adds layered foundations, corner supports, recessed upper openings, roof trim (open interior for isometric visibility), simple residential/workshop/storage furnishings, striped market canopies and door approaches connected to existing road lots.
- Architecture is validated after detailing; an invalid detail pass rolls back to the original blocks. Existing road lot layout is retained; narrow connected streets are painted within reserved lots, with wider gate approaches and terrain shoulders. Door paving runs into the neighbouring street. This is not a new intercity road system.
- Shared spatial shader uses vertex palette and local block coordinates for soft repeated gradients and subtle procedural grain on merged faces. No texture atlas or per-block mesh subdivision. Terrain surfaces blend biome colours with temperature/moisture; cliff palettes distinguish soil, rock and sand.
- Styled edit overlays have separate identities, preserving existing unstyled saves. Old saves are not automatically migrated. Existing seven material IDs remain valid.
- New automated checks cover style determinism, unchanged WFC sockets, reachability and overlay isolation. CI and physical Android visual/performance checks remain required.
- No full roofs, animated occupants, functional shops, complete architecture grammar, global terrain carving, or live RPG integration in this pass.

## Next visual milestone
See [Codex voxel shader handover](OUTPOST_VOXEL_SHADER_HANDOVER.md) for the advanced gradient/AO and biome palette overhaul, including the known furnishing runtime error and verification gates.
