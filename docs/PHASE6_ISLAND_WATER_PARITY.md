# Original island water and swimming integration — regional ownership part 6

Base ad3379b0, native cave population. Branch feature/phase6-island-water-parity.

## Implementation
- 3f138537: native island sea classifier, preserving fractional original sea plane -2.82. Open original coastal column with ready actual air to the sea plane and above is wet; solid/above-sea dry; missing, roofed or below-land air unknown. Actual support/feet/head determine a bounded shore step. Dry cave source proof includes full protected apron.
- 5cc18151: attached world routes owned island water queries independently of cave rendering flags, checking current native collision, topology and column admission. Original ocean stays visual authority; mainland water mesh builder skips island sections.
- be21a21a / bef6c3f4: original swimmer uses native water state, waits without gravity or oxygen change when feet unclassified, pauses oxygen when head unknown, samples actual native shore support and does not use legacy deep-ocean rescue teleport in owned terrain. Existing legacy island and mainland swim paths retained.
- f1e77382 / bb971b68: dry source proof required at cave staging and readiness for original/private sources. Existing native island edit policy remains above sea buffer and excludes cave columns/nearby cave or wet surface; no new submerged editing.
- 1e6c6aee / 6cf4448c: focused classifier/shore fixture and integrated acceptance runner.

## Limits and acceptance
All uncompiled/unrun here. The fixture is a synthetic occupancy policy test, not actual live swimming acceptance. Unknown water deliberately pauses movement rather than guessing flood connectivity; check that actual native column admission can recover without stalling. Original animated ocean/coastal foam/shallow water shader and fishing not redesigned or verified visually. Need actual native/legacy coastal seam traversal, wet sand, shallow-to-dry step, oxygen/drowning, respawn and floating origin, no duplicate ocean surfaces, unchanged fishing/shore visuals and current terrain edit/save checks. Test missing section recovery and unknown wet cells; do not turn unknown into dry by default. Initial cave policy is dry only, not connected island flooding, below-sea excavation or sealed wet caves. Mainland connected-water path unchanged. Existing dry-region construction guard stays in effect. Cave writer and startup activation remain deliberately blocked pending real population, water and presentation acceptance.

Next: implement guarded durable cave promotion with explicit developer-only activation, actual candidate ledger and closed recovery barriers; validate original source/worker/roof/collision/props/encounter and water contracts at commit and restart, preserve existing mine renewal and save history. Do not claim runtime acceptance until actual Godot tests pass. Codex may refine/optimise. No protected branch changes.
