class_name Scenery
extends Node3D
## Trees, rocks, grass and flowers. Placement is seeded, so the world is the same every launch.

var terrain: WorldTerrain
var rng := RandomNumberGenerator.new()
var tree_positions: Array[Vector3] = []
## How large each tree is drawn, by position.
var tree_sizes := {}
var grass_nodes: Array[MultiMeshInstance3D] = []
var bush_nodes: Array[MultiMeshInstance3D] = []
var near_trees: Array[MultiMeshInstance3D] = []
var far_trees: Array[MultiMeshInstance3D] = []
var library := ModelLibrary.new()

const CHUNK := 32.0
const DETAIL_RANGE := 48.0

func build(t: WorldTerrain, world_seed: int) -> void:
	terrain = t
	rng.seed = world_seed
	var spots := _spots(430, 17.0, 0.9, 2.8)
	tree_positions = spots
	var groups := {"pine": [] as Array[Vector3], "oak": [] as Array[Vector3], "birch": [] as Array[Vector3]}
	for i in spots.size():
		var id: String = ["pine", "pine", "pine", "oak", "oak", "birch"][i % 6]
		groups[id].append(spots[i])
	for id in groups:
		_trees(id, groups[id])
	_add_trunks(spots)
	_add_rock_collision(_scatter(library.mesh("rock"), _spots(230, 4.0, -0.6, 0.6), 0.25, 1.5, 0.0, true))
	bush_nodes = _scatter(library.mesh("bush"), _spots(340, 6.0, 1.0, 1.2), 0.6, 1.3, 90.0, false)
	for n in _scatter(library.mesh("grass"), _spots(9000, 0.0, 0.8, 0.0), 0.65, 1.35, 45.0, false):
		grass_nodes.append(n)
	var colors := [Color(0.95, 0.85, 0.35), Color(0.93, 0.93, 0.98), Color(0.72, 0.50, 0.85)]
	for c in colors:
		var mesh: Mesh = library.mesh("flower")
		if not library.has_override("flower"):
			mesh = mesh.duplicate()
			var mat: StandardMaterial3D = mesh.surface_get_material(0).duplicate()
			mat.albedo_color = c.lightened(0.5)
			mesh.surface_set_material(0, mat)
		_scatter(mesh, _spots(150, 2.0, 1.0, 0.3), 0.7, 1.2, 40.0, false)

## Full detail close by, a lighter model farther off.
func _trees(id: String, spots: Array[Vector3]) -> void:
	var state := rng.state
	for node in _scatter(library.mesh(id), spots, 0.75, 1.25, DETAIL_RANGE, true, tree_sizes):
		node.visibility_range_end_margin = 4.0
		near_trees.append(node)
	rng.state = state  # Same turn and size for the distant copy.
	for node in _scatter(library.far_mesh(id), spots, 0.75, 1.25, 0.0, false):
		node.visibility_range_begin = DETAIL_RANGE
		node.visibility_range_begin_margin = 4.0
		far_trees.append(node)

## Grouped into chunks so far-away ones can be skipped.
func _scatter(mesh: Mesh, spots: Array[Vector3], smin: float, smax: float, range_end: float, shadows: bool, sizes := {}) -> Array[MultiMeshInstance3D]:
	var chunks := {}
	for p in spots:
		var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
		var center := Vector3((key.x + 0.5) * CHUNK, 0, (key.y + 0.5) * CHUNK)
		var turn := rng.randf() * TAU
		var size := rng.randf_range(smin, smax)
		sizes[p] = size
		var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
		if not chunks.has(key):
			chunks[key] = [center, [] as Array[Transform3D]]
		chunks[key][1].append(Transform3D(basis, p - center))
	var made: Array[MultiMeshInstance3D] = []
	for key in chunks:
		var list: Array[Transform3D] = chunks[key][1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = chunks[key][0]
		node.visibility_range_end = range_end
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		made.append(node)
	return made

func _spots(count: int, clear_radius: float, min_h: float, spacing: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var tries := 0
	while out.size() < count and tries < count * 30:
		tries += 1
		var p := Vector2(rng.randf_range(-92, 92), rng.randf_range(-92, 92))
		var h := terrain.height_at(p.x, p.y)
		if p.length() < clear_radius or h < min_h or h > 12.0 or terrain.steepness_at(p.x, p.y) > 0.6:
			continue
		var pos := Vector3(p.x, h - 0.1, p.y)
		var crowded := false
		for q in (out if spacing > 0.0 else []):
			if q.distance_squared_to(pos) < spacing * spacing:
				crowded = true
				break
		if not crowded:
			out.append(pos)
	return out

func _add_trunks(spots: Array[Vector3]) -> void:
	var body := StaticBody3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.28
	shape.height = 3.0
	for p in spots:
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = p + Vector3(0, 1.5, 0)
		body.add_child(col)
	add_child(body)

## Boulders you could not step over are solid; pebbles are not.
func _add_rock_collision(nodes: Array[MultiMeshInstance3D]) -> void:
	var body := StaticBody3D.new()
	for node in nodes:
		for i in node.multimesh.instance_count:
			var xf := node.multimesh.get_instance_transform(i)
			var size := xf.basis.get_scale().x
			if size < 0.8:
				continue
			var shape := SphereShape3D.new()
			shape.radius = 0.65 * size
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = node.position + xf.origin + Vector3(0, 0.1 * size, 0)
			body.add_child(col)
	add_child(body)

func set_quality(q: int) -> void:
	for n in grass_nodes:
		n.visibility_range_end = Tuning.GRASS_RANGE[q]
	for n in bush_nodes:
		n.visibility_range_end = Tuning.BUSH_RANGE[q]
	for n in near_trees:
		n.visibility_range_end = Tuning.TREE_DETAIL_RANGE[q]
	for n in far_trees:
		n.visibility_range_begin = Tuning.TREE_DETAIL_RANGE[q]
