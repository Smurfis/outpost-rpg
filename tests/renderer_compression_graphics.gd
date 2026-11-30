extends SceneTree
## Actual raster comparison on an explicitly selected graphical backend.
## Software CI exercises drivers/shaders, not real hardware performance.
const QUALITY=preload("res://scripts/world/renderer_quality_budget.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const COMP=preload("res://scripts/world/voxel_visual_compression.gd")
const PUB=preload("res://scripts/world/voxel_section_publication.gd")
const MATERIAL=preload("res://scripts/world/voxel_block_material.gd")
var failures:=0
var viewport: SubViewport
var camera: Camera3D
var nodes: Array[MeshInstance3D]=[]
var originals: Array[ArrayMesh]=[]
var compressed: Array[ArrayMesh]=[]
var full_material: ShaderMaterial
var compressed_material: ShaderMaterial

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)

func capture() -> Image:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var image:=viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image

func compare(a: Image,b: Image,label: String) -> void:
	check(a.get_size()==b.get_size(),"Capture size mismatch")
	var first:=a.get_data()
	var second:=b.get_data()
	var pixels:=a.get_width()*a.get_height()
	var changed:=0
	var foreground:=0
	var max_error:=0
	var total_error:=0
	for i in pixels:
		var error:=0
		var bg_difference:=0
		for channel in 3:
			error=maxi(error,absi(int(first[i*4+channel])-int(second[i*4+channel])))
			bg_difference=maxi(bg_difference,absi(int(first[i*4+channel])-int(first[channel])))
		if error>8: changed+=1
		if bg_difference>8: foreground+=1
		max_error=maxi(max_error,error)
		total_error+=error
	check(foreground>pixels/20,"Blank or insufficient geometry: "+label)
	check(float(changed)/pixels<=0.005 and float(total_error)/pixels<=0.5,"Visual parity exceeded: "+label)
	print("COMPRESSION RASTER %s changed=%d/%d mean_max_channel_error=%.4f max=%d" % [label,changed,pixels,float(total_error)/pixels,max_error])

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Raster test requires a graphical display")
		quit(1)
		return
	var expected:=OS.get_environment("OUTPOST_EXPECT_RENDERER")
	var method:=RenderingServer.get_current_rendering_method()
	var driver:=RenderingServer.get_current_rendering_driver_name()
	print("COMPRESSION GRAPHICS backend=%s driver=%s adapter=%s" % [method,driver,RenderingServer.get_video_adapter_name()])
	if not expected.is_empty(): check(method==expected,"Unexpected renderer fallback")
	if expected=="mobile": check(driver=="vulkan","Unexpected Vulkan driver fallback")
	if expected=="gl_compatibility": check(driver=="opengl3","Unexpected OpenGL driver fallback")
	viewport=SubViewport.new()
	viewport.size=Vector2i(384,256)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("#293746")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE
	environment.environment.ambient_light_energy=0.65
	viewport.add_child(environment)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-60,-35,0)
	light.light_energy=0.7
	viewport.add_child(light)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=36
	viewport.add_child(camera)
	camera.make_current()
	full_material=MATERIAL.create()
	compressed_material=MATERIAL.create()
	compressed_material.set_shader_parameter("section_grid_snap",true)
	# Two adjacent sections with different vertical bounds and material IDs,
	# including a seam and city cap, to catch per-AABB quantization cracks.
	var store:=STORE.new()
	for sx in 2:
		store.set_generated_uniform(Vector3i(sx,0,0),STORE.AIR)
		var floors:=PackedInt32Array()
		floors.resize(256)
		floors.fill(2 if sx==0 else 3)
		store.city_floors[STORE.section_key(sx,0,0)]=floors
	for x in 32:
		for z in 16:
			store.set_edit(Vector3i(x,0,z),1+((x>>2)+(z>>2))%7)
			if z in [2,13] or x in [2,29]:
				for y in range(1,4+(x%3)): store.set_edit(Vector3i(x,y,z),3)
			if x in [14,15,16,17] and z in range(5,11):
				for y in range(1,3+(x%2)): store.set_edit(Vector3i(x,y,z),5)
	var mesher:=MESHER.new()
	for cut: bool in [false,true]:
		originals.clear()
		compressed.clear()
		for node in nodes:
			viewport.remove_child(node)
			node.queue_free()
		nodes.clear()
		for sx in 2:
			var data:=mesher.build_data_xyz(store,sx,0,0,cut)
			var baseline:=mesher.publish_mesh(data,"terrain")
			var candidate:=COMP.compress(baseline)
			check(COMP.is_compressed(candidate),"Graphic fixture mesh not compressed")
			originals.append(baseline)
			compressed.append(candidate)
			var node:=MeshInstance3D.new()
			node.position=Vector3(sx*16,0,0)
			viewport.add_child(node)
			nodes.append(node)
		for yaw in 4:
			var angle:=float(yaw)*PI*0.5+0.55
			var center:=Vector3(16,1,8)
			camera.position=center+Vector3(cos(angle)*32,24,sin(angle)*32)
			camera.look_at(center)
			for i in nodes.size():
				nodes[i].mesh=originals[i]
				nodes[i].material_override=full_material
			var baseline:=await capture()
			for i in nodes.size():
				nodes[i].mesh=compressed[i]
				nodes[i].material_override=compressed_material
			var candidate:=await capture()
			compare(baseline,candidate,"cut=%s yaw=%d" % [cut,yaw])
	# Actual publisher: compare shader-discard-only against whole mesh cull,
	# with shadows enabled. A tall roof above the discard plane must not
	# change the visible floor or the shadow image when removed.
	for node in nodes:
		viewport.remove_child(node)
		node.queue_free()
	nodes.clear()
	light.shadow_enabled=true
	var pub:=PUB.new()
	pub.material=MATERIAL.create()
	pub.cutaway_culling=true
	viewport.add_child(pub)
	for sy in 2:
		var data: Dictionary={"section":[0,sy,0],"quads":[[Vector3i(2,0,2),0,0,16,16],[Vector3i(3,0,2),0,0,16,16]]}
		pub.set_revision("0:%d:0"%sy,1)
		check(pub.publish(data,1),"Cutaway raster publication")
	pub.material.set_shader_parameter("underground_cutaway",true)
	pub.material.set_shader_parameter("cutaway_y",4.0)
	for yaw in 4:
		var angle:=float(yaw)*PI*0.5+0.55
		var center:=Vector3(8,1,8)
		camera.position=center+Vector3(cos(angle)*22,24,sin(angle)*22)
		camera.look_at(center)
		pub.sync_cutaway_culling(false,0.0)
		var baseline:=await capture()
		pub.sync_cutaway_culling(true,4.0)
		check(pub.cutaway_culled_count()==1,"Expected roof visual culled")
		var candidate:=await capture()
		compare(baseline,candidate,"whole-section shadow yaw=%d"%yaw)
	pub.sync_cutaway_culling(false,0.0)
	pub.queue_free()
	await process_frame
	# Actual shadowless capped meshes: opaque front rectangle and small rear
	# section. Camera rotation must immediately restore the rear mesh.
	var occlusion:=PUB.new()
	occlusion.material=MATERIAL.create()
	occlusion.screen_occlusion=true
	viewport.add_child(occlusion)
	var front: Dictionary={"section":[0,0,1],"quads":[],"city_view":{"quads":[[Vector3i(4,0,2),0,0,16,16],[Vector3i(5,0,2),0,0,16,16]]}}
	var rear: Dictionary={"section":[0,0,0],"quads":[],"city_view":{"quads":[[Vector3i(4,1,4),6,6,4,4],[Vector3i(5,1,4),6,6,4,4]]}}
	occlusion.set_revision("0:0:1",1)
	occlusion.set_revision("0:0:0",1)
	check(occlusion.publish(front,1) and occlusion.publish(rear,1),"Screen proof publication")
	occlusion.set_city_view(true)
	occlusion.set_process(false) # test both policies at identical camera state
	camera.size=20
	camera.position=Vector3(8,8,45)
	camera.look_at(Vector3(8,8,0))
	var base:=await capture()
	occlusion.update_screen_occlusion(camera)
	check(occlusion.screen_hidden==1,"Expected actual rear section hidden")
	var hidden:=await capture()
	compare(base,hidden,"screen covered")
	camera.position=Vector3(8,8,-45)
	camera.look_at(Vector3(8,8,0))
	occlusion.update_screen_occlusion(camera)
	check(occlusion.screen_hidden==0,"Camera rotation restores rear")
	var rotated:=await capture()
	occlusion.screen_occlusion=false
	occlusion.update_screen_occlusion(camera)
	compare(rotated,await capture(),"screen rotated")
	occlusion.screen_occlusion=true
	camera.position=Vector3(8,8,45)
	camera.look_at(Vector3(8,8,0))
	occlusion.update_screen_occlusion(camera)
	check(occlusion.screen_hidden==1,"Second covered view")
	occlusion.set_revision("0:0:1",2)
	check(occlusion.screen_hidden==0 and occlusion.residents["0:0:0"].get_node("CityVisual").visible,"Revision immediately restores visibility")
	occlusion.set_city_view(false)
	check(occlusion.screen_hidden==0,"Exit clears screen proof")
	occlusion.queue_free()
	await process_frame
	# An actual elevated horizontal floor inside the foreground corridor
	# must render identically with foreground cut enabled/disabled.
	var floor_mesh:=MeshInstance3D.new()
	floor_mesh.mesh=MESHER.new().publish_mesh({"quads":[[Vector3i(2,0,0),0,0,4,4]]},"terrain")
	floor_mesh.position=Vector3(6,0,6)
	var floor_material:=MATERIAL.create()
	floor_mesh.material_override=floor_material
	viewport.add_child(floor_mesh)
	camera.size=8
	camera.position=Vector3(8,12,24)
	camera.look_at(Vector3(8,1,8))
	var intact:=await capture()
	floor_material.set_shader_parameter("underground_cutaway",true)
	floor_material.set_shader_parameter("cutaway_y",1.45)
	floor_material.set_shader_parameter("cutaway_focus",Vector2(8,4))
	floor_material.set_shader_parameter("cutaway_direction",Vector2.DOWN)
	compare(intact,await capture(),"raised foreground floor preserved")
	# Positive control: the global ceiling slice really does remove the floor.
	floor_material.set_shader_parameter("cutaway_y",0.5)
	var clipped:=await capture()
	check(intact.get_data()!=clipped.get_data(),"Global slice positive control did not change image")
	# A fixed 2D marker must retain exact pixel coordinates at lower 3D
	# resolution, while a visible 3D scene is actually resampled.
	floor_material.set_shader_parameter("underground_cutaway",false)
	var overlay:=CanvasLayer.new()
	viewport.add_child(overlay)
	var marker:=ColorRect.new()
	marker.position=Vector2(5,5)
	marker.size=Vector2(13,11)
	marker.color=Color(1,0,1)
	overlay.add_child(marker)
	var native:=await capture()
	var original_size:=viewport.get_visible_rect().size
	var original_ray:=camera.project_ray_origin(Vector2(100,100))
	check(QUALITY.set_scale(viewport,50),"Scale setter")
	var scaled:=await capture()
	check(scaled.get_size()==native.get_size() and viewport.get_visible_rect().size==original_size,"Full-resolution composition")
	check(camera.project_ray_origin(Vector2(100,100)).is_equal_approx(original_ray),"Picking projection invariant")
	check(native.get_pixel(8,8)==scaled.get_pixel(8,8) and scaled.get_pixel(8,8).r>0.9 and scaled.get_pixel(8,8).b>0.9,"2D marker retains exact pixel")
	# Pixel 18 is OUTSIDE the marker and contains resampled 3D scene.
	# Check exact marker coverage instead of requiring background parity.
	for y in range(3,18):
		for x in range(3,21):
			var a:=native.get_pixel(x,y)
			var b:=scaled.get_pixel(x,y)
			var a_marker:=a.r>0.9 and a.g<0.1 and a.b>0.9
			var b_marker:=b.r>0.9 and b.g<0.1 and b.b>0.9
			var inside:=x>=5 and x<18 and y>=5 and y<16
			check(a_marker==inside and b_marker==inside,"2D marker footprint at %d,%d"%[x,y])
			if inside: check(a==b,"2D marker interior colour invariant")
	check(native.get_data()!=scaled.get_data(),"3D raster actually resampled")
	QUALITY.set_scale(viewport,100)
	print("RENDERER QUALITY RASTER: 3D resampling, 2D overlay and picking checks completed")
	viewport.queue_free()
	await process_frame
	print("RENDERER COMPRESSION GRAPHICS RESULT: %d failures" % failures)
	quit(1 if failures else 0)
