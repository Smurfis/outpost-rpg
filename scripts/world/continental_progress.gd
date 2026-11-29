extends RefCounted
## Experimental continental progress only. Inventory, XP and resource state
## share a checkpoint. Ordinary Outpost progress remains unchanged.
static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path))!=OK: return {}
	var raw: Variant = parser.data
	if not raw is Dictionary or int(raw.get("version",0)) not in [2,3,4,5] or not raw.get("inventory") is Dictionary: return {}
	return raw

static func load_progress(path: String) -> Dictionary:
	var main := _read(path)
	if not main.is_empty(): return main
	return _read(path+".bak")

static func save_progress(path: String,data: Dictionary) -> bool:
	if not path.begins_with("user://"): return false
	var main := _read(path)
	var backup := _read(path+".bak")
	if (FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")) and main.is_empty() and backup.is_empty(): return false
	var absolute := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())!=OK: return false
	var temp := path+".tmp"
	var payload := JSON.stringify(data)
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file==null: return false
	file.store_string(payload)
	file.flush()
	file.close()
	# Read back the exact bytes; do not depend on backend-specific
	# FileAccess.get_error() semantics after flushing a write-only file.
	if FileAccess.get_file_as_string(temp)!=payload or _read(temp).is_empty():
		push_warning("Continental checkpoint temporary file verification failed")
		return false
	# Refresh backup only from a readable main. Never replace a valid
	# backup with a corrupt main. Keep all operations in one directory.
	if not main.is_empty():
		var backup_temp := path+".bak.tmp"
		if DirAccess.copy_absolute(absolute,ProjectSettings.globalize_path(backup_temp))!=OK: return false
		if _read(backup_temp).is_empty(): return false
		var backup_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(backup_temp),absolute+".bak")
		if backup_error!=OK:
			push_warning("Continental checkpoint backup rename failed: %s" % error_string(backup_error))
			return false
	var replace_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),absolute)
	if replace_error!=OK:
		push_warning("Continental checkpoint replacement failed: %s" % error_string(replace_error))
		return false
	return true
