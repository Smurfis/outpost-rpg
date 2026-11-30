extends SceneTree
const P=preload("res://scripts/world/renderer_floor_policy.gd")
const A=preload("res://scripts/debug/renderer_floor_audit.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var focus:=Vector2.ZERO
	for d: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		var raised:=Vector3(d.x*2,1,d.y*2)
		check(not P.hides(raised,Vector3.UP,0.0,focus,d),"Raised stair top must survive")
		check(P.hides(raised,Vector3.FORWARD,0.0,focus,d),"Foreground wall still clipped")
		check(P.hides(raised+Vector3.UP*2,Vector3.UP,0.0,focus,d),"Global ceiling still clipped")
		check(not P.hides(-raised+Vector3.UP*2,Vector3.FORWARD,0.0,focus,d),"Rear context survives")
	check(A.triangle_support(Vector3(0.5,1,0.5),Vector3(0,1,0),Vector3(1,1,0),Vector3(0,1,1)),"Upward triangle")
	check(not A.triangle_support(Vector3(0.5,1,0.5),Vector3(0,1,0),Vector3(0,1,1),Vector3(1,1,0)),"Downward triangle")
	check(not A.triangle_support(Vector3(2,1,2),Vector3(0,1,0),Vector3(1,1,0),Vector3(0,1,1)),"Outside triangle")
	print("RENDERER FLOOR POLICY RESULT: %d failures"%failures)
	quit(1 if failures else 0)
