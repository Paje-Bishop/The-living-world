class_name Life
extends Node3D
## Joins the world state to the scene: runs time and draws the people and the spring.

const SPEEDS := Tuning.SPEEDS

var state := WorldState.new()
var views: Array[PersonView] = []
var navigation := Navigation.new()
var running := true
## True on the title screen: the world waits until you are in it.
var held := false
var speed_index := 0
var selected: PersonView
var following := false
var saves := SaveGame.new()
var _since_save := 0.0

func setup(terrain: WorldTerrain, scenery: Scenery) -> void:
	navigation.build(terrain, scenery.tree_positions)
	state.find_path = navigation.path
	var spring := _open_spot(terrain, Vector2(-7, -5))
	var camp := _open_spot(terrain, Vector2(8, 3))
	state.add_source("spring-1", spring)
	var berries := _open_spot(terrain, Vector2(10, -6))
	# Born so that she turns 25 on the second day.
	state.add_person("person-1", "Mara", -9124, camp, 58, 30, 10)
	state.add_person("person-2", "Ivo", -11415, _open_spot(terrain, Vector2(-9, 7)), 20, 57, 30)
	state.add_source("berries-1", berries, "food")
	var mesh := MeshInstance3D.new()
	mesh.mesh = scenery.library.mesh("spring")
	mesh.position = Vector3(spring.x, terrain.height_at(spring.x, spring.y), spring.y)
	add_child(mesh)
	var bush := MeshInstance3D.new()
	bush.mesh = scenery.library.mesh("berries")
	bush.position = Vector3(berries.x, terrain.height_at(berries.x, berries.y), berries.y)
	add_child(bush)
	for p in state.people:
		var view := PersonView.new()
		add_child(view)
		view.setup(p, terrain, scenery.library)
		views.append(view)

func _open_spot(terrain: WorldTerrain, near: Vector2) -> Vector2:
	for r in 20:
		for i in 16:
			var at := (near + Vector2.from_angle(TAU * i / 16.0) * r).round()
			if not navigation.grid.is_point_solid(Vector2i(at)) and terrain.steepness_at(at.x, at.y) < 0.25:
				return at
	return near

func load_saved() -> bool:
	var data := saves.read()
	if data.is_empty() or not state.apply_dict(data):
		return false
	for v in views:
		v.snap()
	return true

func save(extra := {}) -> void:
	var data := state.to_dict()
	data.merge(extra)
	saves.write(data)
	_since_save = 0.0

## Autosave is due.
func wants_save() -> bool:
	return _since_save > Tuning.AUTOSAVE_SECONDS

func speed() -> float:
	return SPEEDS[speed_index] if running else 0.0

func _process(delta: float) -> void:
	var pace := 0.0 if held else speed()
	state.advance(delta * pace * Tuning.MINUTES_PER_SECOND)
	_since_save += delta
	for v in views:
		v.refresh(delta * maxf(1.0, pace), running and not held)

func select_next() -> void:
	var i := views.find(selected)
	selected = views[(i + 1) % views.size()]
	following = true

func describe(v: PersonView) -> String:
	var p := v.person
	var lines := ["%s, %d" % [p.name, state.age(p)], String(p.activity).capitalize()]
	var why := state.why_text(p)
	if why != "":
		lines.append(why)
	lines.append(state.need_text(p))
	var shown := 0
	for i in range(state.events.size() - 1, -1, -1):
		var e: Dictionary = state.events[i]
		if e.person == p.id:
			lines.append("%s: %s" % [String(e.type).capitalize(), WorldState.time_text(e.minute)])
			shown += 1
			if shown == 3:
				break
	lines.append("N  next person   Esc  close")
	return "\n".join(lines)
