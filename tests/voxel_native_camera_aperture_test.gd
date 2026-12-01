extends SceneTree
const APERTURE = preload("res://scripts/world/voxel_native_camera_aperture.gd")

func _initialize() -> void:
	var ok := true
	var player := Vector3(30,-21,0)
	var cut_y := -18.0
	var radius := APERTURE.ENTRY_RADIUS
	# Orthographic rays share a direction. Test both diagonal headings.
	for direction: Vector3 in [Vector3(-14,-18,-14).normalized(),Vector3(14,-18,-14).normalized()]:
		var center := APERTURE.plane_point(player,direction,cut_y)
		var plane := Vector3(center.x,cut_y,center.y)
		var above: Vector3 = plane-direction*20.0
		var outside: Vector3 = above+Vector3(radius+2.0,0,0)
		var floor_point: Vector3 = plane+direction*5.0
		ok=ok and APERTURE.plane_point(above,direction,cut_y).distance_to(center)<0.001
		ok=ok and APERTURE.hides(above,true,true,direction,cut_y,center,radius)
		ok=ok and not APERTURE.hides(outside,true,true,direction,cut_y,center,radius)
		ok=ok and not APERTURE.hides(floor_point,true,true,direction,cut_y,center,radius)
		ok=ok and not APERTURE.hides(above,false,true,direction,cut_y,center,radius)
		ok=ok and APERTURE.hides(outside,true,false,direction,cut_y,center,radius)
		var clipped := APERTURE.pick_origin(above,direction,true,true,cut_y,center,radius)
		ok=ok and clipped.y<cut_y and clipped.distance_to(plane)<0.01
		ok=ok and APERTURE.pick_origin(outside,direction,true,true,cut_y,center,radius)==outside
		ok=ok and APERTURE.pick_origin(floor_point,direction,true,true,cut_y,center,radius)==floor_point
		ok=ok and APERTURE.pick_origin(above,direction,false,true,cut_y,center,radius)==above
		ok=ok and APERTURE.pick_origin(above,Vector3.RIGHT,true,true,cut_y,center,radius)==above
		ok=ok and APERTURE.pick_origin(outside,direction,true,false,cut_y,center,radius).y<cut_y
	if not ok:
		push_error("VOXEL NATIVE CAMERA APERTURE TEST FAILED")
		quit(1)
		return
	print("VOXEL NATIVE CAMERA APERTURE TEST PASS")
	quit(0)
