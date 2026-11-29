extends RefCounted
## Small city-preview simulation. Identities and paths come from the generated
## city; only progress along the route is saved. Never reads RPG saves.
const LIMIT := 12
const SPEED := 0.7
const VERSION := 1
var markers: Array[Dictionary] = []
var phases: Dictionary = {}
var nodes: Dictionary = {}
var routes: Dictionary = {}
var city_root: Node3D
var plan
var identity := ""

func configure(city_plan, parent: Node3D, grid: AStarGrid2D, site_identity: String, saved: Variant = null) -> bool:
	plan = city_plan
	city_root = parent
	identity = site_identity
	markers.clear()
	phases.clear()
	nodes.clear()
	routes.clear()
	for marker: Dictionary in plan.population_markers:
		if marker.role not in ["resident","workshop","storage","guard_post","market"]: continue
		var p: Vector3i = marker.position
		var route := grid.get_id_path(Vector2i(p.x,p.z),marker.door)
		if route.is_empty(): continue
		markers.append(marker)
		routes[marker.id] = route
		if markers.size() >= LIMIT: break
	if saved != null and not _restore(saved): return false
	for marker: Dictionary in markers:
		var id: String = marker.id
		if not phases.has(id): phases[id] = 0.0
		var person := Node3D.new()
		person.name = "Inhabitant"
		var body := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.55,1.0,0.45)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#9e6745") if marker.role == "guard_post" else Color("#739454")
		cube.material = material
		body.mesh = cube
		body.position.y = 0.5
		person.add_child(body)
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.47,0.45,0.43)
		var skin := StandardMaterial3D.new()
		skin.albedo_color = Color("#a1b66d")
		head_mesh.material = skin
		head.mesh = head_mesh
		head.position.y = 1.18
		person.add_child(head)
		city_root.add_child(person)
		nodes[id] = person
		_position(marker)
	return true

func update(delta: float) -> void:
	if delta <= 0.0: return
	for marker: Dictionary in markers:
		phases[marker.id] = fposmod(float(phases[marker.id])+minf(delta,0.25)*SPEED,2.0)
		_position(marker)

func _position(marker: Dictionary) -> void:
	var phase: float = phases[marker.id]
	var t := phase if phase <= 1.0 else 2.0-phase
	var route: Array = routes[marker.id]
	var progress := t*float(route.size()-1)
	var index := mini(floori(progress),route.size()-1)
	var next := mini(index+1,route.size()-1)
	var a: Vector2i = route[index]
	var b: Vector2i = route[next]
	var from := Vector3(a.x+0.5,plan.height_at(a)+1.0,a.y+0.5)
	var to := Vector3(b.x+0.5,plan.height_at(b)+1.0,b.y+0.5)
	(nodes[marker.id] as Node3D).position = from.lerp(to,progress-float(index))

func encode() -> Dictionary:
	return {"schema_version":VERSION,"identity":identity,"phases":phases.duplicate()}

func _restore(value: Variant) -> bool:
	if not value is Dictionary or value.get("schema_version") != VERSION or value.get("identity") != identity or not value.get("phases") is Dictionary: return false
	var expected := {}
	for marker: Dictionary in markers: expected[marker.id] = true
	var restored: Dictionary = value.phases
	if restored.size() != expected.size(): return false
	for id in restored:
		if not expected.has(id): return false
		var phase: Variant = restored[id]
		if not (phase is int or phase is float) or not is_finite(float(phase)) or float(phase)<0.0 or float(phase)>=2.0: return false
		phases[id] = float(phase)
	return true
