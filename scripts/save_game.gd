class_name SaveGame
extends RefCounted
## One world, saved on this computer. Writes are all-or-nothing and the last good copy is kept.

var path := "user://world.json"
## Name of a damaged file that could not be moved out of the way. While set, nothing is
## written, so neither it nor the backup can be lost.
var blocked := ""
## How a file is moved aside. Tests replace it to make the move fail.
var move := func(from: String, to: String) -> int: return DirAccess.rename_absolute(from, to)
## How the old world is copied and then removed when starting over. Replaced by tests too.
var copy := func(from: String, to: String) -> int: return DirAccess.copy_absolute(from, to)
var remove := func(file_path: String) -> int: return DirAccess.remove_absolute(file_path)

func write(data: Dictionary) -> bool:
	if blocked != "":
		return false
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	if FileAccess.file_exists(path):
		# A world saved by an earlier build is copied once, as it was, since that build may
		# not read what this one writes: before event numbers (13), memories (14), loose
		# things (16) or roofs (17).
		var old := parse(path)
		for added in [["next_event", ".before-13"], ["knows", ".before-14"], ["pieces", ".before-16"], ["roofs", ".before-17"]]:
			if not old.is_empty() and data.has(added[0]) and not old.has(added[0]):
				var before: String = path + added[1]
				if not FileAccess.file_exists(before) and DirAccess.copy_absolute(path, before) != OK:
					return false
				break
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

## Moves a file the game could not use out of the way, where no later save can overwrite it.
func set_aside(file_path: String) -> String:
	var n := 1
	while FileAccess.file_exists("%s.refused-%d" % [path, n]):
		n += 1
	var kept := "%s.refused-%d" % [path, n]
	if move.call(file_path, kept) == OK:
		return kept
	blocked = file_path.get_file()
	return ""

## The newest readable save, or an empty dictionary.
func read() -> Dictionary:
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var data := parse(candidate)
		if not data.is_empty():
			return data
	return {}

## One file as a dictionary; empty if it cannot be read as one.
func parse(file_path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) == OK and json.data is Dictionary:
		return json.data
	return {}

## Starting over keeps the old world in files, in case that was a mistake. Both are copied
## before either is removed, so wherever this fails the newest world is still the one that
## loads. Returns false if the world could not be put away.
func retire() -> bool:
	if blocked != "":
		return false
	# Every world put away keeps its own pair: .old, then .old-2 and so on.
	var kept := path + ".old"
	var n := 2
	while FileAccess.file_exists(kept) or FileAccess.file_exists(kept + ".bak"):
		kept = "%s.old-%d" % [path, n]
		n += 1
	var pairs := []
	if FileAccess.file_exists(path):
		pairs.append([path, kept])
		if FileAccess.file_exists(path + ".bak"):
			pairs.append([path + ".bak", kept + ".bak"])
	elif FileAccess.file_exists(path + ".bak"):
		pairs.append([path + ".bak", kept])
	for pair in pairs:
		if copy.call(pair[0], pair[1]) != OK:
			# These names were free a moment ago, so only half-made copies are cleared away.
			for made in pairs:
				DirAccess.remove_absolute(made[1])
			return false
	# The backup goes first: while the newest file is there, it is what loads.
	pairs.reverse()
	for pair in pairs:
		if remove.call(pair[0]) != OK:
			return false
	return true
