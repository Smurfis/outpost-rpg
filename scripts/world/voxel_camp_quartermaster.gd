extends Node3D
## A small animated modular humanoid, not a legacy world controller.
const ART=preload("res://scripts/voxel/voxel_character.gd")
var visual: Node3D
var head: Node3D
var arm: Node3D
var nameplate: Label3D
var elapsed:=0.0
var player: Node3D
var state:=0

func setup(hero: Node3D) -> void:
	player=hero
	visual=Node3D.new()
	add_child(visual)
	visual.scale=Vector3.ONE*0.68
	visual.add_child(ART.create_part("adventurer_torso"))
	head=ART.create_part("adventurer_head")
	head.position=Vector3(0,1.89,-0.035)
	visual.add_child(head)
	for side in [-1,1]:
		var leg:=ART.create_part("adventurer_leg")
		leg.position=Vector3(float(side)*0.245,0.82,0)
		visual.add_child(leg)
		var limb:=ART.create_part("adventurer_arm")
		limb.position=Vector3(float(side)*0.64,1.58,0)
		visual.add_child(limb)
		if side==1:
			arm=limb
	# Reuse the actual modular cape instead of the old guide's block hat.
	var cape:=ART.create_part("cloth_cloak")
	cape.position=Vector3(0,1.62,0.34)
	visual.add_child(cape)
	nameplate=Label3D.new()
	nameplate.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	nameplate.position=Vector3.UP*1.95
	nameplate.font_size=32
	nameplate.pixel_size=0.006
	nameplate.outline_size=8
	add_child(nameplate)
	update_quest(0)

func update_quest(value: int) -> void:
	state=value
	if is_instance_valid(nameplate):
		nameplate.text=("!  " if state==0 else "?  " if state==2 else "")+"Quartermaster"
		nameplate.modulate=Color("#f4d78e") if state in [0,2] else Color("#e1e5d8")

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var diff:=player.global_position-global_position
	visible=diff.length_squared()<32.0*32.0
	if not visible:
		return
	elapsed+=delta
	if diff.length_squared()<7.0*7.0:
		var heading:=atan2(-diff.x,-diff.z)
		visual.rotation.y=lerp_angle(visual.rotation.y,heading,1.0-exp(-delta*7.0))
	head.rotation.y=sin(elapsed*0.8)*0.10
	arm.rotation.x=sin(elapsed*1.4)*0.055
