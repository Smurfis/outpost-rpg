extends RefCounted
## Exact integer-cell land mask, independent of RenderingServer.
## Rectangles cover only open ocean outside the streamed home square.
static func sample(terrain,half:int,sea:float)->PackedByteArray:
	var pixels:=PackedByteArray()
	if half<=0 or half>384: return pixels
	pixels.resize(half*half*4)
	pixels.fill(0)
	for island:Dictionary in terrain.islands:
		var center:Vector2i=island.center
		var radius:=ceili(float(island.radius)+5.0)
		for z in range(maxi(-half,center.y-radius),mini(half,center.y+radius+1)):
			for x in range(maxi(-half,center.x-radius),mini(half,center.x+radius+1)):
				if terrain.height_at(x,z)>sea:
					pixels[(z+half)*half*2+x+half]=255
	return pixels

static func water_rectangles(pixels:PackedByteArray,half:int,home:int)->Array[Rect2i]:
	var result:Array[Rect2i]=[]
	if half<=0 or half>384 or home<0 or home>half or pixels.size()!=half*half*4: return result
	# Merge identical adjacent row spans. Deep offshore rectangles remain
	# large; irregular coast edges retain exact one-voxel precision.
	var active:Dictionary={}
	for z in range(-half,half):
		var next:Dictionary={}
		var x:=-half
		while x<half:
			if _excluded(pixels,half,home,x,z):
				x+=1
				continue
			var start:=x
			x+=1
			while x<half and not _excluded(pixels,half,home,x,z):
				x+=1
			var span:=Vector2i(start,x)
			var rect:Rect2i=active.get(span,Rect2i(start,z,x-start,0))
			rect.size.y+=1
			next[span]=rect
		for span:Vector2i in active:
			if not next.has(span): result.append(active[span])
		active=next
	for rect:Rect2i in active.values(): result.append(rect)
	return result

static func _excluded(pixels:PackedByteArray,half:int,home:int,x:int,z:int)->bool:
	return (x>=-home and x<home and z>=-home and z<home) or pixels[(z+half)*half*2+x+half]!=0
