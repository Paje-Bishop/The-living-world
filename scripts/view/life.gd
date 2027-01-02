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
## The spring or bush being looked at, by id. Empty when none. Never set together with a person.
var selected_place := ""
var marker: MeshInstance3D
var _terrain: WorldTerrain
## Food bushes that can be drawn picked bare, by source id.
var bushes := {}
var following := false
var saves := SaveGame.new()
var _since_save := 0.0
## Name of a save that could not be used and was set aside. Empty normally.
var refused := ""

func setup(terrain: WorldTerrain, scenery: Scenery, world_seed: int) -> void:
	_terrain = terrain
	_make_marker()
	navigation.build(terrain, scenery.tree_positions)
	state.find_path = navigation.path
	for t in scenery.tree_positions:
		state.add_tree(Vector2(t.x, t.z))
	var spring := _open_spot(terrain, Vector2(-7, -5))
	var camp := _open_spot(terrain, Vector2(8, 3))
	state.add_source("spring-1", spring)
	var berries := _open_spot(terrain, Vector2(10, -6))
	# Born so that she turns 25 on the second day.
	state.add_person("person-1", "Mara", -9124, camp, 58, 30, 10)
	state.add_person("person-2", "Ivo", -11415, _open_spot(terrain, Vector2(-9, 7)), 20, 57, 30)
	state.add_source("berries-1", berries, "food")
	_add_landmarks(terrain, scenery, camp)
	state.seed_value = world_seed
	state.world_id = "%x-%08x" % [int(Time.get_unix_time_from_system()), randi()]
	var mesh := MeshInstance3D.new()
	mesh.mesh = scenery.library.mesh("spring")
	mesh.position = Vector3(spring.x, terrain.height_at(spring.x, spring.y), spring.y)
	add_child(mesh)
	var bush := MeshInstance3D.new()
	bush.mesh = scenery.library.mesh("berries")
	bush.position = Vector3(berries.x, terrain.height_at(berries.x, berries.y), berries.y)
	add_child(bush)
	# A borrowed bush model is left as it is; only ours knows which part is the berries.
	if not scenery.library.has_override("berries"):
		bushes["berries-1"] = {"node": bush, "ripe": bush.mesh, "bare": _without_last_surface(bush.mesh)}
	for p in state.people:
		var view := PersonView.new()
		add_child(view)
		view.setup(p, terrain, scenery.library)
		views.append(view)

## Two places to walk to from camp: the water's edge and the nearest trees.
func _add_landmarks(terrain: WorldTerrain, scenery: Scenery, camp: Vector2) -> void:
	var toward := (WorldTerrain.LAKE - camp).normalized()
	var shore := camp
	for r in range(1, 30):
		var at := (camp + toward * r).round()
		if terrain.height_at(at.x, at.y) < 0.35:
			break
		# The bank slopes, so this allows more than _open_spot does.
		if not navigation.grid.is_point_solid(Vector2i(at)) and terrain.steepness_at(at.x, at.y) < 0.6:
			shore = at
	if shore != camp and not navigation.path(camp, shore).is_empty():
		state.add_landmark("shore", shore, "walking to the water's edge", "watching the water")
	var nearest := Vector2.INF
	for t in scenery.tree_positions:
		if camp.distance_to(Vector2(t.x, t.z)) < camp.distance_to(nearest):
			nearest = Vector2(t.x, t.z)
	if nearest != Vector2.INF:
		var edge := _open_spot(terrain, nearest.move_toward(camp, 3.0))
		if not navigation.path(camp, edge).is_empty():
			state.add_landmark("trees", edge, "walking to the trees", "looking at the trees")

func _without_last_surface(full: Mesh) -> ArrayMesh:
	var bare := ArrayMesh.new()
	for i in full.get_surface_count() - 1:
		bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, full.surface_get_arrays(i))
		bare.surface_set_material(i, full.surface_get_material(i))
	return bare

## Berries show while there are any to pick.
func _show_stock() -> void:
	for s in state.sources:
		if bushes.has(s.id):
			var b: Dictionary = bushes[s.id]
			b.node.mesh = b.ripe if s.stock > 0 else b.bare

func _open_spot(terrain: WorldTerrain, near: Vector2) -> Vector2:
	for r in 20:
		for i in 16:
			var at := (near + Vector2.from_angle(TAU * i / 16.0) * r).round()
			if not navigation.grid.is_point_solid(Vector2i(at)) and terrain.steepness_at(at.x, at.y) < 0.25:
				return at
	return near

## Loads the newest save that works and returns it; empty if none did. A file that cannot be
## used is kept under another name.
func load_saved() -> Dictionary:
	for candidate in [saves.path, saves.path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var data := saves.parse(candidate)
		if not data.is_empty() and state.apply_dict(data):
			for v in views:
				v.snap()
			return data
		var kept := saves.set_aside(candidate)
		if kept != "":
			refused = kept.get_file()
			push_warning("Save could not be used; kept as " + refused)
	return {}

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
	_show_stock()
	for v in views:
		v.other = null
		var facing: String = v.person.hail_to if v.person.hail_left > 0 else v.person.target
		for o in views:
			if o != v and o.person.id == facing:
				v.other = o
		v.refresh(delta * maxf(1.0, pace), running and not held)

func _make_marker() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 1.5
	ring.outer_radius = 1.75
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.55)
	marker = MeshInstance3D.new()
	marker.mesh = ring
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	add_child(marker)

func place_position(source: Dictionary) -> Vector3:
	var at: Vector2 = source.position
	return Vector3(at.x, _terrain.height_at(at.x, at.y), at.y)

## An id that is not there leaves nothing selected.
func select_place(id: String) -> void:
	selected = null
	following = false
	selected_place = ""
	for s in state.sources:
		if s.id == id:
			selected_place = id
			marker.position = place_position(s) + Vector3(0, 0.25, 0)

## The next spring or bush, as a position to look at. Null when there are none.
func next_place() -> Variant:
	if state.sources.is_empty():
		selected_place = ""
		return null
	var i := -1
	for k in state.sources.size():
		if state.sources[k].id == selected_place:
			i = k
	var s: Dictionary = state.sources[(i + 1) % state.sources.size()]
	select_place(s.id)
	return place_position(s)

func clear_selection() -> void:
	selected = null
	selected_place = ""
	following = false

func select_next() -> void:
	selected_place = ""
	var i := views.find(selected)
	selected = views[(i + 1) % views.size()]
	following = true

func describe(v: PersonView) -> String:
	var p := v.person
	var doing := String(p.activity)
	for o in views:
		if p.hail_left > 0 and o.person.id == p.hail_to:
			doing = "waving to " + String(o.person.name)
	var lines := ["%s, %d" % [p.name, state.age(p)], doing.left(1).to_upper() + doing.substr(1)]
	var why := state.why_text(p)
	if why != "":
		lines.append(why)
	lines.append(state.need_text(p))
	lines.append_array(state.recent_lines(p.id))
	lines.append("N  next person   Esc  close")
	return "\n".join(lines)

## What a spring or bush is, who wants it and who used it last.
func describe_place(id: String) -> String:
	return "\n".join(state.place_lines(id) + ["B  next place   Esc  close"])
