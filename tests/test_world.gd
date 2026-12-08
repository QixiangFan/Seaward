extends SceneTree
## Checks the world maths and the clutch's behaviour without opening a window:
##   godot --headless --path . -s tests/test_world.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0
var _beach: Beach
var _sea: Sea
var _lights: ShoreLights


func _initialize() -> void:
	_beach = Beach.new()
	root.add_child(_beach)  # builds the terrain in _ready
	_sea = Sea.new()
	_sea.beach = _beach
	root.add_child(_sea)
	_lights = ShoreLights.new()
	_lights.beach = _beach
	root.add_child(_lights)


## The checks run on the first frame, once every node is ready.
func _process(_delta: float) -> bool:
	var beach := _beach
	var sea := _sea
	_test_profile()
	_test_terrain(beach)
	_test_heightmap(beach)
	_test_swash()
	_test_obstacles(beach)
	_test_lights()
	_test_single_runs(beach, sea)
	_test_clutch(beach, sea)

	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return true


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _test_profile() -> void:
	var previous := INF
	var z := Beach.Z_MAX
	var monotone := true
	while z >= Beach.Z_MIN:
		var h := Beach.profile_height(z)
		monotone = monotone and h <= previous + 1e-5
		previous = h
		z -= 0.1
	_check(monotone, "the beach profile only ever slopes down towards the sea")


func _test_terrain(beach: Beach) -> void:
	_check(beach.height_at(Beach.NEST.x, Beach.NEST.y) > Sea.max_level() + 0.3,
			"the nest is well above the highest wave")
	for x in [Beach.PLAY_X_MIN, 0.0, Beach.PLAY_X_MAX]:
		_check(beach.height_at(x, Sea.SHORE_Z - 3.0) < Sea.BASE_LEVEL,
				"the sand is under water seaward of the shore at x=%.1f" % x)
	# The ground has no seams: tiny steps never jump.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst := 0.0
	for k in 2000:
		var x := rng.randf_range(Beach.PLAY_X_MIN, Beach.PLAY_X_MAX)
		var z := rng.randf_range(Beach.Z_MIN + 3.0, Beach.PLAY_Z_MAX)
		worst = maxf(worst, absf(beach.height_at(x + 0.001, z) - beach.height_at(x, z)))
		worst = maxf(worst, absf(beach.height_at(x, z + 0.001) - beach.height_at(x, z)))
	_check(worst < 0.002, "the ground is continuous (largest 1 mm step: %.4f m)" % worst)
	_check(beach.normal_at(0.0, -10.0).y > 0.9, "the beach is gentle enough to crawl on")


func _test_heightmap(beach: Beach) -> void:
	var uniforms := beach.heightmap_uniforms()
	var image: Image = beach.heightmap_texture.get_image()
	var dims: Vector2 = uniforms["hm_dims"]
	_check(image.get_width() == int(dims.x) and image.get_height() == int(dims.y),
			"the heightmap covers the whole height grid")
	var origin: Vector2 = uniforms["hm_origin"]
	var cell: float = uniforms["hm_cell"]
	var span: Vector2 = uniforms["hm_range"]
	var worst := 0.0
	for p in [Vector2(0, -30), Vector2(3, -26), Vector2(-5, -20), Vector2(0, -36)]:
		var i := int(roundf((p.x - origin.x) / cell))
		var j := int(roundf((p.y - origin.y) / cell))
		var decoded := lerpf(span.x, span.y, image.get_pixel(i, j).r)
		var actual := beach.height_at(origin.x + i * cell, origin.y + j * cell)
		worst = maxf(worst, absf(decoded - actual))
	_check(worst < 0.01, "the water shader sees the same sand heights (worst error %.4f m)" % worst)


func _test_swash() -> void:
	var in_range := true
	var p := 0.0
	while p < 1.0:
		var s := Sea.swash(p)
		in_range = in_range and s >= 0.0 and s <= 1.0
		p += 0.005
	_check(in_range, "the swash stays between 0 and 1")
	_check(Sea.swash(0.0) == 0.0 and Sea.swash(0.999) == 0.0, "each wave cycle starts and ends with calm water")
	_check(is_equal_approx(Sea.swash(Sea.RUNUP_END), 1.0), "the swash peaks at the end of the run-up")


func _test_obstacles(beach: Beach) -> void:
	var inside_any := false
	for rock in Beach.ROCKS:
		var centre := Vector2(rock[0], rock[1])
		var pushed := beach.resolve(centre + Vector2(0.01, 0.0), Hatchling.RADIUS)
		inside_any = inside_any or pushed.distance_to(centre) < rock[2] + Hatchling.RADIUS - 1e-4
	_check(not inside_any, "rocks push hatchlings out")
	var log_centre := Vector2(Beach.LOGS[0][0], Beach.LOGS[0][1])
	var pushed_log := beach.resolve(log_centre, Hatchling.RADIUS)
	_check(pushed_log.distance_to(log_centre) >= Beach.LOGS[0][4] + Hatchling.RADIUS - 1e-4, "driftwood blocks hatchlings")
	var edge := beach.resolve(Vector2(50.0, 20.0), Hatchling.RADIUS)
	_check(edge.x <= Beach.PLAY_X_MAX and edge.y <= Beach.PLAY_Z_MAX, "hatchlings stay on the playable strip")
	var slowed := false
	var x := Beach.PLAY_X_MIN
	while x < Beach.PLAY_X_MAX and not slowed:
		slowed = beach.slow_factor(Vector2(x, beach.wrack_z(x))) < 1.0
		x += 0.05
	_check(slowed, "the wrack line slows hatchlings down")


