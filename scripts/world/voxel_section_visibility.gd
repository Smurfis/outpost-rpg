extends RefCounted
## Conservative six-face air connectivity for a 16-cube section.
## Rows are bitmasks in CITY_MESHER normal order: +X,-X,+Y,-Y,+Z,-Z.
## This is a diagnostic graph only, not a camera occlusion proof.
const SIZE:=16
const VOLUME:=4096
const ALL:=63

static func open_rows() -> PackedInt32Array:
	return PackedInt32Array([ALL,ALL,ALL,ALL,ALL,ALL])

static func analyze(padded: PackedByteArray,known: bool=true,budget: int=VOLUME) -> Dictionary:
	if not known or padded.size()!=5832 or budget<0:
		return {"complete":false,"rows":open_rows(),"visited":0}
	var air:=PackedByteArray()
	air.resize(VOLUME)
	var air_count:=0
	for y in SIZE:
		for z in SIZE:
			for x in SIZE:
				var index: int=(y*SIZE+z)*SIZE+x
				if padded[(y+1)*324+(z+1)*18+x+1]==0:
					air[index]=1
					air_count+=1
	if air_count==0: return {"complete":true,"rows":PackedInt32Array([0,0,0,0,0,0]),"visited":0}
	if air_count==VOLUME: return {"complete":true,"rows":open_rows(),"visited":0}
	var rows:=PackedInt32Array([0,0,0,0,0,0])
	var queue:=PackedInt32Array()
	queue.resize(VOLUME)
	var visited:=0
	for seed in VOLUME:
		if air[seed]==0: continue
		var head:=0
		var tail:=1
		var faces:=0
		queue[0]=seed
		air[seed]=0
		while head<tail:
			if visited>=budget: return {"complete":false,"rows":open_rows(),"visited":visited}
			var i:=queue[head]
			head+=1
			visited+=1
			var x:=i&15
			var y:=i>>8
			var z:=(i>>4)&15
			# Only step across an internal neighbour, never wrap rows.
			if x==15: faces|=1
			elif air[i+1]!=0:
				queue[tail]=i+1
				tail+=1
				air[i+1]=0
			if x==0: faces|=2
			elif air[i-1]!=0:
				queue[tail]=i-1
				tail+=1
				air[i-1]=0
			if y==15: faces|=4
			elif air[i+256]!=0:
				queue[tail]=i+256
				tail+=1
				air[i+256]=0
			if y==0: faces|=8
			elif air[i-256]!=0:
				queue[tail]=i-256
				tail+=1
				air[i-256]=0
			if z==15: faces|=16
			elif air[i+16]!=0:
				queue[tail]=i+16
				tail+=1
				air[i+16]=0
			if z==0: faces|=32
			elif air[i-16]!=0:
				queue[tail]=i-16
				tail+=1
				air[i-16]=0
		for face in 6:
			if (faces&(1<<face))!=0: rows[face]|=faces
		# Additional components cannot add information once all rows open.
		if rows==open_rows(): break
	return {"complete":true,"rows":rows,"visited":visited}
