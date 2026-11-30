extends RefCounted
## Fixed-pitch gameplay camera budget, independent of physical streaming.
## Developer mode preserves existing orbit and far distance.
const GAMEPLAY_SIZE:=19.0
const GAMEPLAY_FAR:=72.0
const DEVELOPER_FAR:=120.0
const GAMEPLAY_YAW:=0.7044940642422177
static func apply(camera: Camera3D,gameplay: bool) -> void:
	if gameplay:
		camera.size=GAMEPLAY_SIZE
		camera.far=GAMEPLAY_FAR
	else:
		camera.far=DEVELOPER_FAR

static func apply_sun(sun: DirectionalLight3D,compact: bool) -> void:
	if not compact: return
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1=0.45
	sun.directional_shadow_max_distance=GAMEPLAY_FAR
	sun.directional_shadow_fade_start=0.85
