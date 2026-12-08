extends SceneTree
## Runs whole clutches without graphics and prints how many hatchlings reach the
## sea, with the lights on and off. Used to tune the light-pollution numbers.
##   godot --headless --path . -s tools/sim_clutch.gd -- [--seeds=5] [--size=100]

const DT := 1.0 / 15.0
const LIMIT := 400.0

var _beach: Beach
var _sea: Sea
var _lights: ShoreLights
var _only_on := false


func _initialize() -> void:
	_beach = Beach.new()
	root.add_child(_beach)
	_sea = Sea.new()
	_sea.beach = _beach
	root.add_child(_sea)
	_lights = ShoreLights.new()
	_lights.beach = _beach
	root.add_child(_lights)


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
	_lights.build()
	for lights_on in ([true] if _only_on else [true, false]):
		_lights.lights_on = lights_on
		var line := "lights %-3s |" % ("on" if lights_on else "off")
		var total := 0
		for s in seeds:
			var result := run(size, s + 1)
			total += result.reached
			line += " %3d/%d (%3.0fs, %4.1f µs/step)" % [result.reached, size, result.time, result.cost]
		print(line, " | mean %.0f%%" % (100.0 * total / (seeds * size)))
	return true


func run(size: int, seed_value: int) -> Dictionary:
	var clutch := Clutch.new()
	clutch.beach = _beach
	clutch.sea = _sea
	clutch.lights = _lights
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
	var result := {"reached": clutch.reached, "lost": clutch.lost, "time": t, "cost": cost}
	clutch.free()
	return result
