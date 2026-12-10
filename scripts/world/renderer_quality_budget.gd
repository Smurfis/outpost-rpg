extends RefCounted
## Explicit quality controls. 3D resolution never changes the viewport's
## logical size, camera projection, input coordinates, or physics.
const SCALES=[50,67,75,85,90,95,100]
const ATLASES=[1024,2048,4096]
const ATLAS_META="outpost_requested_shadow_atlas"

static func set_scale(viewport: Viewport,percent: int) -> bool:
	if not is_instance_valid(viewport) or percent not in SCALES: return false
	viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=float(percent)/100.0
	return true

static func default_atlas() -> int:
	return int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))

## RenderingServer has a setter but no atlas-size getter. Report requested
## setting, not a claimed measured GPU allocation. Preserve project depth.
static func set_atlas(viewport: Viewport,size: int) -> bool:
	if not is_instance_valid(viewport) or (size!=0 and size not in ATLASES): return false
	var requested:=default_atlas() if size==0 else size
	if requested<=0: return false
	var depth16:=bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits"))
	RenderingServer.directional_shadow_atlas_set_size(requested,depth16)
	if size==0: viewport.remove_meta(ATLAS_META)
	else: viewport.set_meta(ATLAS_META,size)
	return true

static func atlas_request(viewport: Viewport) -> int:
	return int(viewport.get_meta(ATLAS_META,0))

static func configure(viewport: Viewport) -> void:
	var scale:=OS.get_environment("OUTPOST_RENDER_SCALE")
	if scale.is_valid_int(): set_scale(viewport,scale.to_int())
	var atlas:=OS.get_environment("OUTPOST_SHADOW_ATLAS")
	if atlas.is_valid_int() and atlas.to_int()!=0: set_atlas(viewport,atlas.to_int())

static func status(viewport: Viewport) -> String:
	var atlas:=atlas_request(viewport)
	return "3D scale %d%% | directional shadow atlas %s" % [roundi(viewport.scaling_3d_scale*100.0),str(atlas) if atlas!=0 else "project default (%d)"%default_atlas()]

## Per-viewport render counts, unlike engine-global totals which also
## include the minimap. Some renderer implementations report zero for
## unsupported counters; these are not GPU timing measurements.
static func pass_counts(viewport: Viewport) -> Dictionary:
	return {
		"visible_draws":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_draws":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"canvas_draws":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"visible_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	}
