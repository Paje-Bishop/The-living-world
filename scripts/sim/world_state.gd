class_name WorldState
extends RefCounted
## The truth about the world: time, people, water, what happened.
## No nodes, meshes or cameras in here, so graphics can be replaced without touching it.

const START_MINUTE := 8 * 60
const MINUTES_PER_DAY := 1440
const DAYS_PER_YEAR := 365
const THIRST_EVERY := 10  # game minutes per point
const THIRSTY_AT := 60
const DRINK_RELIEF := 45
const DRINK_MINUTES := 3
const REACH := 1.8
const WALK_SPEED := 1.6  # metres per game minute

var minute := START_MINUTE
var people: Array[Dictionary] = []
var sources: Array[Dictionary] = []
var events: Array[Dictionary] = []
## Given (from, to), returns points to walk through. Empty means no way there.
var find_path := func(from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([from, to])

var _leftover := 0.0

func day() -> int:
	return minute / MINUTES_PER_DAY

func clock_text() -> String:
	var m := minute % MINUTES_PER_DAY
	return "Day %d  %02d:%02d" % [day() + 1, m / 60, m % 60]

func age(person: Dictionary) -> int:
	return maxi(0, floori(float(day() - int(person.birth_day)) / DAYS_PER_YEAR))

func add_person(id: String, person_name: String, birth_day: int, position: Vector2, thirst: int) -> Dictionary:
	var p := {"id": id, "name": person_name, "birth_day": birth_day, "position": position, "thirst": thirst,
		"activity": "idle", "path": PackedVector2Array(), "timer": 0, "home": position}
	people.append(p)
	return p

func add_source(id: String, position: Vector2) -> Dictionary:
	var s := {"id": id, "position": position, "available": true}
	sources.append(s)
	return s

## Move time forward. Whole minutes are processed one at a time so nothing is skipped.
func advance(game_minutes: float) -> void:
	_leftover += game_minutes
	while _leftover >= 1.0:
		_leftover -= 1.0
		step()

## How far into the next minute we are, for smooth drawing.
func partial() -> float:
	return _leftover

func step() -> void:
	minute += 1
	for p in people:
		if minute % THIRST_EVERY == 0:
			p.thirst = mini(100, p.thirst + 1)
		_live(p)

func _live(p: Dictionary) -> void:
	match p.activity:
		"drinking":
			p.timer -= 1
			if p.timer <= 0:
				_finish_drink(p)
		"walking to water", "going home":
			_walk(p)
		_:
			if p.thirst >= THIRSTY_AT:
				_seek_water(p)

func _nearest_source(p: Dictionary) -> Dictionary:
	var best := {}
	for s in sources:
		if s.available and (best.is_empty() or p.position.distance_to(s.position) < p.position.distance_to(best.position)):
			best = s
	return best

func _seek_water(p: Dictionary) -> void:
	var s := _nearest_source(p)
	if not s.is_empty():
		var path: PackedVector2Array = find_path.call(p.position, s.position)
		if not path.is_empty():
			p.path = path
			p.activity = "walking to water"
			return
	p.activity = "looking for water"

func _walk(p: Dictionary) -> void:
	var left := WALK_SPEED
	var path: PackedVector2Array = p.path
	while left > 0.0 and not path.is_empty():
		var gap: float = p.position.distance_to(path[0])
		p.position = p.position.move_toward(path[0], left)
		left -= gap
		if left >= 0.0:
			path.remove_at(0)
	p.path = path
	var s := _nearest_source(p)
	if p.activity == "walking to water":
		if s.is_empty():
			p.path = PackedVector2Array()
			p.activity = "looking for water"
		elif p.position.distance_to(s.position) <= REACH:
			p.path = PackedVector2Array()
			p.activity = "drinking"
			p.timer = DRINK_MINUTES
		elif path.is_empty():
			p.activity = "looking for water"
	elif path.is_empty():
		p.activity = "idle"

func _finish_drink(p: Dictionary) -> void:
	var s := _nearest_source(p)
	if s.is_empty() or p.position.distance_to(s.position) > REACH:
		p.activity = "looking for water"
		return
	var before: int = p.thirst
	p.thirst = maxi(0, before - DRINK_RELIEF)
	events.append({"minute": minute, "person": p.id, "type": "drank", "source": s.id, "before": before, "after": p.thirst, "when": clock_text()})
	p.path = find_path.call(p.position, p.home)
	p.activity = "going home" if not p.path.is_empty() else "idle"

func thirst_text(p: Dictionary) -> String:
	if p.thirst >= THIRSTY_AT:
		return "Thirsty"
	return "A little dry" if p.thirst >= 40 else "Not thirsty"
