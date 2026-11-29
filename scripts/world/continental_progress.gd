extends RefCounted
## Experimental continental progress only. The ordinary Outpost save path
## and format are unchanged. Inventory, XP and harvest state share one file.
## A verified prior checkpoint remains available if replacement fails.
static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary or raw.get("version",0) not in [2,3,4,5] or not raw.get("inventory") is Dictionary: return {}
	return raw

static func load_progress(path: String) -> Dictionary:
	var main := _read(path)
	if not main.is_empty(): return main
	return _read(path+".bak")

static func save_progress(path: String,data: Dictionary) -> bool:
	if not path.begins_with("user://"): return false
	var absolute := ProjectSettings.globalize_path(path)
	var main := _read(path)
	var backup := _read(path+".bak")
	if (FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")) and main.is_empty() and backup.is_empty(): return false
	var temp := absolute+".tmp"
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file==null: return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var write_ok := file.get_error()==OK
	file.close()
	if not write_ok or _read(temp).is_empty(): return false
	# Refresh backup from a validated main only. Keep an existing good
	# backup intact when recovering from an unreadable main.
	if not main.is_empty():
		var backup_temp := absolute+".bak.tmp"
		if DirAccess.copy_absolute(absolute,backup_temp)!=OK: return false
		if _read(backup_temp).is_empty(): return false
		if DirAccess.rename_absolute(backup_temp,absolute+".bak")!=OK: return false
	return DirAccess.rename_absolute(temp,absolute)==OK
