extends SceneTree
const PROFILE=preload("res://scripts/world/voxel_cave_profile.gd")
const CATALOG=preload("res://scripts/world/voxel_block_catalog.gd")

class Buffer extends RefCounted:
	var size:=Vector3i(16,16,16)
	var data:=PackedByteArray()
	func get_size() -> Vector3i:
		return size
	func fill(id:int,_channel:int) -> void:
		data.resize(size.x*size.y*size.z)
		data.fill(id)
	func fill_area(id:int,lo:Vector3i,hi:Vector3i,_channel:int) -> void:
		for z in range(lo.z,hi.z):
			for x in range(lo.x,hi.x):
				for y in range(lo.y,hi.y):
					set_voxel(id,x,y,z,0)
	func set_voxel(id:int,x:int,y:int,z:int,_channel:int) -> void:
		data[x+size.x*(y+size.y*z)]=id

# Frozen reference of pre-optimization generation, including cave
# precedence and first-descriptor ore overlap semantics.
func reference(profile,buffer:Buffer,origin:Vector3i) -> void:
	var size:=buffer.size
	buffer.fill(0,0)
	for z in range(size.z):
		for x in range(size.x):
			var info:Vector3i=profile.column(origin.x+x,origin.z+z)
			profile._fill_column(buffer,x,z,0,clampi(info.x-4-origin.y,0,size.y),CATALOG.STONE)
			profile._fill_column(buffer,x,z,clampi(info.x-4-origin.y,0,size.y),clampi(info.x-1-origin.y,0,size.y),info.z)
			profile._fill_column(buffer,x,z,clampi(info.x-1-origin.y,0,size.y),clampi(info.x-origin.y,0,size.y),info.y)
	var veins:Array[Dictionary]=profile.veins_for_block(origin,size)
	var entrance_y:float=float(profile.column(24,8).x)+0.25
	profile.lattice_cache.clear()
	for z in range(size.z):
		for x in range(size.x):
			var height:int=profile.column(origin.x+x,origin.z+z).x
			for y in range(size.y):
				var p:=origin+Vector3i(x,y,z)
				if p.y>=height:
					continue
				if profile.is_cave(p,height,entrance_y):
					buffer.set_voxel(CATALOG.AIR,x,y,z,0)
				elif p.y<height-4:
					var ore:int=profile.ore_at(p,veins)
					if ore!=CATALOG.STONE:
						buffer.set_voxel(ore,x,y,z,0)

func _initialize() -> void:
	var old:=PROFILE.new()
	var fast:=PROFILE.new()
	var origins: Array[Vector3i]=[Vector3i(16,-32,0),Vector3i(24,-24,8),Vector3i(-16,-32,-16),Vector3i(21,-8,5),Vector3i(-31,-61,-17),Vector3i(0,16,0),Vector3i(-1003,-29,1001),Vector3i(47,-21,7)]
	var baseline_us:=0
	var optimized_us:=0
	var blocks:=0
	for size in [Vector3i(16,16,16),Vector3i(32,16,32),Vector3i(9,13,11)]:
		for origin in origins:
			var a:=Buffer.new()
			var b:=Buffer.new()
			a.size=size
			b.size=size
			var start:=Time.get_ticks_usec()
			reference(old,a,origin)
			baseline_us+=Time.get_ticks_usec()-start
			start=Time.get_ticks_usec()
			fast.fill_block(b,origin)
			optimized_us+=Time.get_ticks_usec()-start
			if a.data!=b.data:
				push_error("VOXEL GENERATION EQUIVALENCE FAILED at %s size %s"%[origin,size])
				quit(1)
				return
			blocks+=1
	print("VOXEL GENERATION BENCHMARK: blocks=%d reference_ms=%.3f optimized_ms=%.3f ratio=%.2f"%[blocks,baseline_us/1000.0,optimized_us/1000.0,float(baseline_us)/maxf(1.0,optimized_us)])
	print("VOXEL GENERATION BENCHMARK TEST PASS")
	quit(0)
