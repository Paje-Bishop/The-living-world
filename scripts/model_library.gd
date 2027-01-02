class_name ModelLibrary
extends RefCounted
## Every prop in the world is asked for by name here.
## A file in assets/models with that name replaces the built-in version.

const EXTENSIONS := ["glb", "gltf", "tscn"]

var folder := "res://assets/models"
var _rng := RandomNumberGenerator.new()
var _cache := {}

func has_override(id: String) -> bool:
	return _override_path(id) != ""

func mesh(id: String) -> Mesh:
	if not _cache.has(id):
		var made: Mesh = null
		var path := _override_path(id)
		if path != "":
			made = _from_file(path)
		if made == null:
			_rng.seed = hash(id.trim_suffix("_far"))
			made = _builtin(id)
		_cache[id] = made
	return _cache[id]

## Simpler version for the distance. A swapped model without one is used everywhere.
func far_mesh(id: String) -> Mesh:
	if has_override(id) and not has_override(id + "_far"):
		return mesh(id)
	return mesh(id + "_far")

## A whole scene from a file, for models that bring their own animation.
func scene(id: String) -> Node3D:
	var path := _override_path(id)
	if path == "":
		return null
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed != null else null

func _override_path(id: String) -> String:
	for ext in EXTENSIONS:
		var path := "%s/%s.%s" % [folder, id, ext]
		if ResourceLoader.exists(path):
			return path
	return ""

func _from_file(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("Could not load model " + path)
		return null
	var root := scene.instantiate()
	var out := ArrayMesh.new()
	_collect(root, Transform3D.IDENTITY, out)
	root.free()
	return out if out.get_surface_count() > 0 else null

func _collect(node: Node, parent: Transform3D, out: ArrayMesh) -> void:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var instance := node as MeshInstance3D
		for i in instance.mesh.get_surface_count():
			var st := SurfaceTool.new()
			st.append_from(instance.mesh, i, here)
			st.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, instance.get_active_material(i))
	for child in node.get_children():
		_collect(child, here, out)

# ---- Built-in models -------------------------------------------------------

func _builtin(id: String) -> Mesh:
	match id:
		"pine": return _pine(false)
		"pine_far": return _pine(true)
		"oak": return _broadleaf(false, 6.0, 0.30, Color(1, 1, 1), Color(0.85, 0.78, 0.7))
		"oak_far": return _broadleaf(true, 6.0, 0.30, Color(1, 1, 1), Color(0.85, 0.78, 0.7))
		"birch": return _broadleaf(false, 6.6, 0.17, Color(1.18, 1.14, 0.75), Color(2.3, 2.3, 2.2))
		"birch_far": return _broadleaf(true, 6.6, 0.17, Color(1.18, 1.14, 0.75), Color(2.3, 2.3, 2.2))
		"bush": return _bush()
		"rock": return _rock()
		"grass": return _grass()
		"flower": return _flower()
		"spring": return _spring()
		"berries": return _berries()
		"branch": return _branch()
		"leaf": return _leaf()
		"bark": return _slab()
	push_warning("Unknown model " + id)
	return BoxMesh.new()

