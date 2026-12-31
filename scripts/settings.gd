class_name Settings
extends RefCounted
## Player preferences, saved on this computer only.

var path := "user://settings.cfg"
var sensitivity := 1.0
var field_of_view := 72.0
var quality := 1  # 0 Low, 1 Medium, 2 High
var show_fps := true

func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	sensitivity = clampf(float(cfg.get_value("play", "sensitivity", sensitivity)), 0.2, 3.0)
	field_of_view = clampf(float(cfg.get_value("play", "field_of_view", field_of_view)), 55.0, 95.0)
	quality = clampi(int(cfg.get_value("video", "quality", quality)), 0, 2)
	show_fps = bool(cfg.get_value("video", "show_fps", show_fps))

func save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("play", "sensitivity", sensitivity)
	cfg.set_value("play", "field_of_view", field_of_view)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.save(path)
