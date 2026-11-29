extends SceneTree

const BATCH=preload("res://scripts/world/goblin_rigid_skin_batch.gd")
const EXPECTED := {
	"goblin-king": ["idle", "walk", "run", "attack", "command", "hurt", "death"],
	"goblin-grunt": ["idle", "walk", "run", "attack", "taunt", "hurt", "death"],
	"goblin-bomber": ["idle", "walk", "run", "attack", "panic", "hurt", "death"],
	"goblin-shaman": ["idle", "walk", "run", "attack", "cast", "hurt", "death"],
	"goblin-drummer": ["idle", "walk", "run", "drum", "attack", "hurt", "death"],
	"goblin-archer": ["idle", "walk", "run", "attack", "dodge", "hurt", "death"],
	"goblin-scout": ["idle", "walk", "attack", "cackle"],
	"wolf-rider": ["idle", "walk", "run", "attack", "howl", "hurt", "death"],
	"siege-cyclops": ["idle", "walk", "attack_1", "attack_2", "special", "death"],
}
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _scan(node: Node, found: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh != null: found.meshes += 1
	if node is AnimationPlayer: found.players.append(node)
	for child in node.get_children(): _scan(child, found)

func _run() -> void:
	for id in EXPECTED:
		var path := "res://assets/third_party/yair_goblin_faction/%s.bbmodel" % id
		var packed := load(path) as PackedScene
		if packed == null:
			push_error("Missing imported scene: " + id)
			failures += 1
			continue
		var node := packed.instantiate()
		var found := {"meshes": 0, "players": []}
		_scan(node, found)
		if found.meshes < 1 or found.players.is_empty():
			push_error("Missing meshes or AnimationPlayer: " + id)
			failures += 1
		else:
			var player: AnimationPlayer = found.players[0]
			for clip in EXPECTED[id]:
				if not player.has_animation(clip) or player.get_animation(clip).get_track_count() == 0:
					push_error("Missing animated clip: %s/%s" % [id, clip])
					failures += 1
					continue
				var animation := player.get_animation(clip)
				for track in animation.get_track_count():
					var track_path := animation.track_get_path(track)
					if node.get_node_or_null(NodePath(track_path.get_concatenated_names())) == null:
						push_error("Broken animation binding: %s/%s %s" % [id,clip,track_path])
						failures += 1
			print("MODEL ", id, " meshes=", found.meshes, " clips=", player.get_animation_list())
		root.add_child(node)
		var batch:=BATCH.new()
		if not batch.configure(node,id):
			push_error("Rigid render batch rejected "+id)
			failures+=1
			batch.free()
		else:
			var count:=batch.output.mesh.get_surface_count()
			if count>=found.meshes or batch.parts.size()!=found.meshes:
				push_error("No real draw reduction or missing parts "+id)
				failures+=1
			var player: AnimationPlayer=found.players[0]
			player.play("walk")
			player.advance(0.25)
			batch.sync_pose()
			for i in batch.parts.size():
				var expected: Transform3D=node.global_transform.affine_inverse()*batch.parts[i].global_transform
				if batch.parts[i].layers!=0 or not batch.skeleton.get_bone_pose(i).origin.is_equal_approx(expected.origin):
					push_error("Animated pose mismatch "+id)
					failures+=1
			print("GOBLIN RENDER BATCH ",id," ",found.meshes," parts -> ",count," surfaces")
		node.free()
	print("GOBLIN IMPORT RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
