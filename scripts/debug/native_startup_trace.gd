extends RefCounted
## Local-only diagnostics, bounded to startup. No device identifiers,
## player coordinates, save contents, network calls or permissions.
const PATH:="user://native_startup.txt"

static func begin()->void:
	var f:=FileAccess.open(PATH,FileAccess.WRITE)
	if f!=null:
		f.store_string("Outpost Native 06 startup\n"+OS.get_name()+" / "+RenderingServer.get_current_rendering_method()+"\n")
		f.flush()
	mark("loading screen entered")

static func mark(stage:String)->void:
	print("NATIVE BOOT: ",stage)
	var f:=FileAccess.open(PATH,FileAccess.READ_WRITE)
	if f==null:
		return
	if f.get_length()>8192:
		return
	f.seek_end()
	f.store_line("%s | %s | static %d MiB | video %d MiB"%[Time.get_datetime_string_from_system(),stage,int(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0),int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0)])
	f.flush()

static func previous()->String:
	if not FileAccess.file_exists(PATH):
		return ""
	var f:=FileAccess.open(PATH,FileAccess.READ)
	if f==null:
		return ""
	return f.get_buffer(mini(f.get_length(),8192)).get_string_from_utf8()
