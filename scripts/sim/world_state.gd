class_name WorldState
extends RefCounted
## The truth about the world: time, people, places to drink and eat, what happened.
## No nodes, meshes or cameras in here, so graphics can be replaced without touching it.

const SAVE_VERSION := 1
const START_MINUTE := Tuning.START_MINUTE
const MINUTES_PER_DAY := 1440
const DAYS_PER_YEAR := 365
const REACH := Tuning.REACH
const WALK_SPEED := Tuning.WALK_SPEED
const MAX_EVENTS := 500
const NEEDS := Tuning.NEEDS

var minute := START_MINUTE
var people: Array[Dictionary] = []
var sources: Array[Dictionary] = []
var events: Array[Dictionary] = []
## Places worth a walk when there is nothing else to do. Part of the island, so not saved.
var landmarks: Array[Dictionary] = []
## Trunks, whose branches keep the rain off. Part of the island, so not saved.
var trees: Array[Vector2] = []
## How far each trunk keeps the ground dry, by its position. Also part of the island.
var crowns := {}
## Loose things that can be picked up, each one thing with its own id:
## {"id", "kind", "position", "holder", "by", "moved", "slot", "trunk"}. "holder" is who has
## it, or empty; "by" and "moved" are who last handled it and when. "slot" is the side of
## "trunk" it is wedged into (0 to 3), or -1. What someone carries and what a roof is made
## of are read from here and nowhere else, so nothing can be in two places.
var pieces: Array[Dictionary] = []
## Which world this is and what it grew from. A save from before these keeps the ones given
## at setup. Every event gets the next number, which is never used again.
var world_id := ""
var seed_value := 0
var next_event := 1
## "a|b" (ids in order) to the minute those two last noticed each other.
var met := {}
## What each person remembers of others, one direction at a time: knows[who][whom] is
## {"event", "minute", "where", "hailed"}. Its own facts, so it outlives the event history.
var knows := {}
## Given (from, to), returns points to walk through. Empty means no way there.
var find_path := func(from: Vector2, to: Vector2) -> PackedVector2Array: return PackedVector2Array([from, to])

## Id of the person a player is walking as. Their own will is set aside; their needs still
## grow. Not saved.
var possessed := ""
## How the last meal or drink taken by hand ended, for the screen to show and clear.
var use_note := ""

var _leftover := 0.0

func day() -> int:
	return minute / MINUTES_PER_DAY

static func time_text(at_minute: int) -> String:
	var m := at_minute % MINUTES_PER_DAY
	return "Day %d  %02d:%02d" % [at_minute / MINUTES_PER_DAY + 1, m / 60, m % 60]

func clock_text() -> String:
	return time_text(minute)

func age(person: Dictionary) -> int:
	return maxi(0, floori(float(day() - int(person.birth_day)) / DAYS_PER_YEAR))

func add_person(id: String, person_name: String, birth_day: int, position: Vector2, thirst: int, hunger := 0, tiredness := 0) -> Dictionary:
	var p := {"id": id, "name": person_name, "birth_day": birth_day, "position": position, "thirst": thirst,
		"hunger": hunger, "tiredness": tiredness, "slept_from": 0, "why": "", "activity": "idle", "need": "", "target": "", "path": PackedVector2Array(), "wet": 0, "spot": Vector2.ZERO, "timer": 0, "home": position, "hail_to": "", "hail_left": 0, "retry_at": 0}
	people.append(p)
	return p

func add_source(id: String, position: Vector2, place := "water") -> Dictionary:
	var s := {"id": id, "position": position, "available": true, "place": place}
	# Only food runs out. "regrow_at" is the minute the next serving ripens, 0 when full.
	if place == "food":
		s.merge({"capacity": Tuning.BERRY_STOCK, "stock": Tuning.BERRY_STOCK, "regrow_at": 0})
	sources.append(s)
	return s

func add_landmark(id: String, position: Vector2, going: String, doing: String) -> void:
	landmarks.append({"id": id, "position": position, "going": going, "doing": doing})

func add_tree(at: Vector2, dry := Tuning.CANOPY) -> void:
	trees.append(at)
	crowns[at] = dry
	cover_changed()

## Whatever was wedged into it comes down where it was.
func remove_tree(at: Vector2) -> void:
	trees.erase(at)
	crowns.erase(at)
	for thing in pieces:
		if thing.slot >= 0 and thing.trunk == at:
			thing.slot = -1
	cover_changed()

func dry_round(trunk: Vector2) -> float:
	return crowns.get(trunk, Tuning.CANOPY)

## Somewhere dry appeared or went, so a search that found nothing is worth making again.
func cover_changed() -> void:
	for p in people:
		p.retry_at = 0

func add_piece(id: String, kind: String, position: Vector2) -> Dictionary:
	var made := {"id": id, "kind": kind, "position": position, "holder": "", "by": "", "moved": 0, "slot": -1, "trunk": Vector2.ZERO}
	pieces.append(made)
	return made

func piece(id: String) -> Dictionary:
	for thing in pieces:
		if thing.id == id:
			return thing
	return {}

## What this person is carrying. Empty if their hands are free.
func held_by(id: String) -> Dictionary:
	for thing in pieces:
		if thing.holder == id:
			return thing
	return {}

static func piece_name(kind: String) -> String:
	return Tuning.PIECES[kind].name if Tuning.PIECES.has(kind) else "something"

## One hand, one thing, and it must be free and within reach. The same for anyone. Taking
## a support brings down whatever was resting on it.
func pick_up(p: Dictionary, id: String) -> bool:
	var thing := piece(id)
	if thing.is_empty() or thing.holder != "" or not held_by(p.id).is_empty():
		return false
	if p.position.distance_to(thing.position) > REACH or not _open_between(p.position, thing.position):
		return false
	var resting := _resting_on(thing)
	var was_up: bool = thing.slot >= 0
	thing.slot = -1
	thing.holder = p.id
	_handled(p, thing, "picked_up", "by hand")
	for other in resting:
		other.slot = -1
		_handled(p, other, "fell", "support taken")
	if was_up:
		cover_changed()
	return true

## Laid at "at" if that is in reach and open ground, otherwise at their feet. Nothing is
## ever let go where nobody could get it back, such as in the water.
func put_down(p: Dictionary, at: Vector2, cause := "by hand") -> bool:
	var thing := held_by(p.id)
	if thing.is_empty():
		return false
	if p.position.distance_to(at) > REACH or not _open_between(p.position, at):
		at = p.position
		if not _open_between(at, at):
			return false
	thing.holder = ""
	thing.position = at
	_handled(p, thing, "put_down", cause)
	return true

func _handled(p: Dictionary, thing: Dictionary, type: String, cause: String) -> void:
	thing.by = p.id
	thing.moved = minute
	_record(p, type, thing.id, 0, 0, cause, {"kind": thing.kind, "where": _where(p.position)})

## Drinking, eating and lying down to sleep take both hands. Set it at their feet, or on
## open ground beside them. With truly nowhere for it they keep hold, and see to
## themselves anyway: a stick never stands between a person and a drink.
func _free_hands(p: Dictionary) -> void:
	if held_by(p.id).is_empty() or put_down(p, p.position, "hands needed"):
		return
	for reach in [0.8, 1.4]:
		for i in 8:
			if put_down(p, p.position + Vector2.from_angle(TAU * i / 8.0) * reach, "hands needed"):
				return