func _cutout(texture: String, sway: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage.gdshader")
	mat.set_shader_parameter("albedo_map", load("res://assets/textures/" + texture))
	mat.set_shader_parameter("sway", sway)
	return mat

func _bark(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/bark.jpg")
	mat.albedo_color = tint
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/bark_normal.jpg")
	mat.roughness = 1.0
	return mat

func _start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _vertex(st: SurfaceTool, v: Vector3, normal: Vector3, uv: Vector2, color := Color.WHITE) -> void:
	st.set_color(color)
	st.set_normal(normal)
	st.set_uv(uv)
	st.add_vertex(v)

## A tapering limb from a to b.
func _limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.FORWARD).normalized()
	var other := axis.cross(side)
	var length := a.distance_to(b)
	for i in sides:
		var t0 := float(i) / sides
		var t1 := float(i + 1) / sides
		var d0 := side * cos(t0 * TAU) + other * sin(t0 * TAU)
		var d1 := side * cos(t1 * TAU) + other * sin(t1 * TAU)
		var q := [[a + d0 * ra, d0, Vector2(t0, 0)], [a + d1 * ra, d1, Vector2(t1, 0)],
			[b + d1 * rb, d1, Vector2(t1, length * 0.5)], [b + d0 * rb, d0, Vector2(t0, length * 0.5)]]
		for k in [0, 2, 1, 0, 3, 2]:
			_vertex(st, q[k][0], q[k][1], q[k][2])

## A textured card. right/up are half-extents.
func _card(st: SurfaceTool, at: Vector3, right: Vector3, up: Vector3, normal: Vector3, color: Color) -> void:
	var q := [[at - right - up, Vector2(0, 1)], [at + right - up, Vector2(1, 1)], [at + right + up, Vector2(1, 0)], [at - right + up, Vector2(0, 0)]]
	for k in [0, 2, 1, 0, 3, 2]:
		_vertex(st, q[k][0], normal, q[k][1], color)

func _pine(far: bool) -> ArrayMesh:
	var trunk := _start()
	_limb(trunk, Vector3.ZERO, Vector3(0, 6.6, 0), 0.24, 0.03, 4 if far else 8)
	var needles := _start()
	var tiers := 6 if far else 13
	for tier in tiers:
		var t := float(tier) / (tiers - 1)
		var y := lerpf(1.5, 6.5, t)
		var reach := lerpf(2.1, 0.45, t)
		var count := 4 if far else 7
		for i in count:
			var angle := TAU * i / count + tier * 2.4 + _rng.randf_range(-0.25, 0.25)
			var out := Vector3(cos(angle), 0, sin(angle))
			var tip := out * reach * _rng.randf_range(0.8, 1.15) + Vector3(0, -reach * 0.28, 0)
			var wide := out.cross(Vector3.UP) * reach * (0.55 if far else 0.42)
			var at := Vector3(0, y, 0) + tip * 0.5
			# Darker toward the bottom and inside, like real self-shadowing.
			var shade := lerpf(0.72, 1.12, t)
			_card(needles, at, tip * 0.5, wide, (Vector3.UP * 1.2 + out).normalized(), Color(shade, shade, shade))
	_card(needles, Vector3(0, 6.7, 0), Vector3(0, 0.55, 0), Vector3(0.3, 0, 0), Vector3.UP, Color.WHITE)
	_card(needles, Vector3(0, 6.7, 0), Vector3(0, 0.55, 0), Vector3(0, 0, 0.3), Vector3.UP, Color.WHITE)
	var mesh := trunk.commit()
	needles.commit(mesh)
	mesh.surface_set_material(0, _bark(Color(0.8, 0.7, 0.62)))
	mesh.surface_set_material(1, _cutout("needles.png", 0.05))
	return mesh

func _broadleaf(far: bool, height: float, girth: float, leaf_tint: Color, bark_tint: Color) -> ArrayMesh:
	var trunk := _start()
	var fork := Vector3(0, height * 0.42, 0)
	_limb(trunk, Vector3.ZERO, fork, girth, girth * 0.7, 4 if far else 9)
	_limb(trunk, fork, Vector3(0.1, height * 0.78, 0), girth * 0.7, girth * 0.2, 4 if far else 7)
	var center := Vector3(0, height * 0.68, 0)
	var spread := Vector3(height * 0.34, height * 0.29, height * 0.34)
	if not far:
		for i in 6:
			var angle := TAU * i / 6.0 + _rng.randf()
			var start := Vector3(0, height * _rng.randf_range(0.36, 0.62), 0)
			var end := center + Vector3(cos(angle) * spread.x * 0.7, _rng.randf_range(-0.5, 0.8), sin(angle) * spread.z * 0.7)
			_limb(trunk, start, end, girth * 0.36, 0.02, 5)
	var leaves := _start()
	var count := 34 if far else 150
	var size := height * (0.15 if far else 0.085)
	for i in count:
		var dir := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()
		var depth := pow(_rng.randf(), 0.35)
		var at := center + dir * spread * depth
		var right := Vector3(_rng.randfn(), _rng.randfn() * 0.5, _rng.randfn()).normalized()
		var up := right.cross(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()).normalized()
		var light := lerpf(0.62, 1.18, clampf(dir.y * depth * 0.5 + 0.5, 0.0, 1.0))
		var tint := Color(leaf_tint.r * light, leaf_tint.g * light, leaf_tint.b * light)
		# Normals point out from the crown so it is lit as one soft mass.
		_card(leaves, at, right * size * 2.0 * 0.5, up * size, (dir + Vector3.UP * 0.35).normalized(), tint)
	var mesh := trunk.commit()
	leaves.commit(mesh)
	mesh.surface_set_material(0, _bark(bark_tint))
	mesh.surface_set_material(1, _cutout("leaves.png", 0.07))
	return mesh

func _bush() -> ArrayMesh:
	var st := _start()
	for i in 26:
		var dir := Vector3(_rng.randfn(), absf(_rng.randfn()), _rng.randfn()).normalized()
		var at := Vector3(0, 0.3, 0) + dir * Vector3(0.6, 0.45, 0.6) * _rng.randf_range(0.4, 1.0)
		var right := Vector3(_rng.randfn(), 0, _rng.randfn()).normalized()
		var light := lerpf(0.65, 1.05, dir.y)
		_card(st, at, right * 0.32, right.cross(dir).normalized() * 0.32, (dir + Vector3.UP * 0.5).normalized(), Color(light * 0.9, light, light * 0.85))
	var mesh := st.commit()
	mesh.surface_set_material(0, _cutout("leaves.png", 0.02))
	return mesh

func _grass() -> ArrayMesh:
	var st := _start()
	for i in 3:
		var right := Basis(Vector3.UP, i * PI / 3.0) * Vector3(0.34, 0, 0)
		_card(st, Vector3(0, 0.22, 0), right, Vector3(0, 0.24, 0), Vector3.UP, Color(0.78, 0.8, 0.72))
	var mesh := st.commit()
	mesh.surface_set_material(0, _cutout("grass.png", 0.12))
	return mesh

func _rock() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.8
	sphere.height = 1.6
	sphere.radial_segments = 16
	sphere.rings = 10
	var a := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.9
	var st := _start()
	st.set_smooth_group(0)
	for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
		var v := verts[i]
		v *= 1.0 + noise.get_noise_3dv(v) * 0.55 + noise.get_noise_3dv(v * 3.0) * 0.16
		v.y *= 0.65
		st.add_vertex(v + Vector3(0, 0.2, 0))
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/rock.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/rock_normal.jpg")
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.6
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	return mesh

func _spring() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var stone := _rock()
	var st := _start()
	for i in 11:
		var angle := TAU * i / 11.0
		var turn := Basis(Vector3.UP, angle * 2.3).scaled(Vector3.ONE * _rng.randf_range(0.28, 0.42))
		st.append_from(stone, 0, Transform3D(turn, Vector3(cos(angle), 0.02, sin(angle)) * Vector3(0.95, 1, 0.95)))
	st.commit(mesh)
	mesh.surface_set_material(0, stone.surface_get_material(0))
	var disc := CylinderMesh.new()
	disc.top_radius = 0.9
	disc.bottom_radius = 0.9
	disc.height = 0.12
	var water := SurfaceTool.new()
	water.append_from(disc, 0, Transform3D(Basis(), Vector3(0, 0.08, 0)))
	water.commit(mesh)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.34, 0.42)
	mat.roughness = 0.05
	mat.metallic = 0.3
	mesh.surface_set_material(1, mat)
	return mesh

