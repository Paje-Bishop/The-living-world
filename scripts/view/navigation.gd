class_name Navigation
extends RefCounted
## Walking routes around trees, water and cliffs.

const HALF := 90

var grid := AStarGrid2D.new()

func build(terrain: WorldTerrain, trees: Array[Vector3]) -> void:
	grid.region = Rect2i(-HALF, -HALF, HALF * 2, HALF * 2)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for z in range(-HALF, HALF):
		for x in range(-HALF, HALF):
			if terrain.height_at(x, z) < 0.2 or terrain.steepness_at(x, z) > 0.8:
				grid.set_point_solid(Vector2i(x, z))
	for t in trees:
		var cell := Vector2i(roundi(t.x), roundi(t.z))
		if grid.is_in_boundsv(cell):
			grid.set_point_solid(cell)

func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := Vector2i(from.round())
	var b := Vector2i(to.round())
	if not grid.is_in_boundsv(a) or not grid.is_in_boundsv(b):
		return PackedVector2Array()
	var out := PackedVector2Array()
	for cell in grid.get_id_path(a, b):
		out.append(Vector2(cell))
	if not out.is_empty():
		out.append(to)
	return out

## Whether someone walking freely may move between two nearby points: onto open ground
## only, and not through the corner between two blocked cells.
func may_step(from: Vector2, to: Vector2) -> bool:
	var a := Vector2i(from.round())
	var b := Vector2i(to.round())
	if a == b:
		return true
	if not _open(b):
		return false
	return a.x == b.x or a.y == b.y or (_open(Vector2i(a.x, b.y)) and _open(Vector2i(b.x, a.y)))

func _open(cell: Vector2i) -> bool:
	return grid.is_in_boundsv(cell) and not grid.is_point_solid(cell)
