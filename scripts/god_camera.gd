class_name GodCamera
extends Node3D
## The view from above. Looks at the same world the player walks in.

var terrain: WorldTerrain
var camera: Camera3D
var active := false
var focus := Vector3.ZERO
var yaw := 0.6
var pitch := 0.85
var distance := 55.0

func setup(t: WorldTerrain) -> void:
	terrain = t
	camera = Camera3D.new()
	camera.far = 2500.0
	add_child(camera)
	_place()

func turn(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.005
	pitch = clampf(pitch + delta_px.y * 0.004, 0.3, 1.45)

func zoom(amount: float) -> void:
	distance = clampf(distance * (1.0 + amount), 10.0, 150.0)

func _process(delta: float) -> void:
	if active:
		var move := Input.get_vector("left", "right", "forward", "back")
		var world := Basis(Vector3.UP, yaw) * Vector3(move.x, 0, move.y)
		focus += world * delta * distance * (1.1 if Input.is_action_pressed("run") else 0.6)
		focus.x = clampf(focus.x, -90, 90)
		focus.z = clampf(focus.z, -90, 90)
		yaw += Input.get_axis("look_right", "look_left") * delta * 1.6
		pitch = clampf(pitch + Input.get_axis("look_up", "look_down") * delta, 0.3, 1.45)
		zoom(Input.get_axis("zoom_in", "zoom_out") * delta * 1.2)
	_place()

func _place() -> void:
	focus.y = maxf(terrain.height_at(focus.x, focus.z), 0.0)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	var pos := focus + offset
	pos.y = maxf(pos.y, terrain.height_at(pos.x, pos.z) + 3.0)
	camera.look_at_from_position(pos, focus)
