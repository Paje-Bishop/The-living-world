class_name Life
extends Node3D
## Joins the world state to the scene: runs time and draws the people and the spring.

const SPEEDS := [1.0, 5.0, 20.0]

var state := WorldState.new()
var views: Array[PersonView] = []
var navigation := Navigation.new()
var running := true
var speed_index := 0
var selected: PersonView
var following := false

func setup(terrain: WorldTerrain, scenery: Scenery) -> void:
	navigation.build(terrain, scenery.tree_positions)
	state.find_path = navigation.path
	var spring := _open_spot(terrain, Vector2(-7, -5))
	var camp := _open_spot(terrain, Vector2(8, 3))
	state.add_source("spring-1", spring)
	# Born so that she turns 25 on the second day.
	state.add_person("person-1", "Mara", -9124, camp, 58)
	var mesh := MeshInstance3D.new()
	mesh.mesh = scenery.library.mesh("spring")
	mesh.position = Vector3(spring.x, terrain.height_at(spring.x, spring.y), spring.y)
	add_child(mesh)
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

func speed() -> float:
	return SPEEDS[speed_index] if running else 0.0

func _process(delta: float) -> void:
	# One game minute per real second at normal speed.
	state.advance(delta * speed())
	for v in views:
		v.refresh(delta * maxf(1.0, speed()), running)

func describe(v: PersonView) -> String:
	var p := v.person
	var lines := ["%s, %d" % [p.name, state.age(p)], String(p.activity).capitalize(), state.thirst_text(p)]
	for i in range(state.events.size() - 1, -1, -1):
		if state.events[i].person == p.id:
			lines.append("Last drink: " + state.events[i].when)
			break
	lines.append("F  %s" % ("stop following" if following else "follow"))
	return "\n".join(lines)
