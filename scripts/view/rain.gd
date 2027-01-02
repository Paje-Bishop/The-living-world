class_name RainView
extends CPUParticles3D
## Falling rain around wherever you are looking. Reads nothing and changes nothing.

func _init() -> void:
	var streak := QuadMesh.new()
	streak.size = Vector2(0.025, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(0.75, 0.83, 0.95, 0.45)
	streak.material = mat
	mesh = streak
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	direction = Vector3.DOWN
	spread = 2.0
	gravity = Vector3.ZERO
	initial_velocity_min = 13.0
	initial_velocity_max = 16.0
	lifetime = 1.0
	preprocess = 1.0
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitting = false
	visible = false

## Rain over an area "wide" metres to each side of "at". Still while time is stopped.
func show_rain(raining: bool, at: Vector3, wide: float, drops: int, moving: bool) -> void:
	if amount != drops:
		amount = drops
	position = at + Vector3(0, 12, 0)
	emission_box_extents = Vector3(wide, 1.0, wide)
	speed_scale = 1.0 if moving else 0.0
	visible = raining
	emitting = raining
