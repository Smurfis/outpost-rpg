extends RefCounted
## Versioned, crash-recoverable sparse voxel edits. Exact integer addresses
## are JSON strings; Godot JSON numbers cannot safely carry distant int64s.
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const SCHEMA := 1

static func _integer(text: Variant) -> bool:
	if not text is String or text.is_empty() or text.length() > 20:
		return false
	var first := 1 if text.begins_with("-") else 0
	if first == text.length():
		return false
	for i in range(first, text.length()):
		if text.unicode_at(i) < 48 or text.unicode_at(i) > 57:
			return false
	return str(int(text)) == text # Also rejects leading zero and int64 overflow.

static func _read_file(path: String, world_seed: int, generator_version: int) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "reason": "missing"}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"ok": false, "reason": "invalid envelope"}
	var outer: Variant = parser.data
	if not outer is Dictionary or not outer.has("payload") or not outer.has("sha256"):
		return {"ok": false, "reason": "invalid envelope"}
	if not outer["payload"] is String or not outer["sha256"] is String or (outer["payload"] as String).sha256_text() != outer["sha256"]:
		return {"ok": false, "reason": "checksum mismatch"}
	if parser.parse(outer["payload"]) != OK:
		return {"ok": false, "reason": "invalid payload"}
	var body: Variant = parser.data
	if not body is Dictionary or not (body.get("schema") is int or body.get("schema") is float) or body["schema"] != SCHEMA:
		return {"ok": false, "reason": "schema mismatch"}
	if not _integer(body.get("world_seed")) or not _integer(body.get("generator_version")):
		return {"ok": false, "reason": "invalid identity"}
	if int(body["world_seed"]) != world_seed or int(body["generator_version"]) != generator_version:
		return {"ok": false, "reason": "world or generator mismatch"}
	if not body.get("edits") is Array:
		return {"ok": false, "reason": "invalid edits"}
	var decoded: Array = []
	for record in body["edits"]:
		if not record is Array or record.size() != 5:
			return {"ok": false, "reason": "invalid record"}
		var values: Array = []
		for field in record:
			if not _integer(field):
				return {"ok": false, "reason": "invalid integer"}
			values.append(int(field))
		decoded.append(values)
	# The store's atomic loader performs duplicate, index and palette checks.
	var validator := STORE.new()
	if not validator.load_edits(decoded):
		return {"ok": false, "reason": "invalid voxel edits"}
	return {"ok": true, "edits": decoded}

static func load_into(path: String, store: STORE, world_seed: int, generator_version: int) -> Dictionary:
	var main := _read_file(path, world_seed, generator_version)
	if bool(main.get("ok", false)):
		return {"ok": store.load_edits(main["edits"]), "source": "main"}
	var backup := _read_file(path + ".bak", world_seed, generator_version)
	if bool(backup.get("ok", false)):
		return {"ok": store.load_edits(backup["edits"]), "source": "backup"}
	return {"ok": false, "reason": str(main.get("reason", "invalid")), "backup_reason": str(backup.get("reason", "missing"))}

static func save(path: String, store: STORE, world_seed: int, generator_version: int) -> bool:
	if FileAccess.file_exists(path) and not bool(_read_file(path, world_seed, generator_version).get("ok", false)):
		return false # Never overwrite a corrupt or wrong-world record.
	var rows: Array = []
	for record: Array in store.serialise_edits():
		rows.append([str(record[0]), str(record[1]), str(record[2]), str(record[3]), str(record[4])])
	var payload := JSON.stringify({"schema": SCHEMA, "world_seed": str(world_seed), "generator_version": str(generator_version), "edits": rows})
	var envelope := JSON.stringify({"payload": payload, "sha256": payload.sha256_text()})
	var absolute := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir()) != OK:
		return false
	var temporary := absolute + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(envelope)
	file.flush()
	file.close()
	if FileAccess.file_exists(absolute):
		if FileAccess.file_exists(absolute + ".bak") and DirAccess.remove_absolute(absolute + ".bak") != OK:
			return false
		if DirAccess.rename_absolute(absolute, absolute + ".bak") != OK:
			return false
	if DirAccess.rename_absolute(temporary, absolute) != OK:
		if not FileAccess.file_exists(absolute) and FileAccess.file_exists(absolute + ".bak"):
			DirAccess.rename_absolute(absolute + ".bak", absolute)
		return false
	return true
