extends RefCounted
## Shared bounded supported-air flood fill. No camera, rendering or map side
## effects. Unknown occupancy is blocked by the existing navigation contract.
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")

static func collect(store:STORE,seed:Vector3i,radius:int,vertical:int,budget:int,accept:Callable=Callable())->Array[Vector3i]:
	var nav:=NAV.new()
	var queue:Array[Vector3i]=[]
	if not nav.walkable(store,seed) or (accept.is_valid() and not accept.call(seed)): return queue
	queue.append(seed)
	var seen:Dictionary={seed:true}
	var cursor:=0
	while cursor<queue.size() and queue.size()<budget:
		var p:Vector3i=queue[cursor]
		cursor+=1
		for d:Vector2i in NAV.DIRS:
			for dy:int in [0,1,-1]:
				var q:=p+Vector3i(d.x,dy,d.y)
				if Vector2i(q.x-seed.x,q.z-seed.z).length_squared()>radius*radius or absi(q.y-seed.y)>vertical: continue
				if seen.has(q): break
				if not nav.walkable(store,q) or (accept.is_valid() and not accept.call(q)): continue
				if dy==1 and (not nav.loaded(store,p+Vector3i.UP*2) or store.voxel_at(p+Vector3i.UP*2)!=0): continue
				if dy==-1 and (not nav.loaded(store,q+Vector3i.UP*2) or store.voxel_at(q+Vector3i.UP*2)!=0): continue
				seen[q]=true
				queue.append(q)
				break
			if queue.size()>=budget: break
	return queue
