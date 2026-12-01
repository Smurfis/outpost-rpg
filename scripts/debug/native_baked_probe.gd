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

## A mutable world must NOT match the original seed checksum after edits.
## Check the SQLite header only; leave all existing user data intact.
static func has_database_header(path:String)->bool:
	var db:=FileAccess.open(path,FileAccess.READ)
	if db==null or db.get_length()<100:
		return false
	return db.get_buffer(16)==PackedByteArray([83,81,76,105,116,101,32,102,111,114,109,97,116,32,51,0])

static func copy_seed(destination:String)->String:
	if FileAccess.file_exists(destination):
		if not has_database_header(destination):
			return "Existing terrain database is unreadable or truncated; preserved for recovery"
		return ""
	if not FileAccess.file_exists(SOURCE) or not FileAccess.file_exists(DIGEST):
		return "Prebaked diagnostic seed missing"
	var manifest:=FileAccess.get_file_as_string(DIGEST).strip_edges()
	if manifest.length()!=64 or FileAccess.get_sha256(SOURCE)!=manifest or not has_database_header(SOURCE):
		return "Prebaked diagnostic seed checksum or database header mismatch"
	var temp:=destination+".seed-tmp"
	var source:=FileAccess.open(SOURCE,FileAccess.READ)
	if source==null:
		return "Could not open diagnostic seed"
	var target:=FileAccess.open(temp,FileAccess.WRITE)
	if target==null:
		source.close()
		return "Could not open local seed copy"
	var copy_error:=""
	var remaining:=source.get_length()
	while remaining>0:
		var count:=mini(remaining,65536)
		var bytes:=source.get_buffer(count)
		if bytes.size()!=count:
			copy_error="Seed copy read failed"
			break
		if not target.store_buffer(bytes):
			copy_error="Seed copy write failed (check free storage)"
			break
		remaining-=count
	target.flush()
	if target.get_error()!=OK and copy_error.is_empty():
		copy_error="Seed copy flush failed"
	target.close()
	source.close()
	if copy_error.is_empty() and FileAccess.get_sha256(temp)!=manifest:
		copy_error="Local seed checksum mismatch"
	if copy_error.is_empty() and FileAccess.file_exists(destination):
		copy_error="A terrain database appeared during seed copy; preserved"
	if copy_error.is_empty() and DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(destination))!=OK:
		copy_error="Could not publish local seed"
	if not copy_error.is_empty():
		# Only remove this attempt's staging file, never the actual world.
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
	return copy_error