# ---- Roofs ------------------------------------------------------------------

static func slot_dir(slot: int) -> Vector2:
	return [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][slot]

## The middle of the ground under one side of a trunk.
static func slot_point(trunk: Vector2, slot: int) -> Vector2:
	return trunk + slot_dir(slot) * Tuning.ROOF_OUT

## Which side of a trunk a spot is on.
static func side_of(trunk: Vector2, from: Vector2) -> int:
	var d := from - trunk
	if absf(d.x) > absf(d.y):
		return 1 if d.x > 0 else 3
	return 2 if d.y > 0 else 0

## Everything wedged into one side of one trunk.
func in_slot(trunk: Vector2, slot: int) -> Array:
	return pieces.filter(func(o): return o.slot == slot and o.trunk == trunk)

## Whether this thing, as it is now, keeps the ground under it dry.
func is_roof(thing: Dictionary) -> bool:
	return thing.slot >= 0 and Tuning.PIECES[thing.kind].sheds

## The floppy things that would fall if this one were taken away.
func _resting_on(thing: Dictionary) -> Array:
	if thing.slot < 0 or not _is_support(thing.kind):
		return []
	return in_slot(thing.trunk, thing.slot).filter(func(o): return not Tuning.PIECES[o.kind].stiff)

static func _is_support(kind: String) -> bool:
	return Tuning.PIECES[kind].stiff and not Tuning.PIECES[kind].sheds

## What wedging the thing in their hands into a tree here would do: {verb, text, trunk,
## slot, position}. "wedge" puts it up; "try" is a floppy thing with nothing to hold it.
## Empty with empty hands, no tree in reach, or no room on that side.
func roof_offer(p: Dictionary) -> Dictionary:
	var held := held_by(p.id)
	if held.is_empty():
		return {}
	var trunk := Vector2.INF
	var nearest := Tuning.ROOF_REACH
	for t in trees:
		var gap: float = p.position.distance_to(t)
		if gap <= nearest:
			trunk = t
			nearest = gap
	if trunk == Vector2.INF:
		return {}
	var slot := side_of(trunk, p.position)
	var at := slot_point(trunk, slot)
	if not _open_between(p.position, at):
		return {}
	var there := in_slot(trunk, slot)
	var what := piece_name(held.kind)
	var tree := "small tree" if dry_round(trunk) < Tuning.CANOPY else "big tree"
	var offer := {"verb": "wedge", "text": "Wedge the %s into this %s" % [what, tree], "trunk": trunk, "slot": slot, "position": at}
	if not Tuning.PIECES[held.kind].stiff:
		if there.is_empty():
			offer.verb = "try"
			offer.text = "Hold the %s up here (nothing to rest it on)" % what
		elif there.size() == 1 and _is_support(there[0].kind):
			offer.text = "Lay the %s on the %s" % [what, piece_name(there[0].kind)]
		else:
			return {}
	elif not there.is_empty():
		return {}
	return offer

## Put what they hold up into a tree, on the side they are standing.
func wedge(p: Dictionary) -> bool:
	var offer := roof_offer(p)
	if offer.is_empty() or offer.verb != "wedge":
		return false
	var thing := held_by(p.id)
	thing.holder = ""
	thing.position = offer.position
	thing.trunk = offer.trunk
	thing.slot = offer.slot
	_handled(p, thing, "placed", "by hand")
	cover_changed()
	return true

## A floppy thing held up with nothing under it ends up on the ground, and they know it.
func _slide_off(p: Dictionary, at: Vector2) -> void:
	var thing := held_by(p.id)
	thing.holder = ""
	thing.position = at
	_handled(p, thing, "slid_off", "nothing under it")

## What the person being led could do with their hands here: {piece, verb, text}. Empty
## when there is nothing to do, or they are busy.
func hands_offer() -> Dictionary:
	var p := _led()
	if p.is_empty() or using() != "":
		return {}
	var held := held_by(p.id)
	if not held.is_empty():
		var roof := roof_offer(p)
		if not roof.is_empty():
			roof.piece = held.id
			return roof
		return {"piece": held.id, "verb": "put down", "text": "Put down the " + piece_name(held.kind)}
	var best := {}
	var best_gap := INF
	for thing in pieces:
		var gap: float = p.position.distance_to(thing.position)
		# What holds something else up is not offered while the thing on top can be.
		if thing.holder != "" or gap > REACH or gap > best_gap or (gap == best_gap and thing.id > best.id) or not _resting_on(thing).is_empty():
			continue
		if _open_between(p.position, thing.position):
			best = thing
			best_gap = gap
	if best.is_empty():
		return {}
	var verb := "Take down the " if best.slot >= 0 else "Pick up the "
	return {"piece": best.id, "verb": "pick up", "text": verb + piece_name(best.kind)}

## The person being led picks up, wedges up, or puts down at "ahead".
func use_hands(ahead: Vector2) -> bool:
	var offer := hands_offer()
	if offer.is_empty():
		return false
	match offer.verb:
		"pick up":
			return pick_up(_led(), offer.piece)
		"wedge":
			return wedge(_led())
		"try":
			_slide_off(_led(), offer.position)
			use_note = "It slid off. Nothing there to hold it up"
			return true
	if put_down(_led(), ahead):
		return true
	use_note = "Not here: it would be lost"
	return false

## The one rain spell of a day, as the minute it starts and the minute it stops. It comes
## only from the world and the day, so nothing about it needs saving.
func rain_spell(of_day: int) -> Vector2i:
	var roll: int = rand_from_seed(hash("rain:%d:%d" % [seed_value, of_day]))[0]
	var start := Tuning.RAIN_FIRST if of_day == 0 else Tuning.RAIN_EARLIEST + roll % Tuning.RAIN_WINDOW
	start += of_day * MINUTES_PER_DAY
	return Vector2i(start, start + Tuning.RAIN_MIN + (roll / 991) % (Tuning.RAIN_MAX - Tuning.RAIN_MIN + 1))

func is_raining() -> bool:
	var spell := rain_spell(day())
	return minute >= spell.x and minute < spell.y

## Dry under a tree or under a roof someone put up. The one test for both.
func covered(at: Vector2) -> bool:
	for t in trees:
		var dry: float = crowns.get(t, Tuning.CANOPY)
		if at.distance_squared_to(t) <= dry * dry:
			return true
	return not roof_over(at).is_empty()

## The roof a spot is under, or empty.
func roof_over(at: Vector2) -> Dictionary:
	for thing in pieces:
		if is_roof(thing) and at.distance_squared_to(thing.position) <= Tuning.ROOF_DRY * Tuning.ROOF_DRY:
			return thing
	return {}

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
	for s in sources:
		if s.has("stock") and s.regrow_at > 0 and minute >= s.regrow_at:
			s.stock += 1
			s.regrow_at = minute + Tuning.BERRY_REGROW if s.stock < s.capacity else 0
	var raining := is_raining()
	for p in _by_urgency():
		var asleep: bool = p.activity == "sleeping"
		if raining and not covered(p.position):
			p.wet = mini(100, p.wet + Tuning.WET_RATE)
		else:
			p.wet = maxi(0, p.wet - 1)
		for key in NEEDS:
			if minute % (int(NEEDS[key].every) * (Tuning.SLEEP_NEED_SLOWDOWN if asleep else 1)) == 0:
				p[key] = mini(100, p[key] + 1)
		if asleep:
			if minute % Tuning.SLEEP_EVERY == 0:
				p.tiredness = maxi(0, p.tiredness - 1)
		elif minute % Tuning.TIRE_EVERY == 0:
			p.tiredness = mini(100, p.tiredness + 1)
		_live(p)
	_greetings()
	_notice_each_other()
	_hail_the_familiar()

## Who acts first within a minute, which decides ties such as the last serving: whoever
## needs what they are after more, then by id. The order of the list never matters.
func _by_urgency() -> Array:
	var order := people.duplicate()
	order.sort_custom(func(a, b):
		var x: int = a[a.need] if NEEDS.has(a.need) else 0
		var y: int = b[b.need] if NEEDS.has(b.need) else 0
		return x > y if x != y else a.id < b.id)
	return order

## Free to notice someone: not led, asleep, or busy with or pulled toward anything pressing.
func _can_meet(p: Dictionary) -> bool:
	if p.id == possessed or p.need != "" or p.activity in ["sleeping", "greeting"] or _wants_sleep(p):
		return false
	return NEEDS.keys().all(func(k): return p[k] < NEEDS[k].at)

## Someone tired does not stop for company.
func _willing(p: Dictionary) -> bool:
	return p.tiredness < Tuning.BED_TIRED

## Runs after everyone has moved, so neither of a pair gets there first. The pair longest
## apart goes first, then the closest.
func _notice_each_other() -> void:
	var pairs := []
	for i in people.size():
		for j in range(i + 1, people.size()):
			var a := people[i]
			var b := people[j]
			if b.id < a.id:
				a = people[j]
				b = people[i]
			# A wave already under way is not swallowed by a greeting.
			if a.hail_left > 0 or b.hail_left > 0:
				continue
			var key := "%s|%s" % [a.id, b.id]
			var gap: float = a.position.distance_to(b.position)
			if gap > Tuning.NOTICE or not _can_meet(a) or not _can_meet(b):
				continue
			if met.has(key) and absi(minute - int(met[key])) < Tuning.MEET_AGAIN:
				continue
			if _clear_between(a.position, b.position, Tuning.NOTICE * 1.5):
				pairs.append({"a": a, "b": b, "key": key, "last": int(met.get(key, -1)), "gap": gap})
	pairs.sort_custom(func(x, y):
		if x.last != y.last:
			return x.last < y.last
		return x.gap < y.gap if x.gap != y.gap else x.key < y.key)
	var taken := {}
	for pair in pairs:
		var a: Dictionary = pair.a
		var b: Dictionary = pair.b
		if taken.has(a.id) or taken.has(b.id):
			continue
		taken[a.id] = true
		taken[b.id] = true
		met[pair.key] = minute
		if _willing(a) and _willing(b):
			_start_greeting(a, b)
			_start_greeting(b, a)
		elif _willing(a):
			_record_meeting("acknowledged", a, b)
		elif _willing(b):
			_record_meeting("acknowledged", b, a)

func _start_greeting(p: Dictionary, other: Dictionary) -> void:
	_set_idle(p)
	p.activity = "greeting"
	p.target = other.id
	p.timer = Tuning.GREET_MINUTES

## A greeting is one shared moment: it finishes for both, with one record, or for neither.
func _greetings() -> void:
	var seen := {}
	for p in _by_urgency():
		if p.activity != "greeting" or seen.has(p.id):
			continue
		var other := _person(p.target)
		if other.is_empty() or other.activity != "greeting" or other.target != p.id or p.position.distance_to(other.position) > Tuning.NOTICE:
			_set_idle(p)
			continue
		seen[other.id] = true
		p.timer -= 1
		other.timer = p.timer
		if p.timer <= 0:
			var first: Dictionary = p if p.id < other.id else other
			_record_meeting("greeted", first, other if first == p else p)
			_set_idle(p)
			_set_idle(other)

func _person(id: String) -> Dictionary:
	for p in people:
		if p.id == id:
			return p
	return {}

## Where something happened, in words. Empty in open ground.
func _where(at: Vector2) -> String:
	for s in sources:
		if at.distance_to(s.position) <= Tuning.NOTICE:
			return "at the spring" if s.place == "water" else "by the berry bush"
	for l in landmarks:
		if at.distance_to(l.position) <= Tuning.NOTICE:
			return "at the water's edge" if l.id == "shore" else "by the trees"
	return ""

## Remembering changes what someone does: with nothing pressing they stop and wave to a
## person they have met, who need not stop or even notice. A stranger just goes by.
func _hail_the_familiar() -> void:
	for p in _by_urgency():
		if p.hail_left > 0 or not knows.has(p.id) or not _can_meet(p) or not _willing(p):
			continue
		var best := {}
		var best_gap := INF
		for other in people:
			if other.id == p.id or other.id == possessed or other.activity == "sleeping" or not knows[p.id].has(other.id):
				continue
			var memory: Dictionary = knows[p.id][other.id]
			if minute - int(memory.minute) < Tuning.HAIL_AFTER or (memory.hailed > 0 and minute - int(memory.hailed) < Tuning.HAIL_AGAIN):
				continue
			var gap: float = p.position.distance_to(other.position)
			if gap > Tuning.NOTICE or gap > best_gap or (gap == best_gap and other.id > best.id):
				continue
			if _clear_between(p.position, other.position, Tuning.NOTICE * 1.5):
				best = other
				best_gap = gap
		if not best.is_empty():
			knows[p.id][best.id].hailed = minute
			_start_hail(p, best)
			_record_meeting("hailed", p, best)

func _start_hail(p: Dictionary, other: Dictionary) -> void:
	p.hail_to = other.id
	p.hail_left = Tuning.HAIL_MINUTES

func _stop_hail(p: Dictionary) -> void:
	p.hail_to = ""
	p.hail_left = 0

func _remember(who: String, whom: String, e: Dictionary) -> void:
	if not knows.has(who):
		knows[who] = {}
	var hailed: int = knows[who].get(whom, {}).get("hailed", 0)
	knows[who][whom] = {"event": e.id, "minute": e.minute, "where": e.get("where", ""), "hailed": hailed}

## A greeting is remembered by both; a nod only by whoever gave it, since the other may
## not have seen. A wave teaches nobody anything new.
func _remember_meeting(e: Dictionary) -> void:
	if e.type in ["greeted", "acknowledged"]:
		_remember(e.person, e.other, e)
	if e.type == "greeted":
		_remember(e.other, e.person, e)

func _record_meeting(type: String, p: Dictionary, other: Dictionary) -> void:
	var event := {"minute": minute, "person": p.id, "other": other.id, "type": type, "source": "",
		"where": _where(p.position), "x": snappedf(p.position.x, 0.01), "z": snappedf(p.position.y, 0.01)}
	# A wave keeps the number of the meeting that caused it, even once that is forgotten.
	var cause: int = knows.get(p.id, {}).get(other.id, {}).get("event", 0)
	if type == "hailed" and cause > 0:
		event.cause_event = cause
	_add_event(event)
	_remember_meeting(event)
	# A nod to someone who goes on is seen, like a wave.
	if type == "acknowledged":
		_start_hail(p, other)

## An event in plain words, as seen from one of the people in it ("" for an onlooker).
func event_text(e: Dictionary, viewer := "") -> String:
	var where: String = e.get("where", "")
	if where != "":
		where = " " + where
	match e.type:
		"greeted":
			if viewer == "":
				return "%s and %s greeted each other%s" % [_name_of(e.person), _name_of(e.get("other", "")), where]
			return "Greeted %s%s" % [_name_of(e.other if viewer == e.person else e.person), where]
		"acknowledged":
			if viewer == e.person:
				return "Nodded to %s%s, who did not stop" % [_name_of(e.get("other", "")), where]
			if viewer != "":
				return "%s nodded%s, and they did not stop" % [_name_of(e.person), where]
			return "%s nodded to %s%s" % [_name_of(e.person), _name_of(e.get("other", "")), where]
		"hailed":
			if viewer == e.person:
				return "Waved to %s%s" % [_name_of(e.get("other", "")), where]
			return "%s waved to %s%s" % [_name_of(e.person), _name_of(e.get("other", "")), where]
		"picked_up", "put_down":
			var did := ("picked up a " if e.type == "picked_up" else "put down a ") + piece_name(e.get("kind", "")) + where
			if viewer == e.person:
				return did.left(1).to_upper() + did.substr(1)
			return "%s %s" % [_name_of(e.person), did]
		"placed", "slid_off", "fell":
			var what := piece_name(e.get("kind", ""))
			var did: String = {"placed": "put a %s up in a tree", "slid_off": "held up a %s with nothing under it; it slid off",
				"fell": "saw a %s fall when its support was taken"}[e.type] % what
			did += where
			if viewer == e.person:
				return did.left(1).to_upper() + did.substr(1)
			return "%s %s" % [_name_of(e.person), did]
		"sheltered":
			var under := "a roof of leaf or bark" if e.source == "roof" else "a tree"
			if viewer == e.person:
				return "Took shelter under " + under
			return "%s took shelter under %s" % [_name_of(e.person), under]
	return String(e.type).capitalize()

## The last few things that happened to one person, newest first.
func recent_lines(id: String, count := 3) -> Array[String]:
	var lines: Array[String] = []
	for i in range(events.size() - 1, -1, -1):
		var e: Dictionary = events[i]
		# Being waved at is not something they necessarily saw.
		if e.person == id or (e.get("other", "") == id and e.type != "hailed"):
			lines.append("%s: %s" % [event_text(e, id), time_text(e.minute)])
			if lines.size() == count:
				break
	return lines

## Why this person cannot be taken over right now; empty if they can.
func cannot_possess(p: Dictionary) -> String:
	if p.activity == "sleeping":
		return "sleeping"
	for key in NEEDS:
		if p.activity == NEEDS[key].doing:
			return NEEDS[key].doing
	return ""

## An errand they were on the way to is dropped; nothing has been used yet.
func possess(id: String) -> bool:
	for p in people:
		if p.id == id and possessed == "" and cannot_possess(p) == "":
			_set_idle(p)
			p.activity = "led by you"
			possessed = id
			use_note = ""
			return true
	return false

## They stay where they are and decide for themselves from the next minute.
func release() -> void:
	for p in people:
		if p.id == possessed:
			_set_idle(p)
	possessed = ""

## What the person being led could drink or eat from where they stand: {source, need, ok, text}.
## A usable place wins over a nearer one that is not. Empty when nothing is in reach.
func use_offer() -> Dictionary:
	var p := _led()
	if p.is_empty() or using() != "":
		return {}
	var best := {}
	var best_gap := INF
	for s in sources:
		var gap: float = p.position.distance_to(s.position)
		if gap > REACH or not _open_between(p.position, s.position):
			continue
		var offer := _offer(p, s)
		if not best.is_empty():
			if best.ok and not offer.ok:
				continue
			if best.ok == offer.ok and (gap > best_gap or (is_equal_approx(gap, best_gap) and s.id > best.source)):
				continue
		best = offer
		best_gap = gap
	return best

func _offer(p: Dictionary, s: Dictionary) -> Dictionary:
	var water: bool = s.place == "water"
	var key := "thirst" if water else "hunger"
	var offer := {"source": s.id, "need": key, "ok": false, "text": ""}
	if not _has_serving(s):
		offer.text = "Nothing here right now"
		if s.get("regrow_at", 0) > 0:
			offer.text = "Picked bare. Next ripens " + time_text(s.regrow_at)
	elif p[key] <= 0:
		offer.text = "Not thirsty" if water else "Not hungry"
	else:
		offer.ok = true
		offer.text = "Drink from the spring" if water else "Eat berries (%d of %d ripe)" % [s.stock, s.capacity]
	return offer

## No reaching across water, a cliff or a tree trunk.
func _open_between(from: Vector2, to: Vector2) -> bool:
	return _clear_between(from, to, REACH * 2.0)

## There is a way between two spots that is no longer than this.
func _clear_between(from: Vector2, to: Vector2, longest: float) -> bool:
	var path: PackedVector2Array = find_path.call(from, to)
	var length := 0.0
	var at := from
	for point in path:
		length += at.distance_to(point)
		at = point
	return not path.is_empty() and length <= longest

## The person being led starts on what is offered. It takes as long as it does for anyone.
func begin_use() -> bool:
	var offer := use_offer()
	if offer.is_empty() or not offer.ok:
		return false
	var p := _led()
	var need: Dictionary = NEEDS[offer.need]
	p.need = offer.need
	p.target = offer.source
	p.activity = need.doing
	p.timer = need.minutes
	use_note = ""
	_free_hands(p)
	return true

## "drinking" or "eating" while the person being led is at it, otherwise empty.
func using() -> String:
	var p := _led()
	if p.is_empty() or not NEEDS.has(p.need) or p.activity != NEEDS[p.need].doing:
		return ""
	return p.activity

## How far through it they are, 0 to 1.
func use_progress() -> float:
	if using() == "":
		return 0.0
	var p := _led()
	var total := float(NEEDS[p.need].minutes)
	return clampf((total - p.timer + _leftover) / total, 0.0, 1.0)

func _led() -> Dictionary:
	for p in people:
		if p.id == possessed:
			return p
	return {}

## One minute of a drink or meal taken by hand. They stay led when it ends.
func _use_by_hand(p: Dictionary) -> void:
	if using() == "":
		return
	var need: Dictionary = NEEDS[p.need]
	if not _can_use(p):
		var s := _source(p.target)
		use_note = "Someone else finished the berries" if not s.is_empty() and s.has("stock") and s.stock == 0 else "It is no longer there"
	else:
		p.timer -= 1
		if p.timer > 0:
			return
		use_note = "You %s" % need.done
		_consume(p, {"led": true})
	_set_idle(p)
	p.activity = "led by you"

func _set_idle(p: Dictionary) -> void:
	p.activity = "idle"
	p.need = ""
	p.target = ""
	p.why = ""
	p.timer = 0
	p.path = PackedVector2Array()
	_stop_hail(p)

func is_night() -> bool:
	var hour := (minute % MINUTES_PER_DAY) / 60.0
	return hour >= Tuning.BEDTIME or hour < Tuning.SUNRISE

func _wants_sleep(p: Dictionary) -> bool:
	return p.tiredness >= Tuning.EXHAUSTED or (is_night() and p.tiredness >= Tuning.BED_TIRED)

func _live(p: Dictionary) -> void:
	if p.id == possessed:
		_use_by_hand(p)
		return
	# The rain is over, or the cover they chose has gone.
	if p.need == "shelter" and (not is_raining() or not covered(p.spot)):
		_set_idle(p)
	# A need, bedtime or sleep comes before waving.
	if p.hail_left > 0 and not _can_meet(p):
		_stop_hail(p)
	if p.activity == "sleeping":
		_sleep(p)
	elif NEEDS.has(p.need) and p.activity == NEEDS[p.need].doing:
		p.timer -= 1
		if p.timer <= 0:
			_finish(p)
	elif NEEDS.has(p.need) and p.activity == NEEDS[p.need].going:
		_walk(p)
	else:
		var unmet := ""
		for key in NEEDS:
			if p[key] >= NEEDS[key].at:
				if _seek(p, key):
					return
				if unmet == "":
					unmet = key
		if p.need == "rest":
			_walk(p)
		elif _wants_sleep(p):
			_go_to_bed(p)
		elif p.need == "shelter":
			if p.activity == "walking to shelter":
				_walk(p)
		elif p.wet >= Tuning.WET_SEEK and is_raining() and minute >= p.retry_at and _seek_shelter(p):
			pass
		elif p.activity == "greeting" and unmet == "":
			pass  # _greetings sees it through for both at once
		elif p.hail_left > 0:
			# Stopped to wave. Whatever they were doing waits, and carries on after.
			p.hail_left -= 1
			if p.hail_left <= 0:
				_stop_hail(p)
		elif p.activity == "going home":
			_walk(p)
		elif unmet != "":
			_wait(p, unmet)
		else:
			_pass_time(p)

## Make for a dry spot under a nearby tree or roof, one nobody else is standing on. The
## nearest few are tried, closest first. False if there is no way to any of them.
func _seek_shelter(p: Dictionary) -> bool:
	var near := []
	for t in trees:
		if p.position.distance_to(t) <= Tuning.SHELTER_SEARCH:
			near.append({"at": t, "what": "tree", "ring": dry_round(t) * 0.7})
	for thing in pieces:
		if is_roof(thing) and p.position.distance_to(thing.position) <= Tuning.SHELTER_SEARCH:
			near.append({"at": thing.position, "what": "roof", "ring": 0.0})
	near.sort_custom(func(a, b):
		var x: float = p.position.distance_squared_to(a.at)
		var y: float = p.position.distance_squared_to(b.at)
		return x < y if x != y else a.at < b.at)
	for place in near.slice(0, 6):
		var spots := []
		for i in (8 if place.ring > 0.0 else 1):
			var at: Vector2 = place.at + Vector2.from_angle(TAU * i / 8.0) * float(place.ring)
			if not people.any(func(o): return o.id != p.id and (o.position.distance_to(at) < 0.8 or (o.need == "shelter" and o.spot.distance_to(at) < 0.8))):
				spots.append(at)
		spots.sort_custom(func(a, b): return p.position.distance_squared_to(a) < p.position.distance_squared_to(b))
		for at: Vector2 in spots:
			var path: PackedVector2Array = find_path.call(p.position, at)
			if path.is_empty():
				continue
			_set_idle(p)
			p.need = "shelter"
			p.target = place.what
			p.why = "rain"
			p.spot = at
			p.path = path
			p.activity = "walking to shelter"
			return true
	# Nowhere to go. Looking costs many route searches, so wait before looking again.
	p.retry_at = minute + Tuning.SHELTER_RETRY
	return false

## Nothing pressing. Carry on with the current spell, or pick the next one. Anything above
## in _live (a need, bedtime) takes over on the very next minute.
func _pass_time(p: Dictionary) -> void:
	var spot := _landmark(p.target)
	if not spot.is_empty() and p.activity == spot.going:
		_walk(p)
	elif p.timer > 0 and is_idling(p):
		p.timer -= 1
		if p.timer <= 0:
			p.activity = "idle"
			p.target = ""
	else:
		_choose_idle(p)

## Sitting, looking around, or stopped at a landmark.
func is_idling(p: Dictionary) -> bool:
	if p.activity in ["sitting", "looking around"]:
		return true
	return landmarks.any(func(l): return l.id == p.target and l.doing == p.activity)

## The choice comes only from who they are and the minute, so a reload changes nothing.
func _choose_idle(p: Dictionary) -> void:
	p.target = ""
	p.timer = 0
	if not _at_home(p):
		var back: PackedVector2Array = find_path.call(p.position, p.home)
		if not back.is_empty():
			p.path = back
			p.activity = "going home"
			_walk(p)
			return
	var roll: int = rand_from_seed(hash("%s:%d" % [p.id, minute]))[0]
	var length := Tuning.IDLE_MIN + (roll / 97) % (Tuning.IDLE_MAX - Tuning.IDLE_MIN + 1)
	if _at_home(p) and not is_night() and not landmarks.is_empty() and roll % Tuning.STROLL_ONE_IN == 0:
		var spot: Dictionary = landmarks[(roll / 7) % landmarks.size()]
		var way: PackedVector2Array = find_path.call(p.position, spot.position)
		if not way.is_empty():
			p.path = way
			p.target = spot.id
			p.activity = spot.going
			p.timer = length  # counts down once they are there
			return
	p.activity = "sitting" if (roll / 11) % 2 == 0 else "looking around"
	p.timer = length

func _landmark(id: String) -> Dictionary:
	for l in landmarks:
		if l.id == id:
			return l
	return {}

## Nothing to be had. They go home and try again each minute, rather than stand where they stopped.
func _wait(p: Dictionary, key: String) -> void:
	p.need = ""
	p.target = ""
	if not _at_home(p):
		p.path = find_path.call(p.position, p.home)
		if not p.path.is_empty():
			p.activity = "going home"
			_walk(p)
			return
	p.activity = NEEDS[key].searching

## Home to sleep. With no way there they lie down where they are; nobody is moved by magic.
func _go_to_bed(p: Dictionary) -> void:
	p.need = "rest"
	p.target = "home"
	p.why = "exhausted" if p.tiredness >= Tuning.EXHAUSTED else "night"
	p.path = PackedVector2Array() if _at_home(p) else find_path.call(p.position, p.home)
	if p.path.is_empty():
		_lie_down(p)
	else:
		p.activity = "walking home to sleep"

func _at_home(p: Dictionary) -> bool:
	return p.position.distance_to(p.home) <= REACH

func _lie_down(p: Dictionary) -> void:
	p.path = PackedVector2Array()
	p.target = "home" if _at_home(p) else "ground"
	p.activity = "sleeping"
	p.slept_from = p.tiredness
	_free_hands(p)

## They wake rested in daylight, or for a strong need they can actually do something about.
func _sleep(p: Dictionary) -> void:
	for key in NEEDS:
		if p[key] >= Tuning.WAKE_NEED and not _best_source(p, key).is_empty():
			_wake(p, key)
			_seek(p, key)
			return
	if not is_night() and p.tiredness <= Tuning.WAKE_TIRED:
		_wake(p, "rested")

## One record per sleep, written when they get up.
func _wake(p: Dictionary, woke: String) -> void:
	if p.tiredness < p.slept_from:
		_record(p, "slept", p.target, p.slept_from, p.tiredness, p.why, {"woke": woke})
	p.need = ""
	p.target = ""
	p.why = ""
	p.activity = "idle"

func _record(p: Dictionary, type: String, source: String, before: int, after: int, cause: String, more := {}) -> void:
	var event := {"minute": minute, "person": p.id, "type": type, "source": source, "before": before, "after": after,
		"cause": cause, "x": snappedf(p.position.x, 0.01), "z": snappedf(p.position.y, 0.01)}
	event.merge(more)
	_add_event(event)

func _add_event(event: Dictionary) -> void:
	event.id = next_event
	next_event += 1
	events.append(event)
	if events.size() > MAX_EVENTS:
		events.remove_at(0)

func _source(id: String) -> Dictionary:
	for s in sources:
		if s.id == id:
			return s
	return {}

func _has_serving(s: Dictionary) -> bool:
	return s.available and int(s.get("stock", 1)) > 0

## The thing being used must be the one they set out for: still stocked and in reach.
func _can_use(p: Dictionary) -> bool:
	var s := _source(p.target)
	return not s.is_empty() and _has_serving(s) and p.position.distance_to(s.position) <= REACH

## The usable source with the shortest way to it, as {id, path}. Empty if there is none.
func _best_source(p: Dictionary, key: String) -> Dictionary:
	var best := {}
	var best_length := INF
	for s in sources:
		if not _has_serving(s) or s.place != NEEDS[key].place:
			continue
		var path: PackedVector2Array = find_path.call(p.position, s.position)
		if path.is_empty():
			continue
		var length := 0.0
		var from: Vector2 = p.position
		for point in path:
			length += from.distance_to(point)
			from = point
		# Equal distances go to the lower id, so the same world always plays the same way.
		if length < best_length or (is_equal_approx(length, best_length) and s.id < best.id):
			best = {"id": s.id, "path": path}
			best_length = length
	return best

func _seek(p: Dictionary, key: String) -> bool:
	var best := _best_source(p, key)
	if best.is_empty():
		return false
	p.path = best.path
	p.need = key
	p.target = best.id
	p.why = key
	p.activity = NEEDS[key].going
	return true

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
	if p.need == "shelter":
		if path.is_empty():
			p.activity = "sheltering"
			_record(p, "sheltered", p.target, p.wet, p.wet, "rain")
		return
	if p.need == "rest":
		if _at_home(p) or path.is_empty():
			_lie_down(p)
		return
	if p.need == "":
		if path.is_empty():
			var spot := _landmark(p.target)
			p.activity = spot.doing if not spot.is_empty() and p.activity == spot.going else "idle"
		return
	var need: Dictionary = NEEDS[p.need]
	var s := _source(p.target)
	if _can_use(p):
		p.path = PackedVector2Array()
		p.activity = need.doing
		p.timer = need.minutes
		_free_hands(p)
	elif s.is_empty() or not _has_serving(s) or path.is_empty():
		p.path = PackedVector2Array()
		p.activity = need.searching
		p.need = ""
		p.target = ""

func _finish(p: Dictionary) -> void:
	var need: Dictionary = NEEDS[p.need]
	var usable := _can_use(p)
	if usable:
		_consume(p)
	p.need = ""
	p.target = ""
	if not usable:
		p.activity = need.searching
		return
	p.why = ""
	p.path = find_path.call(p.position, p.home)
	p.activity = "going home" if not p.path.is_empty() else "idle"

## One drink or meal, for anyone. The serving is taken now, not when they set out: whoever
## finishes first gets the last one.
func _consume(p: Dictionary, more := {}) -> void:
	var key: String = p.need
	var need: Dictionary = NEEDS[key]
	var s := _source(p.target)
	if s.has("stock"):
		s.stock -= 1
		if s.regrow_at == 0:
			s.regrow_at = minute + Tuning.BERRY_REGROW
	var before: int = p[key]
	p[key] = maxi(0, before - int(need.relief))
	_record(p, need.done, p.target, before, p[key], key, more)

