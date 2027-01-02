class_name PersonView
extends Node3D
## How one person looks. Reads the world state and never changes it.
## Drop assets/models/person.glb in to replace the built-in figure; animations named
## "idle", "walk", "drink", "eat", "sit" and "sleep" are played if the file has them.

var person: Dictionary
var terrain: WorldTerrain
var label: Label3D
## Whoever they are greeting just now, or null.
var other: PersonView
var body := Node3D.new()
var animation: AnimationPlayer
var _limbs: Array[Node3D] = []
var _phase := 0.0
var _look := 0.0
var _wave := 0.0
## The built-in figure's materials and their dry colors, so rain can darken them.
var _dry := {}
var _shown_wet := 0
## A faint copy of the figure drawn through leaves, so someone under a tree can still be found.
var _through := StandardMaterial3D.new()
var _showing_through := false
## Whether this is the person being looked at, which is when they show through leaves.
var picked := false
## What they are carrying, drawn in front of them.
var _held := MeshInstance3D.new()

func setup(p: Dictionary, t: WorldTerrain, library: ModelLibrary) -> void:
	person = p
	terrain = t
	add_child(body)
	_through.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_through.no_depth_test = true
	_through.albedo_color = Color(1.0, 0.86, 0.6, 0.4)
	var custom := library.scene("person")
	if custom != null:
		body.add_child(custom)
		animation = custom.find_child("AnimationPlayer", true, false) as AnimationPlayer
	else:
		_build_figure()
	label = Label3D.new()
	label.text = p.name
	label.position.y = 2.15
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Same size on screen however far away, so people are easy to find.
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.no_depth_test = true
	label.outline_size = 12
	add_child(label)
	_held.visible = false
	body.add_child(_held)
	position = _spot()

## Show what is in their arms; null for nothing.
func hold(kind: String, mesh: Mesh) -> void:
	_held.visible = mesh != null
	if mesh == null:
		return
	_held.mesh = mesh
	# The long ones go across the body, clear of the legs.
	_held.position = Vector3(0, 1.0, -0.36)
	_held.rotation = Vector3(0.9, 0, 0) if kind != "branch" else Vector3(0, 0, 0.12)
	_held.scale = Vector3.ONE * (0.75 if kind != "leaf" else 0.6)

func _spot() -> Vector3:
	var at: Vector2 = person.position
	return Vector3(at.x, terrain.height_at(at.x, at.y), at.y)

