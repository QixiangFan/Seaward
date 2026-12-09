class_name Settings
extends RefCounted
## The player's settings, and the night remembered between visits for protector
## mode, kept in user://settings.cfg (in a browser, in its local storage).

const PATH := "user://settings.cfg"
const LANGUAGES: Array[String] = ["zh_CN", "en"]

## 0–1, on top of SoundScape.MASTER_VOLUME_DB.
static var volume := 1.0
## A locale from LANGUAGES. The game starts in English until the player
## chooses otherwise.
static var language := "en"
static var fullscreen := false
static var difficulty: int = Difficulty.Level.NORMAL
## The last night played with no protections, to compare a protected night
## with: "seed", "difficulty", "total", "reached", and "lost_by" (cause name →
## count). Empty until one has been played.
static var first_night := {}

static var _loaded := false


static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	volume = clampf(file.get_value("audio", "volume", volume), 0.0, 1.0)
	language = file.get_value("display", "language", language)
	if not LANGUAGES.has(language):
		language = "en"
	fullscreen = file.get_value("display", "fullscreen", fullscreen)
	difficulty = clampi(file.get_value("game", "difficulty", difficulty), 0, Difficulty.Level.size() - 1)
	first_night = file.get_value("game", "first_night", first_night)


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("audio", "volume", volume)
	file.set_value("display", "language", language)
	file.set_value("display", "fullscreen", fullscreen)
	file.set_value("game", "difficulty", difficulty)
	file.set_value("game", "first_night", first_night)
	file.save(PATH)


## Puts the settings into effect.
static func apply() -> void:
	apply_volume()
	# A --locale given on the command line wins (screenshots in each language).
	# (Read straight from the arguments: this class is also used by tests,
	# which run without the DevTools autoload.)
	var forced := false
	for arg in OS.get_cmdline_user_args():
		forced = forced or arg.begins_with("--locale")
	if not forced:
		TranslationServer.set_locale(language)
	# A browser only allows full screen in answer to a click.
	if not OS.has_feature("web"):
		apply_fullscreen()


static func apply_volume() -> void:
	var bus := AudioServer.get_bus_index(&"Master")
	AudioServer.set_bus_mute(bus, volume <= 0.001)
	AudioServer.set_bus_volume_db(bus, SoundScape.MASTER_VOLUME_DB + linear_to_db(maxf(volume, 0.001)))


static func apply_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen != is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


## The language shown now: one of LANGUAGES.
static func current_language() -> String:
	return "zh_CN" if TranslationServer.get_locale().begins_with("zh") else "en"
