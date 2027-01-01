class_name Player
extends CharacterBody3D
## The incarnated body: first-person walking.

const WALK := 4.2
const RUN := 7.5
const JUMP := 4.6
const GRAVITY := 12.0
const DEEPEST_WADE := -1.1
const EDGE := 96.0

var terrain: WorldTerrain
var camera: Camera3D
var active := false
var yaw := 0.0
var pitch := 0.0
var sensitivity := 1.0
var _bob := 0.0
## Held still, though you can still look around.
var frozen := false
var can_jump := true
## Optional (from, to) check on the ground plane. A step it refuses is not taken.
var may_stand := Callable()
signal walked

func setup(t: WorldTerrain) -> void:
	terrain = t
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	col.shape = capsule
	col.position.y = 0.85
	add_child(col)
	camera = Camera3D.new()
	camera.position.y = 1.6
	camera.far = 2500.0
	add_child(camera)
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.4
	respawn()

func respawn() -> void:
	position = Vector3(0, terrain.height_at(0, 0) + 0.1, 0)
	velocity = Vector3.ZERO
	# Face the lake.
	yaw = atan2(-WorldTerrain.LAKE.x, -WorldTerrain.LAKE.y)
	pitch = -0.05
	_apply_look()

func place(at: Vector3, facing: float, tilt: float) -> void:
	position = at
	velocity = Vector3.ZERO
	yaw = facing
	pitch = tilt
	_apply_look()

func look(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.0025 * sensitivity
	pitch = clampf(pitch - delta_px.y * 0.0025 * sensitivity, -1.45, 1.45)
	_apply_look()

func _apply_look() -> void:
	rotation.y = yaw
	camera.rotation.x = pitch

func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if active:
		input = Input.get_vector("left", "right", "forward", "back")
		look(Input.get_vector("look_left", "look_right", "look_up", "look_down") * 900.0 * delta)
	var dir := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	var speed := RUN if active and Input.is_action_pressed("run") else WALK
	if position.y < -0.3:
		speed *= 0.6
	velocity.x = move_toward(velocity.x, dir.x * speed, 40.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, 40.0 * delta)
	if not active or frozen:
		# A body you have left stands still; it does not coast.
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif active and not frozen and can_jump and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP
	var before := position
	move_and_slide()
	# Stay out of deep water and on the island.
	var deeper := terrain.height_at(position.x, position.z) < terrain.height_at(before.x, before.z)
	if (deeper and terrain.height_at(position.x, position.z) < DEEPEST_WADE) or Vector2(position.x, position.z).length() > EDGE:
		position.x = before.x
		position.z = before.z
	if may_stand.is_valid():
		_keep_to_ground(before)
	if position.y < -8.0:
		respawn()
	if is_on_floor() and input != Vector2.ZERO and not frozen:
		_bob += delta * speed * 2.0
	camera.position.y = 1.6 + sin(_bob) * 0.035
	walked.emit()

## Refused ground stops you, but you can still slide along its edge.
func _keep_to_ground(before: Vector3) -> void:
	var from := Vector2(before.x, before.z)
	var to := Vector2(position.x, position.z)
	for step in [to, Vector2(to.x, from.y), Vector2(from.x, to.y)]:
		if may_stand.call(from, step):
			position.x = step.x
			position.z = step.y
			return
	position.x = from.x
	position.z = from.y