func _part(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.material_override = mat
	parent.add_child(m)
	_dry[mat] = color

func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	return c

func _joint(at: Vector3) -> Node3D:
	var j := Node3D.new()
	j.position = at
	body.add_child(j)
	_limbs.append(j)
	return j

func _build_figure() -> void:
	var skin := Color(0.72, 0.52, 0.38)
	var tunic := Color(0.45, 0.22, 0.18) if person.id == "person-1" else Color(0.18, 0.30, 0.45)
	var cloth := Color(0.20, 0.22, 0.28)
	_part(body, _capsule(0.19, 0.68), Vector3(0, 1.17, 0), tunic)
	var head := SphereMesh.new()
	head.radius = 0.14
	head.height = 0.3
	_part(body, head, Vector3(0, 1.66, 0), skin)
	var hair := SphereMesh.new()
	hair.radius = 0.155
	hair.height = 0.3
	_part(body, hair, Vector3(0, 1.70, 0.045), Color(0.14, 0.09, 0.06))
	for side in [-1.0, 1.0]:
		var leg := _joint(Vector3(side * 0.10, 0.88, 0))
		_part(leg, _capsule(0.085, 0.9), Vector3(0, -0.44, 0), cloth)
	for side in [-1.0, 1.0]:
		var arm := _joint(Vector3(side * 0.26, 1.42, 0))
		_part(arm, _capsule(0.06, 0.66), Vector3(0, -0.29, 0), skin)

## Jump straight to where the world says they are.
func snap() -> void:
	position = _spot()

func refresh(delta: float, running: bool) -> void:
	var target := _spot()
	var move := target - position
	position = position.lerp(target, minf(1.0, delta * 8.0))
	var under: bool = person.activity == "sheltering"
	var through: bool = under and picked
	if through != _showing_through:
		_showing_through = through
		for mat: StandardMaterial3D in _dry:
			mat.next_pass = _through if through else null
	var wet := int(person.get("wet", 0))
	if wet != _shown_wet:
		_shown_wet = wet
		for mat: StandardMaterial3D in _dry:
			mat.albedo_color = (_dry[mat] as Color).darkened(0.45 * wet / 100.0)
	var hailing: bool = int(person.get("hail_left", 0)) > 0
	var walking: bool = not hailing and (String(person.activity).begins_with("walking") or person.activity == "going home")
	var busy: bool = person.activity in ["drinking", "eating"]
	var asleep: bool = person.activity == "sleeping"
	var sitting: bool = person.activity == "sitting"
	# Turning from side to side, only while time runs.
	if running and person.activity == "looking around":
		var tick := minf(delta, 0.1)
		_look += tick * 1.3
		body.rotation.y += cos(_look) * tick * 1.3
	# People greeting turn to each other; someone waving turns to who they wave at.
	if running and other != null and (hailing or person.activity == "greeting"):
		var to := other.position - position
		if Vector2(to.x, to.z).length() > 0.1:
			body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 6.0))
	label.text = person.name + (" (asleep)" if asleep else (" (sheltering)" if under else ""))
	label.position.y = 0.9 if asleep else 2.15
	if walking and Vector2(move.x, move.z).length() > 0.02:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-move.x, -move.z), minf(1.0, delta * 8.0))
	if animation != null:
		var clip := "walk" if walking else (("drink" if person.activity == "drinking" else "eat") if busy else "idle")
		if asleep:
			clip = "sleep"
		elif sitting and animation.has_animation("sit"):
			clip = "sit"
		# A model with no sleeping animation is laid down instead.
		var lay: bool = asleep and not animation.has_animation("sleep")
		body.rotation.x = -PI / 2.0 if lay else 0.0
		body.position.y = 0.2 if lay else 0.0
		# The model's clips stop when time does.
		animation.speed_scale = 1.0 if running else 0.0
		if lay:
			# Hold the first frame of standing still, so a walk does not carry on lying down.
			if animation.is_playing() and animation.has_animation("idle"):
				animation.play("idle")
				animation.seek(0.0, true)
			animation.pause()
		elif animation.has_animation(clip) and (animation.current_animation != clip or not animation.is_playing()):
			animation.play(clip)
		return
	if running and walking:
		_phase += delta * 7.0
	if running and hailing:
		_wave += minf(delta, 0.1) * 9.0
	var swing := sin(_phase) * 0.55 if walking else 0.0
	for i in _limbs.size():
		_limbs[i].rotation.x = swing * (1.0 if i % 3 == 0 else -1.0)
		# The first two joints are the legs: out in front and apart, knees wide. Arms prop them up.
		var splay := 0.0
		if sitting:
			_limbs[i].rotation.x = PI / 2.0 if i < 2 else -0.6
			splay = (0.75 if i == 0 else -0.75) if i < 2 else 0.0
		_limbs[i].rotation.y = splay
		# One arm raised in greeting, or held lower and waved in passing.
		var raised := 0.0
		if i == 3:
			raised = 2.5 if person.activity == "greeting" else (2.0 + sin(_wave) * 0.45 if hailing else 0.0)
		_limbs[i].rotation.z = raised
	var lean := -PI / 2.0 if asleep else (-0.5 if busy else 0.0)
	body.rotation.x = lerpf(body.rotation.x, lean, minf(1.0, delta * 5.0))
	body.position.y = lerpf(body.position.y, 0.2 if asleep else (-0.72 if sitting else 0.0), minf(1.0, delta * 5.0))