func _berries() -> ArrayMesh:
	var mesh := (_bush() as ArrayMesh)
	var st := _start()
	var ball := SphereMesh.new()
	ball.radius = 0.055
	ball.height = 0.11
	ball.radial_segments = 6
	ball.rings = 3
	for i in 45:
		var dir := Vector3(_rng.randfn(), absf(_rng.randfn()), _rng.randfn()).normalized()
		st.append_from(ball, 0, Transform3D(Basis(), Vector3(0, 0.34, 0) + dir * Vector3(0.78, 0.62, 0.78)))
	st.commit(mesh)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.05, 0.12)
	mat.roughness = 0.35
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh

## Loose things, lying along X with their middle at the origin so a hand can hold them.
func _branch() -> ArrayMesh:
	var st := _start()
	var bend := Vector3(0.1, 0.13, 0.05)
	_limb(st, Vector3(-1.0, 0.08, 0), bend, 0.085, 0.07, 7)
	_limb(st, bend, Vector3(1.0, 0.09, -0.06), 0.07, 0.04, 7)
	_limb(st, Vector3(-0.35, 0.11, 0), Vector3(-0.05, 0.22, 0.42), 0.04, 0.012, 5)
	_limb(st, Vector3(0.45, 0.11, -0.02), Vector3(0.78, 0.2, -0.34), 0.035, 0.01, 5)
	var mesh := st.commit()
	mesh.surface_set_material(0, _bark(Color(1.5, 1.22, 0.95)))
	return mesh

