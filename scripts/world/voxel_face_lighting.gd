extends RefCounted
## Shared, view-independent corner accessibility for opaque voxel faces.
## Samples lie one voxel outside the face, in its tangent plane.
const AXES := [
	[Vector3i.BACK, Vector3i.UP], [Vector3i.BACK, Vector3i.UP],
	[Vector3i.RIGHT, Vector3i.BACK], [Vector3i.RIGHT, Vector3i.BACK],
	[Vector3i.RIGHT, Vector3i.UP], [Vector3i.RIGHT, Vector3i.UP],
]
const NORMALS := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]

static func accessibility(side_a: bool, side_b: bool, diagonal: bool) -> int:
	if side_a and side_b:
		return 0
	return 3 - int(side_a) - int(side_b) - int(diagonal)

static func corner(blocks: Dictionary, voxel: Vector3i, face: int, high_u: bool, high_v: bool) -> int:
	var tangent_u: Vector3i = AXES[face][0] * (1 if high_u else -1)
	var tangent_v: Vector3i = AXES[face][1] * (1 if high_v else -1)
	var outside: Vector3i = voxel + NORMALS[face]
	return accessibility(blocks.has(outside + tangent_u), blocks.has(outside + tangent_v), blocks.has(outside + tangent_u + tangent_v))

static func signature(blocks: Dictionary, voxel: Vector3i, face: int) -> int:
	return corner(blocks, voxel, face, false, false) | (corner(blocks, voxel, face, true, false) << 2) | (corner(blocks, voxel, face, true, true) << 4) | (corner(blocks, voxel, face, false, true) << 6)

static func unpack(signature_value: int, index: int) -> int:
	return (signature_value >> (index * 2)) & 3
