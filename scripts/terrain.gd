class_name WorldTerrain
extends Node3D
## The shared ground. Everything asks height_at() so the views never disagree.

const SIZE := 200
const HALF := 100.0
const WATER_LEVEL := 0.0
const LAKE := Vector2(18.0, -16.0)

var heights := PackedFloat32Array()
var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()

func build(world_seed: int) -> void:
	_hills.seed = world_seed
	_hills.frequency = 0.016
	_detail.seed = world_seed + 1
	_detail.frequency = 0.07
	heights.resize((SIZE + 1) * (SIZE + 1))
	for z in SIZE + 1:
		for x in SIZE + 1:
			heights[z * (SIZE + 1) + x] = _shape(x - HALF, z - HALF)
	_build_mesh()
	_build_collision()

func _shape(x: float, z: float) -> float:
	var h := 2.6 + _hills.get_noise_2d(x, z) * 9.0 + _detail.get_noise_2d(x, z) * 0.7
	# A gentle meadow where the player arrives.
	h = lerpf(2.2 + _detail.get_noise_2d(x, z) * 0.25, h, smoothstep(8.0, 30.0, Vector2(x, z).length()))
	# Lake.
	var lake_d := Vector2(x, z).distance_to(LAKE)
	h = lerpf(-2.2, h, smoothstep(6.0, 20.0, lake_d))
	# Distant ridge, then the coast falls into the sea.
	var r := Vector2(x, z).length()
	h += smoothstep(52.0, 72.0, r) * (1.0 - smoothstep(78.0, 92.0, r)) * maxf(0.0, _hills.get_noise_2d(z, x) + 0.35) * 16.0
	return lerpf(h, -4.0, smoothstep(80.0, 98.0, r))

func height_at(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, SIZE - 0.001)
	var fz := clampf(z + HALF, 0.0, SIZE - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var a := heights[iz * (SIZE + 1) + ix]
	var b := heights[iz * (SIZE + 1) + ix + 1]
	var c := heights[(iz + 1) * (SIZE + 1) + ix]
	var d := heights[(iz + 1) * (SIZE + 1) + ix + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)

func steepness_at(x: float, z: float) -> float:
	var dx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var dz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

func _color_at(x: float, z: float) -> Color:
	var h := height_at(x, z)
	var n := _detail.get_noise_2d(x * 1.7, z * 1.7)
	var grass := Color(0.27, 0.45, 0.16).lerp(Color(0.47, 0.57, 0.21), clampf(n + 0.5, 0.0, 1.0))
	var sand := Color(0.76, 0.68, 0.47)
	var rock := Color(0.46, 0.43, 0.40)
	var c := sand.lerp(grass, smoothstep(0.35, 1.1, h))
	c = c.lerp(rock, smoothstep(0.55, 1.0, steepness_at(x, z)))
	c = c.lerp(rock.lightened(0.25), smoothstep(12.0, 17.0, h))
	return c

func _build_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in SIZE + 1:
		for x in SIZE + 1:
			var wx := x - HALF
			var wz := z - HALF
			st.set_color(_color_at(wx, wz))
			st.add_vertex(Vector3(wx, heights[z * (SIZE + 1) + x], wz))
	for z in SIZE:
		for x in SIZE:
			var i := z * (SIZE + 1) + x
			for k in [i, i + 1, i + SIZE + 1, i + 1, i + SIZE + 2, i + SIZE + 1]:
				st.add_index(k)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

func _build_collision() -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = SIZE + 1
	shape.map_depth = SIZE + 1
	shape.map_data = heights
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)