## One big leaf, its edges curled up so it is not lost in the grass.
func _leaf() -> ArrayMesh:
	var st := _start()
	var middle := Vector3(0, 0.07, 0)
	var edge := []
	for i in 16:
		var a := TAU * i / 16.0
		# Wider near the stalk, drawn to a point at the tip.
		var wide := 0.4 * (1.0 - 0.25 * cos(a))
		edge.append(Vector3(cos(a) * (0.66 if i == 0 else 0.55), 0.15 + 0.09 * absf(sin(a)), sin(a) * wide))
	var rib := Color(0.66, 0.74, 0.28)
	var green := Color(0.36, 0.62, 0.16)
	for i in 16:
		for corner in [[middle, rib], [edge[(i + 1) % 16], green], [edge[i], green]]:
			_vertex(st, corner[0], Vector3.UP, Vector2.ZERO, corner[1])
	_limb(st, Vector3(-0.85, 0.06, 0), Vector3(-0.38, 0.13, 0), 0.025, 0.018, 5)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.8
	mesh.surface_set_material(0, mat)
	return mesh

## A curved piece off a trunk, pale inside.
func _slab() -> ArrayMesh:
	var outer := _start()
	var inner := _start()
	var strips := 6
	for i in strips:
		var q := []
		for k in [i, i + 1]:
			var across := float(k) / strips - 0.5
			var y := 0.2 - across * across * 0.6
			var z := across * 0.75
			q.append([Vector3(-0.72 - across * 0.12, y, z), Vector3(0.72 + across * 0.07, y, z), float(k) / strips])
		var faces := [[outer, 0.0], [inner, -0.06]]
		for face in faces:
			var down := Vector3(0, face[1], 0)
			var corners := [[q[0][0], Vector2(q[0][2], 0)], [q[1][0], Vector2(q[1][2], 0)], [q[1][1], Vector2(q[1][2], 0.8)], [q[0][1], Vector2(q[0][2], 0.8)]]
			for c in [0, 2, 1, 0, 3, 2]:
				_vertex(face[0], corners[c][0] + down, Vector3.UP, corners[c][1])
	var mesh := outer.commit()
	inner.commit(mesh)
	var rough := _bark(Color(0.9, 0.76, 0.66))
	rough.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pale := _bark(Color(2.0, 1.6, 1.05))
	pale.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, rough)
	mesh.surface_set_material(1, pale)
	return mesh

func _flower() -> ArrayMesh:
	var st := _start()
	var stem := Color(0.25, 0.42, 0.14)
	for right in [Vector3(0.008, 0, 0), Vector3(0, 0, 0.008)]:
		_card(st, Vector3(0, 0.14, 0), right, Vector3(0, 0.14, 0), Vector3.UP, stem)
	for i in 6:
		var a := Vector3(cos(TAU * i / 6.0), 0.15, sin(TAU * i / 6.0)) * 0.07
		var b := Vector3(cos(TAU * (i + 0.7) / 6.0), 0.15, sin(TAU * (i + 0.7) / 6.0)) * 0.07
		var head := Vector3(0, 0.29, 0)
		for v in [head, head + b, head + a]:
			_vertex(st, v, Vector3.UP, Vector2.ZERO)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh
