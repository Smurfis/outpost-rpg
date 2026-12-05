extends Node3D
## Physical barriers for closed native-owned columns. Adjacent columns
## share one wall per edge; an open neighbour cannot remove a closed
## neighbour's wall. This is an explicit coordinator-owned node.
## CODEX REVIEW: profile shape count with many acquired regions and merge
## collinear walls if necessary. Keep all collision changes coordinated
## on the main physics boundary. Do not call from a physics query flush.
const SIZE:=16
const WALL_THICKNESS:=0.25
const WALL_HEIGHT:=256.0
var body:StaticBody3D
var owned:Dictionary={}
var closed:Dictionary={}
var edges:Dictionary={}
var removed_frames:Dictionary={}

static func _edge(col:Vector2i,side:int)->Vector3i:
	match side:
		0: return Vector3i(col.x,col.y,0) # north: spans x
		1: return Vector3i(col.x+1,col.y,1) # east: spans z
		2: return Vector3i(col.x,col.y+1,0)
		_: return Vector3i(col.x,col.y,1)

func configure(catalogue:Dictionary)->bool:
	if is_instance_valid(body) or not is_inside_tree() or catalogue.is_empty(): return false
	for col:Variant in catalogue:
		if not col is Vector2i: return false
	owned=catalogue.duplicate()
	body=StaticBody3D.new()
	body.name="ClosedNativeColumns"
	body.collision_layer=1
	body.collision_mask=0
	# Mark these as non-gameplay geometry for the picker.
	body.set_meta("visual_cut_edge",true)
	add_child(body)
	for col:Vector2i in owned:
		if not install(col): return false
	return true

func install(col:Vector2i)->bool:
	if not owned.has(col) or not is_instance_valid(body) or not body.is_inside_tree(): return false
	if closed.has(col): return true
	var frame:=Engine.get_physics_frames()
	for side:int in range(4):
		var edge:=_edge(col,side)
		if edges.has(edge):
			edges[edge].count+=1
			continue
		var shape:=BoxShape3D.new()
		var along_x:=edge.z==0
		shape.size=Vector3(float(SIZE)+WALL_THICKNESS,WALL_HEIGHT,WALL_THICKNESS) if along_x else Vector3(WALL_THICKNESS,WALL_HEIGHT,float(SIZE)+WALL_THICKNESS)
		var collision:=CollisionShape3D.new()
		collision.shape=shape
		collision.position=Vector3(float(edge.x*SIZE)+(SIZE*0.5 if along_x else 0.0),0.0,float(edge.y*SIZE)+(0.0 if along_x else SIZE*0.5))
		body.add_child(collision)
		edges[edge]={"shape":collision,"count":1}
	closed[col]=frame
	removed_frames.erase(col)
	return true

func barrier_ready(col:Vector2i)->bool:
	if not closed.has(col) or not is_instance_valid(body) or not body.is_inside_tree() or Engine.get_physics_frames()<=int(closed[col]): return false
	for side:int in range(4):
		var row:Dictionary=edges.get(_edge(col,side),{})
		var shape:Variant=row.get("shape")
		if row.is_empty() or int(row.count)<1 or not is_instance_valid(shape) or not shape.is_inside_tree() or shape.disabled or shape.shape==null: return false
	return true

func remove(col:Vector2i)->bool:
	if not barrier_ready(col): return false
	# Validate all claims before mutating any edge.
	for side:int in range(4):
		if int(edges[_edge(col,side)].count)<1: return false
	for side:int in range(4):
		var edge:=_edge(col,side)
		var row:Dictionary=edges[edge]
		row.count-=1
		if int(row.count)==0:
			var shape:CollisionShape3D=row.shape
			body.remove_child(shape)
			shape.queue_free()
			edges.erase(edge)
	closed.erase(col)
	removed_frames[col]=Engine.get_physics_frames()
	return true

## A column may still have walls claimed by other closed columns. That's
## intentional; "absent" means its own exclusive barrier claim is gone.
func absent(col:Vector2i)->bool:
	return owned.has(col) and not closed.has(col) and removed_frames.has(col) and Engine.get_physics_frames()>int(removed_frames[col]) and is_instance_valid(body) and body.is_inside_tree()

func stats()->Dictionary:
	return {"owned_columns":owned.size(),"closed_columns":closed.size(),"wall_shapes":edges.size()}