func _test_lights() -> void:
	_lights.lights_on = false
	var dark := _lights.sense(Beach.NEST)
	_check(dark.z == 0.0 and Vector2(dark.x, dark.y).dot(ShoreLights.SEA_DIR.normalized()) > 0.999,
			"on a dark beach, the brightest way is the sea")
	_lights.lights_on = true
	var lit := _lights.sense(Beach.NEST)
	_check(lit.z > 0.3, "at the nest, much of the light is artificial (%.2f)" % lit.z)
	_check(lit.x > 0.3, "at the nest, the lights pull towards the town side")
	var shore := _lights.sense(Vector2(0.0, -22.0))
	_check(shore.y < -0.9, "near the water, the sea is the brightest way again")
	_check(Beach.is_lost_zone(Vector2(0.0, 4.0)) and Beach.is_lost_zone(Vector2(13.0, -2.0)),
			"crawling up the dunes or to the boardwalk is lost")
	_check(not Beach.is_lost_zone(Vector2(13.0, -22.0)) and not Beach.is_lost_zone(Beach.NEST),
			"the nest and the shore are not lost")


## One hatchling from the nest, steered by [param pilot_kind], until it reaches
## the sea or is lost. Returns the hatchling.
func _run_one(beach: Beach, sea: Sea, pilot_kind: String) -> Hatchling:
	var h := Hatchling.new(beach, sea, _lights, Beach.NEST, 0.0)
	h.emerge()
	var pilot: RefCounted = TurtleControllers.Autopilot.new(h, beach) if pilot_kind == "smart" \
			else TurtleControllers.Naive.new(h)
	var dt := 1.0 / 60.0
	var elapsed := 0.0
	sea.time = 0.0
	while (h.is_active() or h.state == Hatchling.State.BURIED) and elapsed < 300.0:
		sea.time += dt
		if h.is_crawling():
			pilot.update(dt)
		h.step(dt)
		elapsed += dt
	return h


func _test_single_runs(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = true
	var smart := _run_one(beach, sea, "smart")
	_check(smart.state == Hatchling.State.IN_SEA, "steering for the sea gets past the lights")
	_check(smart.crawl_time > 60.0 and smart.crawl_time < 180.0,
			"the crawl lasts one to three minutes (%.0f s)" % smart.crawl_time)
	_check(smart.rests >= 1, "a hatchling sprinting all the way has to rest (%d rests)" % smart.rests)
	var naive := _run_one(beach, sea, "naive")
	_check(naive.state == Hatchling.State.LOST and naive.cause == Hatchling.Cause.LIGHTS,
			"a hatchling that never steers is drawn to the lights (ended %s at %s)" % [
				Hatchling.State.keys()[naive.state], naive.pos])
	_lights.lights_on = false
	var dark := _run_one(beach, sea, "naive")
	_check(dark.state == Hatchling.State.IN_SEA, "with the lights off, instinct alone finds the sea")
	_lights.lights_on = true


## A whole (smaller) clutch of siblings following instinct.
func _run_clutch(beach: Beach, sea: Sea, lights_on: bool) -> Clutch:
	_lights.lights_on = lights_on
	var clutch := Clutch.new()
	clutch.beach = beach
	clutch.sea = sea
	clutch.lights = _lights
	root.add_child(clutch)
	clutch.setup(60, 4, Beach.NESTS)
	clutch.make_sibling(clutch.hatchlings[0])
	clutch.prewarm()
	var dt := 1.0 / 15.0
	var elapsed := 0.0
	sea.time = 0.0
	while clutch.remaining() > 0 and elapsed < 400.0:
		sea.time += dt
		clutch.advance(dt)
		elapsed += dt
	return clutch


func _test_clutch(beach: Beach, sea: Sea) -> void:
	var dark := _run_clutch(beach, sea, false)
	_check(dark.remaining() == 0, "every hatchling's fate is settled within the night")
	_check(dark.reached >= 57, "with the lights off, nearly all siblings reach the sea (%d/60)" % dark.reached)
	var lit := _run_clutch(beach, sea, true)
	_check(lit.reached >= 15 and lit.reached <= 45,
			"with the lights on, about half are drawn away (%d/60 reached the sea)" % lit.reached)
	_check(lit.reached + lit.lost == 60, "every sibling is counted once")
	dark.free()
	lit.free()
	_lights.lights_on = true
