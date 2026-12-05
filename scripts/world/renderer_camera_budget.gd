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

## CODEX REVIEW: candidate bias values, not calibrated measurements.
## Increase normal bias before increasing depth bias aggressively. Keep
## all shadow enable/budget, light energy and cascade settings untouched.
## Compare with default at the same position and time on GL/Vulkan.
static func apply_shadow_bias(sun:DirectionalLight3D,profile:String)->bool:
	if not is_instance_valid(sun): return false
	match profile:
		"default":
			sun.shadow_bias=0.1
			sun.shadow_normal_bias=2.0
		"balanced":
			sun.shadow_bias=0.15
			sun.shadow_normal_bias=2.5
		"normal":
			sun.shadow_bias=0.1
			sun.shadow_normal_bias=3.0
		"strong":
			sun.shadow_bias=0.25
			sun.shadow_normal_bias=3.5
		_: return false
	return true

static func shadow_bias_status(sun:DirectionalLight3D)->String:
	if not is_instance_valid(sun): return "Sunlight unavailable."
	return "Sun shadow bias %.2f / normal %.2f; shadows %s" % [sun.shadow_bias,sun.shadow_normal_bias,"on" if sun.shadow_enabled else "off"]
