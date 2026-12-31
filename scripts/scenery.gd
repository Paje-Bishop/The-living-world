class_name Scenery
extends Node3D
## Trees, rocks, grass and flowers. Placement is seeded, so the world is the same every launch.

var terrain: WorldTerrain
var rng := RandomNumberGenerator.new()
var tree_positions: Array[Vector3] = []
var grass_nodes: Array[MultiMeshInstance3D] = []

func build(t: WorldTerrain, world_seed: int) -> void:
	terrain = t
	rng.seed = world_seed
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.vertex_color_is_srgb = true
	solid.roughness = 1.0
	var spots := _spots(520, 9.0, 0.9, 2.2)
	tree_positions = spots
	var pines: Array[Vector3] = []
	var oaks: Array[Vector3] = []
	for i in spots.size():
		if i % 5 < 3:
			pines.append(spots[i])
		else:
			oaks.append(spots[i])
	_scatter(_pine_mesh(), solid, pines, 0.8, 1.45)
	_scatter(_oak_mesh(), solid, oaks, 0.8, 1.35)
	_add_trunks(spots)
	_scatter(_rock_mesh(), solid, _spots(260, 4.0, -0.6, 0.3), 0.25, 1.3)
	_build_grass()
	_build_flowers()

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
		for q in out:
			if q.distance_squared_to(pos) < spacing * spacing:
				crowded = true
				break
		if not crowded:
			out.append(pos)
	return out

func _scatter(mesh: Mesh, mat: Material, spots: Array[Vector3], smin: float, smax: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(smin, smax))
		mm.set_instance_transform(i, Transform3D(basis, spots[i]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	add_child(node)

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

func _part(st: SurfaceTool, mesh: PrimitiveMesh, offset: Vector3, color: Color, lumpy := 0.0) -> void:
	var a := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
		var v := verts[i]
		if lumpy > 0.0:
			v *= 1.0 + sin(v.x * 7.1 + v.y * 5.3) * cos(v.z * 6.7) * lumpy
		# Flat shading gives the hand-made low-poly look.
		st.set_smooth_group(-1)
		st.set_color(color.lightened(clampf(v.y * 0.06, 0.0, 0.18)))
		st.add_vertex(v + offset)

func _cone(bottom: float, top: float, height: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = sides
	m.rings = 0
	return m

func _ball(radius: float, segments := 8) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 1.7
	m.radial_segments = segments
	m.rings = segments / 2
	return m

func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()

func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _pine_mesh() -> ArrayMesh:
	var st := _new_st()
	_part(st, _cone(0.24, 0.18, 1.6, 6), Vector3(0, 0.8, 0), Color(0.36, 0.25, 0.17))
	var green := Color(0.13, 0.33, 0.19)
	_part(st, _cone(1.5, 0.0, 1.8, 7), Vector3(0, 2.1, 0), green)
	_part(st, _cone(1.15, 0.0, 1.6, 7), Vector3(0, 3.0, 0), green.lightened(0.05))
	_part(st, _cone(0.8, 0.0, 1.4, 7), Vector3(0, 3.9, 0), green.lightened(0.1))
	return _finish(st)

func _oak_mesh() -> ArrayMesh:
	var st := _new_st()
	_part(st, _cone(0.3, 0.18, 2.2, 6), Vector3(0, 1.1, 0), Color(0.40, 0.29, 0.19))
	var leaf := Color(0.30, 0.48, 0.15)
	_part(st, _ball(1.35), Vector3(0, 2.9, 0), leaf, 0.14)
	_part(st, _ball(0.95), Vector3(0.95, 2.45, 0.2), leaf.darkened(0.08), 0.14)
	_part(st, _ball(0.9), Vector3(-0.8, 2.6, -0.4), leaf.lightened(0.07), 0.14)
	return _finish(st)

func _rock_mesh() -> ArrayMesh:
	var st := _new_st()
	_part(st, _ball(0.8, 7), Vector3(0, 0.2, 0), Color(0.48, 0.46, 0.43), 0.3)
	return _finish(st)

func _blade_mesh() -> ArrayMesh:
	var st := _new_st()
	for i in 5:
		var basis := Basis(Vector3.UP, i * TAU / 5.0)
		var lean := basis * Vector3(0, 0, 0.14)
		for v in [Vector3(-0.035, 0, 0), Vector3(0.035, 0, 0), Vector3(0, 0.32, 0.06)]:
			st.set_color(Color(0.34, 0.50, 0.18) if v.y == 0.0 else Color(0.60, 0.70, 0.29))
			st.set_normal(Vector3.UP)
			st.add_vertex(basis * v + lean)
	return st.commit()

func _build_grass() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	var blade := _blade_mesh()
	const CHUNK := 24
	for cz in range(-4, 4):
		for cx in range(-4, 4):
			var center := Vector3((cx + 0.5) * CHUNK, 0, (cz + 0.5) * CHUNK)
			var xforms: Array[Transform3D] = []
			for i in 1000:
				var x := center.x + rng.randf_range(-CHUNK / 2.0, CHUNK / 2.0)
				var z := center.z + rng.randf_range(-CHUNK / 2.0, CHUNK / 2.0)
				var h := terrain.height_at(x, z)
				if h < 0.8 or h > 10.0 or terrain.steepness_at(x, z) > 0.6:
					continue
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.4))
				xforms.append(Transform3D(basis, Vector3(x, h, z) - center))
			if xforms.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = blade
			mm.instance_count = xforms.size()
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = mat
			node.position = center
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 60.0
			add_child(node)
			grass_nodes.append(node)

func _build_flowers() -> void:
	for color in [Color(0.95, 0.85, 0.35), Color(0.93, 0.93, 0.98), Color(0.72, 0.50, 0.85)]:
		var st := _new_st()
		_part(st, _cone(0.012, 0.012, 0.3, 3), Vector3(0, 0.15, 0), Color(0.25, 0.45, 0.15))
		_part(st, _ball(0.07, 6), Vector3(0, 0.33, 0), color)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		_scatter(_finish(st), mat, _spots(220, 2.0, 1.0, 0.3), 0.7, 1.2)
