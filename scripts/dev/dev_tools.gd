extends Node
## Developer helpers driven by user command-line arguments (the ones after `--`).
## None of them are used in a normal game.
##
##   --screenshot=<path>     save a PNG after a short warm-up, then quit
##   --shots=<dir>           save shot_<seconds>.png into <dir> at each --shot-times
##   --shot-times=<a,b,...>  game seconds for --shots (default 3)
##   --autopilot             let the autopilot steer for the sea instead of the player
##   --autopilot=naive       hold "crawl" and never steer (shows where instinct leads)
##   --skip-title            start crawling straight away
##   --lights=off            switch off the lights behind the beach
##   --clutch=<n>            hatchlings in the clutch (default 100)
##   --seed=<n>              make the clutch the same every run
##   --start=<x>,<z>         start the hatchling here instead of the nest
##   --heading=<degrees>     start facing this way (0 = the sea, 180 = the dunes)
##   --night-start=<seconds> start the night's clock here (60 = first light, 180 = sunrise)
##   --hide-ui               hide the HUD (clean screenshots)
##   --report                print SEAWARD_EVENT lines and a SEAWARD_REPORT {json} line
##   --quit-on-finish        quit when a run ends
##   --quit-after=<seconds>  quit after this many game seconds
##   --ending=<page>         jump to a page of the ending: numbers, deep or actions
##   --locale=<code>         show the game in this language (en, zh_CN)
##   --difficulty=<level>    easy, normal or hard (scripted runs default to normal)
##   --protect[=<list>]      a protected night: all, or some of lights,flat,clean,careful
##   --first-night=<n>       pretend a first night was played on this --seed with n
##                           reaching the sea (not saved; for protector-mode screens)
##   --panel=<name>          open a title-screen panel: settings or protect

const WARMUP_FRAMES := 30

var _args := {}
var _clock := 0.0
var _shots_dir := ""
var _shot_times: Array[float] = []
var _quit_after := -1.0


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var eq := arg.find("=")
		if eq < 0:
			_args[arg.substr(2)] = ""
		else:
			_args[arg.substr(2, eq - 2)] = arg.substr(eq + 1)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if has("screenshot"):
		_take_screenshot(value("screenshot"))
	if has("shots"):
		_shots_dir = value("shots")
		DirAccess.make_dir_recursive_absolute(_shots_dir)
		for part in value("shot-times", "3").split(",", false):
			_shot_times.append(part.to_float())
		_shot_times.sort()
	if has("quit-after"):
		_quit_after = value("quit-after").to_float()
	if has("locale"):
		TranslationServer.set_locale(value("locale"))
	if has("difficulty"):
		NightPlan.difficulty = maxi(0, ["easy", "normal", "hard"].find(value("difficulty")))
	if has("first-night"):
		Settings.load_once()
		Settings.first_night = {"seed": value("seed", "3").to_int(), "difficulty": NightPlan.difficulty,
				"total": Clutch.SIZE, "reached": value("first-night").to_int(), "lost_by": {}}
	if has("protect"):
		var what := value("protect").split(",", false)
		var all := what.is_empty() or what.has("all")
		NightPlan.lights_off = all or what.has("lights")
		NightPlan.flat = all or what.has("flat")
		NightPlan.clean = all or what.has("clean")
		NightPlan.careful = all or what.has("careful")


## True for scripted runs, which must not pause when the window loses focus.
func automated() -> bool:
	return has("autopilot") or has("shots") or has("screenshot") or has("quit-after")


func has(flag: String) -> bool:
	return _args.has(flag)


func value(flag: String, default := "") -> String:
	return _args.get(flag, default)


## Prints a timestamped game event when --report is on.
func event(what: String) -> void:
	if has("report"):
		print("SEAWARD_EVENT %7.2f %s" % [_clock, what])


## Called by the game when a run ends, with numbers worth checking.
func finished(report: Dictionary) -> void:
	if has("report"):
		print("SEAWARD_REPORT ", JSON.stringify(report))
	if has("quit-on-finish"):
		SoundScape.quit_cleanly(get_tree())


func _process(delta: float) -> void:
	_clock += delta
	if not _shot_times.is_empty() and _clock >= _shot_times[0]:
		var at: float = _shot_times.pop_front()
		_save_shot(_shots_dir.path_join("shot_%05.1f.png" % at))
		if _shot_times.is_empty() and not has("quit-on-finish") and _quit_after < 0.0:
			SoundScape.quit_cleanly(get_tree())
	if _quit_after >= 0.0 and _clock >= _quit_after:
		_quit_after = -1.0
		SoundScape.quit_cleanly(get_tree())


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null:
		push_error("No viewport image (headless?): " + path)
		return
	var err := image.save_png(path)
	if err == OK:
		print("Shot saved: ", path)
	else:
		push_error("Shot failed (%s): %s" % [error_string(err), path])


func _take_screenshot(path: String) -> void:
	for _frame in WARMUP_FRAMES:
		await get_tree().process_frame
	await _save_shot(path)
	SoundScape.quit_cleanly(get_tree())
