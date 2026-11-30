extends SceneTree
const LAB=preload("res://scripts/debug/gpu_visibility_lab.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var method:=RenderingServer.get_current_rendering_method()
	var expected:=OS.get_environment("OUTPOST_EXPECT_RENDERER")
	if not expected.is_empty(): check(method==expected,"Renderer fallback")
	var planes: Array[Vector4]=[Vector4(1,0,0,16),Vector4(-1,0,0,16),Vector4(0,1,0,8),Vector4(0,-1,0,8),Vector4(0,0,1,16),Vector4(0,0,-1,16)]
	for count: int in [32,112,4096]:
		var bounds: Array[AABB]=[AABB(Vector3(-17,0,0),Vector3.ONE),AABB(Vector3(17,0,0),Vector3.ONE),AABB(Vector3.ZERO,Vector3.ONE)]
		for i in range(3,count):
			var p:=Vector3((i*13)%81-40,(i*11)%27-13,(i*17)%83-41)
			bounds.append(AABB(p,Vector3(1+(i%5),2,3)))
		var started:=Time.get_ticks_usec()
		var cpu:=LAB.cpu(bounds,planes)
		var cpu_usec:=Time.get_ticks_usec()-started
		check(cpu[0]==1 and cpu[1]==0 and cpu[2]==1,"CPU boundary classification")
		var result:=LAB.experiment(bounds,planes)
		check(result.flags==cpu,"GPU/CPU visibility mismatch")
		if method=="mobile": check(result.gpu,"Vulkan compute did not execute: "+str(result.get("reason","")))
		if method=="gl_compatibility": check(not result.gpu,"GL should use CPU fallback")
		print("GPU VISIBILITY LAB count=%d gpu=%s cpu_us=%d setup_us=%d dispatch_roundtrip_us=%d" % [count,result.gpu,cpu_usec,result.get("setup_usec",0),result.get("wall_usec",0)])
	print("GPU VISIBILITY LAB RESULT: %d failures" % failures)
	quit(1 if failures else 0)
