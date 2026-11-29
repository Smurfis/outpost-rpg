extends RefCounted
## Isolated research kernel; never called by the live world. Plane convention:
## dot(n,p)+w>=0 is inside. Reject only when the entire AABB is outside.
const MAX_BOXES:=4096
const EPSILON:=0.002
const SOURCE:="""
#version 450
layout(local_size_x=64,local_size_y=1,local_size_z=1) in;
layout(set=0,binding=0,std430) readonly buffer Bounds { vec4 points[]; } boxes;
layout(set=0,binding=1,std430) readonly buffer Planes { vec4 rows[]; } planes;
layout(set=0,binding=2,std430) writeonly buffer Results { uint flags[]; } result;
void main() {
    uint id=gl_GlobalInvocationID.x;
    if (id>=result.flags.length()) return;
    vec3 lo=boxes.points[id*2].xyz;
    vec3 hi=boxes.points[id*2+1].xyz;
    uint visible=1;
    for (int i=0;i<6;i++) {
        vec4 plane=planes.rows[i];
        vec3 p=mix(lo,hi,greaterThanEqual(plane.xyz,vec3(0)));
        if (dot(plane.xyz,p)+plane.w < -0.002) { visible=0; break; }
    }
    result.flags[id]=visible;
}
"""

static func cpu(bounds: Array[AABB],planes: Array[Vector4]) -> PackedInt32Array:
	var flags:=PackedInt32Array()
	flags.resize(bounds.size())
	flags.fill(1)
	if planes.size()!=6: return flags
	for i in bounds.size():
		var b:=bounds[i]
		if not b.position.is_finite() or not b.size.is_finite() or b.size.x<0 or b.size.y<0 or b.size.z<0: continue
		for p in planes:
			var n:=Vector3(p.x,p.y,p.z)
			var hi:=b.end
			var extreme:=Vector3(hi.x if n.x>=0 else b.position.x,hi.y if n.y>=0 else b.position.y,hi.z if n.z>=0 else b.position.z)
			if n.dot(extreme)+p.w< -EPSILON:
				flags[i]=0
				break
	return flags

static func _uniform(binding: int,rid: RID) -> RDUniform:
	var u:=RDUniform.new()
	u.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding=binding
	u.add_id(rid)
	return u

# Standalone blocking benchmark only: includes compile, upload, dispatch,
# sync and readback. No calls from gameplay or render thread.
static func experiment(bounds: Array[AABB],planes: Array[Vector4]) -> Dictionary:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()=="gl_compatibility":
		return {"gpu":false,"reason":"RenderingDevice unavailable","flags":cpu(bounds,planes)}
	if bounds.is_empty() or bounds.size()>MAX_BOXES or planes.size()!=6:
		return {"gpu":false,"reason":"Invalid experiment bounds","flags":cpu(bounds,planes)}
	for b in bounds:
		if not b.position.is_finite() or not b.size.is_finite() or b.size.x<0 or b.size.y<0 or b.size.z<0:
			return {"gpu":false,"reason":"Invalid bounds","flags":cpu(bounds,planes)}
	for p in planes:
		if not p.is_finite(): return {"gpu":false,"reason":"Invalid planes","flags":cpu(bounds,planes)}
	var started:=Time.get_ticks_usec()
	var rd:=RenderingServer.create_local_rendering_device()
	if rd==null: return {"gpu":false,"reason":"Local device unavailable","flags":cpu(bounds,planes)}
	var source:=RDShaderSource.new()
	source.source_compute=SOURCE
	var spirv:=rd.shader_compile_spirv_from_source(source)
	var error:=spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not error.is_empty():
		rd.free()
		return {"gpu":false,"reason":error,"flags":cpu(bounds,planes)}
	var shader:=rd.shader_create_from_spirv(spirv)
	if not shader.is_valid():
		rd.free()
		return {"gpu":false,"reason":"Invalid shader","flags":cpu(bounds,planes)}
	var pipeline:=rd.compute_pipeline_create(shader)
	if not pipeline.is_valid():
		rd.free_rid(shader)
		rd.free()
		return {"gpu":false,"reason":"Invalid pipeline","flags":cpu(bounds,planes)}
	var setup_usec:=Time.get_ticks_usec()-started
	started=Time.get_ticks_usec()
	var points:=PackedFloat32Array()
	for b in bounds:
		points.append_array(PackedFloat32Array([b.position.x,b.position.y,b.position.z,0,b.end.x,b.end.y,b.end.z,0]))
	var rows:=PackedFloat32Array()
	for p in planes: rows.append_array(PackedFloat32Array([p.x,p.y,p.z,p.w]))
	var input:=rd.storage_buffer_create(points.size()*4,points.to_byte_array())
	var plane_buffer:=rd.storage_buffer_create(rows.size()*4,rows.to_byte_array())
	var output:=rd.storage_buffer_create(bounds.size()*4)
	var flags:=PackedInt32Array()
	var set:=RID()
	if input.is_valid() and plane_buffer.is_valid() and output.is_valid():
		set=rd.uniform_set_create([_uniform(0,input),_uniform(1,plane_buffer),_uniform(2,output)],shader,0)
	if set.is_valid():
		var list:=rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list,pipeline)
		rd.compute_list_bind_uniform_set(list,set,0)
		rd.compute_list_dispatch(list,ceili(bounds.size()/64.0),1,1)
		rd.compute_list_end()
		rd.submit()
		rd.sync()
		flags=rd.buffer_get_data(output).to_int32_array()
	var wall_usec:=Time.get_ticks_usec()-started
	for rid: RID in [set,output,plane_buffer,input,pipeline,shader]:
		if rid.is_valid(): rd.free_rid(rid)
	rd.free()
	if flags.size()!=bounds.size(): return {"gpu":false,"reason":"Incomplete result","flags":cpu(bounds,planes)}
	return {"gpu":true,"flags":flags,"setup_usec":setup_usec,"wall_usec":wall_usec}
