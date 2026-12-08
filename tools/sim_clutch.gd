extends SceneTree
## Runs whole clutches without graphics and prints how many hatchlings reach the
## sea, with the lights on and off, and what the others were lost to. Used to
## tune the light-pollution numbers and the hazards.
##   godot --headless --path . -s tools/sim_clutch.gd -- [--seeds=5] [--size=100]
##       [--on-only] [--no-hazards] [--hotel=..] [--promenade=..] [--boardwalk=..]

const DT := 1.0 / 15.0
const LIMIT := 400.0

var _beach: Beach
var _sea: Sea
var _lights: ShoreLights
var _crabs: GhostCrabs
var _birds: Seabirds
var _only_on := false
var _hazards := true


func _initialize() -> void:
	_beach = Beach.new()
	root.add_child(_beach)
	_sea = Sea.new()
	_sea.beach = _beach
	root.add_child(_sea)
	_lights = ShoreLights.new()
	_lights.beach = _beach
	root.add_child(_lights)
	_crabs = GhostCrabs.new()
	_crabs.beach = _beach
	root.add_child(_crabs)
	_birds = Seabirds.new()
	_birds.beach = _beach
	root.add_child(_birds)


func _process(_delta: float) -> bool:
	var seeds := 5
	var size := Clutch.SIZE
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = arg.trim_prefix("--seeds=").to_int()
		elif arg.begins_with("--size="):
			size = arg.trim_prefix("--size=").to_int()
		elif arg.begins_with("--hotel="):
			_lights.hotel_brightness = arg.trim_prefix("--hotel=").to_float()
		elif arg.begins_with("--promenade="):
			_lights.promenade_brightness = arg.trim_prefix("--promenade=").to_float()
		elif arg.begins_with("--boardwalk="):
			_lights.boardwalk_brightness = arg.trim_prefix("--boardwalk=").to_float()
		elif arg == "--on-only":
			_only_on = true
		elif arg == "--no-hazards":
			_hazards = false
	_lights.build()
	for lights_on in ([true] if _only_on else [true, false]):
		_lights.lights_on = lights_on
		var line := "lights %-3s |" % ("on" if lights_on else "off")
		var total := 0
		var causes := {}
		for s in seeds:
			var result := run(size, s + 1)
			total += result.reached
			for cause: String in result.causes:
				causes[cause] = causes.get(cause, 0) + result.causes[cause]
			line += " %3d/%d (%3.0fs, %4.1f µs/step)" % [result.reached, size, result.time, result.cost]
		print(line, " | mean %.0f%%" % (100.0 * total / (seeds * size)))
		var breakdown := "          lost:"
		for cause: String in causes:
			breakdown += " %s %.1f%%" % [cause, 100.0 * causes[cause] / (seeds * size)]
		print(breakdown)
	return true


func run(size: int, seed_value: int) -> Dictionary:
	var clutch := Clutch.new()
	clutch.beach = _beach
	clutch.sea = _sea
	clutch.lights = _lights
	var night := Night.new()
	night.lights = _lights
	root.add_child(night)
	if _hazards:
		clutch.night = night
		_crabs.build()
		clutch.crabs = _crabs
		_birds.night = night
		_birds.build()
		clutch.birds = _birds
	root.add_child(clutch)
	clutch.setup(size, seed_value, Beach.NESTS)
	clutch.make_sibling(clutch.hatchlings[0])
	clutch.prewarm()
	_sea.time = 0.0
	var t := 0.0
	var steps := 0
	var started := Time.get_ticks_usec()
	while clutch.remaining() > 0 and t < LIMIT:
		_sea.time += DT
		clutch.advance(DT)
		t += DT
		for h in clutch.hatchlings:
			if h.state != Hatchling.State.BURIED and h.state != Hatchling.State.GONE:
				steps += 1
	var cost := float(Time.get_ticks_usec() - started) / maxf(steps, 1)
	var causes := {}
	for cause: Hatchling.Cause in clutch.lost_by:
		causes[(Hatchling.Cause.keys()[cause] as String).to_lower()] = clutch.lost_by[cause]
	var result := {"reached": clutch.reached, "lost": clutch.lost, "time": t, "cost": cost, "causes": causes}
	clutch.free()
	night.free()
	_lights.sea_boost = 1.0
	return result