func need_text(p: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append("Thirsty" if p.thirst >= 60 else ("A little dry" if p.thirst >= 40 else "Not thirsty"))
	parts.append("Hungry" if p.hunger >= 60 else ("Peckish" if p.hunger >= 40 else "Well fed"))
	if p.wet >= 10:
		var how: String = "Soaked" if p.wet >= 70 else ("Wet" if p.wet >= Tuning.WET_SEEK else "Damp")
		parts.append(how + (" and drying" if not is_raining() or covered(p.position) else ""))
	parts.append("Exhausted" if p.tiredness >= Tuning.EXHAUSTED else ("Tired" if p.tiredness >= 65 else ("A bit tired" if p.tiredness >= Tuning.BED_TIRED else "Rested")))
	return ", ".join(parts)

## Why they are doing what they are doing, in plain words. Empty when there is nothing to explain.
func why_text(p: Dictionary) -> String:
	if p.hail_left > 0:
		var memory: Dictionary = knows.get(p.id, {}).get(p.hail_to, {})
		if memory.is_empty() or minute - int(memory.minute) <= Tuning.HAIL_MINUTES:
			return "Because %s went by" % _name_of(p.hail_to)
		var where: String = memory.where
		return "Because they remember meeting %s%s (%s)" % [_name_of(p.hail_to), " " + where if where != "" else "", time_text(memory.minute)]
	if p.need == "rest" or p.activity == "sleeping":
		return "Because they are worn out" if p.why == "exhausted" else "Because it is night and they are tired"
	if NEEDS.has(p.need):
		return "Because of " + String(p.need)
	if p.need == "shelter":
		if p.activity == "sheltering":
			return "Waiting here to stay dry"
		return "Because it is raining and they are getting wet"
	for key in NEEDS:
		if p[key] >= NEEDS[key].at:
			var place: String = NEEDS[key].place
			if not sources.any(func(src): return src.place == place and _has_serving(src)):
				return "Wants %s, but %s" % [place, "none is ripe" if place == "food" else "there is none to be had"]
			# There is some, yet they are not on their way to it: no route.
			if p.activity == NEEDS[key].searching or p.activity == "going home":
				return "Wants %s, but cannot reach any" % place
	if p.activity == "greeting":
		return "Because they crossed paths with %s" % _name_of(p.target)
	if is_idling(p):
		return "Nothing needs doing right now"
	return ""

## Plain facts about one spring or bush. Empty for an unknown id.
func place_lines(id: String) -> Array[String]:
	var lines: Array[String] = []
	var s := _source(id)
	if s.is_empty():
		return _piece_lines(id)
	var water: bool = s.place == "water"
	lines.append("Spring" if water else "Berry bush")
	lines.append("Water to drink" if water else "Berries to eat")
	if not s.available:
		lines.append("Nothing here right now")
	elif not s.has("stock"):
		lines.append("Never runs out")
	else:
		lines.append("%d of %d servings ripe" % [s.stock, s.capacity] if s.stock > 0 else "Picked bare")
		if s.regrow_at > 0:
			lines.append("Next ripens: " + time_text(s.regrow_at))
	var users := 0
	for p in people:
		if p.target != id or not NEEDS.has(p.need):
			continue
		var doing: String = NEEDS[p.need].doing
		if p.activity == doing:
			lines.append("%s is %s here, because of %s" % [p.name, doing, p.need])
		else:
			lines.append("%s is on the way, because of %s" % [p.name, p.need])
		users += 1
	if users == 0:
		lines.append("Nobody is heading here")
	var shown := 0
	for i in range(events.size() - 1, -1, -1):
		var e: Dictionary = events[i]
		if e.source == id:
			lines.append("%s %s: %s" % [_name_of(e.person), e.type, time_text(e.minute)])
			shown += 1
			if shown == 3:
				break
	return lines

## What one loose thing is, where it is and who handled it last.
func _piece_lines(id: String) -> Array[String]:
	var lines: Array[String] = []
	var thing := piece(id)
	if thing.is_empty():
		return lines
	var title := piece_name(thing.kind)
	lines.append(title.left(1).to_upper() + title.substr(1))
	lines.append(Tuning.PIECES[thing.kind].look)
	if thing.holder != "":
		lines.append("%s is carrying it" % _name_of(thing.holder))
	elif thing.slot >= 0:
		lines.append("Wedged into a tree")
		if is_roof(thing):
			lines.append("Keeps the rain off the ground under it")
		elif in_slot(thing.trunk, thing.slot).any(func(o): return is_roof(o)):
			lines.append("Holds up a roof")
		else:
			lines.append("Keeps no rain off by itself")
		lines.append("A small tree, which keeps little off by itself" if dry_round(thing.trunk) < Tuning.CANOPY else "A big tree, which already keeps most of that ground dry")
	else:
		var where := _where(thing.position)
		lines.append("Lying " + (where if where != "" else "on the ground"))
	if thing.moved > 0:
		lines.append("Last handled by %s: %s" % [_name_of(thing.by), time_text(thing.moved)])
	else:
		lines.append("Nobody has moved it")
	return lines

func _name_of(id: String) -> String:
	for p in people:
		if p.id == id:
			return p.name
	return "Someone"

# ---- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	var saved_people := []
	for p in people:
		saved_people.append({"id": p.id, "name": p.name, "birth_day": p.birth_day, "thirst": p.thirst, "hunger": p.hunger,
			"tiredness": p.tiredness, "slept_from": p.slept_from, "why": p.why, "activity": p.activity, "need": p.need,
			"target": p.target, "timer": p.timer, "hail_to": p.hail_to, "hail_left": p.hail_left, "wet": p.wet, "retry_at": p.retry_at, "spot_x": p.spot.x, "spot_z": p.spot.y, "x": p.position.x, "z": p.position.y, "home_x": p.home.x, "home_z": p.home.y,
			"path": Array(p.path).map(func(v: Vector2): return [v.x, v.y])})
		if p.id == possessed:
			# Neither who was leading them nor a half-finished meal is kept.
			saved_people[-1].merge({"activity": "idle", "need": "", "target": "", "why": "", "timer": 0, "hail_to": "", "hail_left": 0}, true)
	var saved_sources := []
	for s in sources:
		if s.has("stock"):
			saved_sources.append({"id": s.id, "stock": s.stock, "regrow_at": s.regrow_at})
	var saved_pieces := []
	for thing in pieces:
		var at: Vector2 = thing.position
		if thing.holder != "":
			at = _person(thing.holder).get("position", at)
		saved_pieces.append({"id": thing.id, "kind": thing.kind, "x": at.x, "z": at.y,
			"holder": thing.holder, "by": thing.by, "moved": thing.moved, "slot": thing.slot})
		if thing.slot >= 0:
			saved_pieces[-1].merge({"tx": thing.trunk.x, "tz": thing.trunk.y})
	return {"version": SAVE_VERSION, "minute": minute, "people": saved_people, "sources": saved_sources, "pieces": saved_pieces,
		"events": events.duplicate(true), "world_id": world_id, "seed": seed_value, "next_event": next_event,
		"met": met.duplicate(), "knows": knows.duplicate(true), "roofs": 1}

## Applies a save on top of a freshly set up world. Returns false, changing nothing, if it is not usable.
## What someone was doing carries on, along the same route if the save has one. Saves from
## before activities were kept still load: those people simply decide again.
func apply_dict(data: Variant) -> bool:
	if not _is_usable(data):
		return false
	possessed = ""
	minute = int(data.get("minute", START_MINUTE))
	_restock(data.get("sources", []))
	# Before the people: whether their cover is still there depends on the roofs.
	if data.has("pieces"):
		_replace_pieces(data.pieces)
	for entry in data.people:
		for p in people:
			if p.id != entry.id:
				continue
			for key in ["birth_day", "thirst", "hunger", "tiredness", "slept_from"]:
				p[key] = int(entry.get(key, p[key]))
			p.position = Vector2(entry.x, entry.z)
			p.wet = clampi(int(entry.get("wet", 0)), 0, 100)
			p.spot = Vector2(entry.get("spot_x", 0.0), entry.get("spot_z", 0.0))
			p.home = Vector2(entry.get("home_x", p.home.x), entry.get("home_z", p.home.y))
			p.retry_at = clampi(int(entry.get("retry_at", 0)), 0, minute + Tuning.SHELTER_RETRY)
			_resume(p, entry)
	world_id = data.get("world_id", world_id)
	seed_value = int(data.get("seed", seed_value))
	met.clear()
	for key in data.get("met", {}):
		met[key] = int(data.met[key])
	events.clear()
	next_event = 1
	for e in data.get("events", []):
		for key in ["minute", "before", "after", "cause_event"]:
			if e.has(key):
				e[key] = int(e[key])
		# No number means no known cause.
		if e.get("cause_event", 1) == 0:
			e.erase("cause_event")
		# Events from before they had numbers are numbered in the order they happened.
		e.id = int(e.get("id", next_event))
		next_event = e.id + 1
		events.append(e)
	knows.clear()
	if data.has("knows"):
		for who in data.knows:
			knows[who] = {}
			for whom in data.knows[who]:
				var memory: Dictionary = data.knows[who][whom]
				knows[who][whom] = {"event": int(memory.event), "minute": int(memory.minute), "where": memory.where, "hailed": int(memory.hailed)}
	else:
		# A world saved before memories: they remember the meetings still in its history.
		for e in events:
			if e.has("other"):
				_remember_meeting(e)
	next_event = maxi(next_event, int(data.get("next_event", 1)))
	return true

static func _is_number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)

## Each named field, where present, is a number (or text).
static func _all_numbers(entry: Dictionary, keys: Array) -> bool:
	return keys.all(func(k): return not entry.has(k) or _is_number(entry[k]))

static func _all_text(entry: Dictionary, keys: Array) -> bool:
	return keys.all(func(k): return not entry.has(k) or entry[k] is String)

## A list of records, each with the required keys and an id nobody else in the list has.
static func _records(list: Variant, required: Array) -> bool:
	if not list is Array:
		return false
	var seen := {}
	for entry in list:
		if not entry is Dictionary or not entry.has_all(required) or not entry.id is String or seen.has(entry.id):
			return false
		seen[entry.id] = true
	return true

