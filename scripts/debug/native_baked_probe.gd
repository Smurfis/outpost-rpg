extends RefCounted
## Diagnostic only. Exact seed 64012 geometry, finite streamed region.
const SOURCE:="res://data/native06_seed64012.sqlite"
const DIGEST:="res://data/native06_seed64012.sha256"
const MIN_BLOCK:=Vector3i(-3,-4,-4)
const MAX_BLOCK:=Vector3i(11,4,4)
const EDGE:=16
const MIN_VOXEL:=MIN_BLOCK*EDGE
const MAX_VOXEL:=MAX_BLOCK*EDGE
const BOUNDS:=AABB(Vector3(MIN_VOXEL),Vector3(MAX_VOXEL-MIN_VOXEL))

static func enabled()->bool:
	return OS.has_feature("voxel_baked_probe") or "--native-baked-probe" in OS.get_cmdline_user_args()

static func admits(at:Vector3)->bool:
	return BOUNDS.grow(-2.0).has_point(at)

static func copy_seed(destination:String)->String:
	if FileAccess.file_exists(destination):
		return ""
	if not FileAccess.file_exists(SOURCE) or not FileAccess.file_exists(DIGEST):
		return "Prebaked diagnostic seed missing"
	var manifest:=FileAccess.get_file_as_string(DIGEST).strip_edges()
	if manifest.length()!=64 or FileAccess.get_sha256(SOURCE)!=manifest:
		return "Prebaked diagnostic seed checksum mismatch"
	var temp:=destination+".seed-tmp"
	var source:=FileAccess.open(SOURCE,FileAccess.READ)
	var target:=FileAccess.open(temp,FileAccess.WRITE)
	if source==null or target==null:
		return "Could not open seed or local copy"
	while source.get_position()<source.get_length():
		var bytes:=source.get_buffer(65536)
		if bytes.is_empty():
			return "Seed copy read failed"
		target.store_buffer(bytes)
	target.flush()
	target.close()
	source.close()
	if FileAccess.get_sha256(temp)!=manifest:
		return "Local seed checksum mismatch"
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(destination))!=OK:
		return "Could not publish local seed"
	return ""