func _is_usable(data: Variant) -> bool:
	if not data is Dictionary or not _is_number(data.get("version")) or int(data.version) != SAVE_VERSION:
		return false
	if not _all_numbers(data, ["minute"]) or data.get("minute", 0) < 0:
		return false
	if not _records(data.get("people"), ["id", "x", "z"]) or not _records(data.get("sources", []), ["id", "stock", "regrow_at"]):
		return false
	for entry in data.people:
		if not _all_numbers(entry, ["x", "z", "home_x", "home_z", "birth_day", "thirst", "hunger", "tiredness", "slept_from", "timer", "hail_left", "wet", "spot_x", "spot_z"]):
			return false
		if entry.get("retry_at", 0) < 0 or not _all_numbers(entry, ["retry_at"]):
			return false
		if entry.get("timer", 0) < 0 or not _all_text(entry, ["activity", "need", "target", "why", "hail_to"]) or not entry.get("path", []) is Array:
			return false
		for point in entry.get("path", []):
			if not point is Array or point.size() != 2 or not point.all(_is_number):
				return false
	for entry in data.get("sources", []):
		if not _all_numbers(entry, ["stock", "regrow_at"]) or entry.regrow_at < 0:
			return false
	if not data.get("events", []) is Array:
		return false
	var last_id := 0
	for e in data.get("events", []):
		if not e is Dictionary or not e.has_all(["minute", "person", "type", "source"]):
			return false
		# What else an event must hold depends on what it records.
		if not e.has_all(["other"] if str(e.type) in ["greeted", "acknowledged", "hailed"] else ["before", "after"]):
			return false
		if not _all_numbers(e, ["minute", "before", "after", "id", "cause_event"]) or not _all_text(e, ["person", "other", "type", "source", "where", "kind"]):
			return false
		var id := int(e.get("id", last_id + 1))
		if id <= last_id or (e.has("id") and e.id != id):
			return false
		# A cause is an earlier event. It may since have left the history.
		var cause: float = e.get("cause_event", 0)
		if cause != floorf(cause) or cause < 0 or cause >= id:
			return false
		last_id = id
	if not _are_pieces(data.get("pieces", []), data.people):
		return false
	if not _all_numbers(data, ["seed", "next_event"]) or not _all_text(data, ["world_id"]):
		return false
	if not data.get("met", {}) is Dictionary or not data.get("met", {}).values().all(_is_number):
		return false
	return _are_memories(data.get("knows", {}))

## Every piece is a kind this game knows, somewhere, held by nobody or by one saved person
## who holds only it. A side of a trunk holds one stiff thing, or a support with one
## floppy thing on it.
static func _are_pieces(list: Variant, saved_people: Array) -> bool:
	if not _records(list, ["id", "kind", "x", "z"]):
		return false
	var ids := saved_people.map(func(p): return p.id)
	var holders := {}
	var sides := {}
	for entry in list:
		if not _all_numbers(entry, ["x", "z", "moved", "slot", "tx", "tz"]) or not _all_text(entry, ["kind", "holder", "by"]):
			return false
		if not Tuning.PIECES.has(entry.kind):
			return false
		var holder: String = entry.get("holder", "")
		if holder != "":
			if not ids.has(holder) or holders.has(holder):
				return false
			holders[holder] = true
		var slot: float = entry.get("slot", -1)
		if slot != floorf(slot) or slot < -1 or slot > 3:
			return false
		if slot >= 0:
			if holder != "" or not entry.has_all(["tx", "tz"]):
				return false
			var side := "%.1f %.1f %d" % [entry.tx, entry.tz, int(slot)]
			sides[side] = sides.get(side, []) + [entry.kind]
	for kinds in sides.values():
		var floppy: Array = kinds.filter(func(k): return not Tuning.PIECES[k].stiff)
		var stiff: Array = kinds.filter(func(k): return Tuning.PIECES[k].stiff)
		if stiff.size() != 1 or floppy.size() > 1 or (floppy.size() == 1 and not _is_support(stiff[0])):
			return false
	return true

## The saved list is the whole truth: exactly those things, however many. A save from before
## there were any has no list, and leaves them where the island put them.
func _replace_pieces(saved: Array) -> void:
	pieces.clear()
	for entry in saved:
		var thing := add_piece(entry.id, entry.kind, Vector2(entry.x, entry.z))
		thing.holder = entry.get("holder", "")
		thing.by = entry.get("by", "")
		thing.moved = int(entry.get("moved", 0))
		var slot := int(entry.get("slot", -1))
		if slot < 0:
			continue
		# A roof whose tree is not on this island has come down; the thing is not lost.
		var saved_trunk := Vector2(entry.tx, entry.tz)
		for t in trees:
			if t.distance_to(saved_trunk) < 0.05:
				thing.slot = slot
				thing.trunk = t
				thing.position = slot_point(t, slot)
				break
	cover_changed()

static func _are_memories(all: Variant) -> bool:
	if not all is Dictionary:
		return false
	for who in all:
		if not all[who] is Dictionary:
			return false
		for whom in all[who]:
			var m: Variant = all[who][whom]
			if who == whom or not m is Dictionary or not m.has_all(["event", "minute", "where", "hailed"]):
				return false
			if not _all_numbers(m, ["event", "minute", "hailed"]) or not m.where is String:
				return false
	return true

## Saves from before berries ran out have no stock: those bushes start full.
func _restock(saved: Array) -> void:
	for s in sources:
		if not s.has("stock"):
			continue
		s.stock = s.capacity
		s.regrow_at = 0
		for entry in saved:
			if entry.id == s.id:
				s.stock = clampi(int(entry.stock), 0, s.capacity)
				if s.stock < s.capacity:
					# Never longer than one regrowth away, whatever the file says.
					var due := int(entry.regrow_at) if int(entry.regrow_at) > 0 else minute + Tuning.BERRY_REGROW
					s.regrow_at = mini(due, minute + Tuning.BERRY_REGROW)

func _resume(p: Dictionary, entry: Dictionary) -> void:
	p.activity = String(entry.get("activity", "idle"))
	p.need = String(entry.get("need", ""))
	p.target = String(entry.get("target", ""))
	p.why = String(entry.get("why", ""))
	p.timer = int(entry.get("timer", 0))
	p.hail_to = String(entry.get("hail_to", ""))
	p.hail_left = clampi(int(entry.get("hail_left", 0)), 0, Tuning.HAIL_MINUTES)
	p.path = PackedVector2Array()
	# Cover that is not there any more is an errand dropped, not a damaged save.
	if p.need == "shelter" and not covered(p.spot):
		p.activity = "idle"
		p.need = ""
		p.target = ""
		p.why = ""
	var goal: Variant = null
	if p.need == "rest" and p.activity != "sleeping":
		goal = p.home
	elif NEEDS.has(p.need) and p.activity == NEEDS[p.need].going:
		var s := _source(p.target)
		if not s.is_empty():
			goal = s.position
	elif p.activity == "going home":
		goal = p.home
	elif p.need == "shelter" and p.activity == "walking to shelter":
		goal = p.spot
	elif p.activity.begins_with("walking to the "):
		var spot := _landmark(p.target)
		if not spot.is_empty() and spot.going == p.activity:
			goal = spot.position
		else:
			p.activity = "idle"
			p.target = ""
	if goal != null:
		p.path = find_path.call(p.position, goal)
		# Keep the saved route, as long as there is still a way and it ends at the same place.
		var kept := PackedVector2Array()
		for point in entry.get("path", []):
			kept.append(Vector2(point[0], point[1]))
		if not p.path.is_empty() and not kept.is_empty() and kept[-1].distance_to(goal) < 0.01:
			p.path = kept
		# No way there any more: stop and decide again.
		if p.path.is_empty():
			p.activity = "idle"
			p.need = ""
			p.target = ""
