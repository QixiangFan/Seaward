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
	_test_surface(sea)
	_test_obstacles(beach)
	_test_lights()
	_test_traces(beach, sea)
	_test_tangles(beach, sea)
	_test_crabs(beach, sea)
	_test_birds(beach, sea)
	_test_sunrise(beach, sea)
	_test_surf(beach, sea)
	_test_fish(beach, sea)
	_test_single_runs(beach, sea)
	_test_hazard_runs(beach, sea)
	_test_clutch(beach, sea)
	_test_protected_beach(sea)
	_test_beams()
	_test_visitors(beach, sea)
	_test_difficulty(beach, sea)
	_test_night_plan()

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
	# Also where footprints, ruts and holes are cut into it.
	worst = 0.0
	for k in 3000:
		var pit: Array = Beach.PITS[k % Beach.PITS.size()]
		var x := rng.randf_range(-12.0, 14.0)
		var z := Beach.track_z(x) + rng.randf_range(-1.0, 1.0)
		if k % 3 == 0:
			x = pit[0] + rng.randf_range(-0.8, 0.8)
			z = pit[1] + rng.randf_range(-0.8, 0.8)
		worst = maxf(worst, absf(beach.height_at(x + 0.001, z) - beach.height_at(x, z)))
		worst = maxf(worst, absf(beach.height_at(x, z + 0.001) - beach.height_at(x, z)))
	_check(worst < 0.003, "the ground is continuous across ruts and holes (largest 1 mm step: %.4f m)" % worst)
	var x0 := 2.0
	var rut := Vector2(x0, Beach.track_z(x0) + Beach.TRACK_GAUGE * 0.5)
	var drop := beach.height_at(rut.x, rut.y + 0.4) - beach.height_at(rut.x, rut.y)
	_check(drop > Beach.RUT_DEPTH * 0.7, "a tyre rut is cut into the sand (%.3f m deep)" % drop)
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


## Sets the sea's clock to [param p] of the way through a wave cycle.
func _set_phase(sea: Sea, p: float) -> void:
	sea.time = Sea.PERIOD * (10.0 + p)


func _test_surface(sea: Sea) -> void:
	_set_phase(sea, Sea.BREAK_PHASE - 0.001)
	var x := 2.0
	var line := Sea.break_line(x)
	var crest := sea.surface_at(x, line) - sea.level()
	_check(crest > 0.35, "the swell stands high at the break line just before it breaks (%.2f m)" % crest)
	_check(absf(sea.surface_at(x, Sea.SHORE_Z) - sea.level()) < 0.03, "the swell has died away by the shore")
	_check(Sea.safe_line(x) < line - 2.0, "clear of the surf is well past the break line")
	_set_phase(sea, Sea.BREAK_PHASE + 0.05)
	_check(sea.flow_at(x, line + 3.0) > 0.3, "the broken wave rushes towards the beach")
	_check(sea.flow_at(x, line - 3.0) == 0.0, "past the break line the water does not rush in")
	_set_phase(sea, 0.7)
	_check(sea.flow_at(x, line + 3.0) < -0.2, "the backwash runs out to sea")
	_check(sea.surface_normal(x, -38.0).y > 0.9, "the water surface faces up")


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


## A hatchling already out of the nest at [param p], facing [param heading],
## that ignores its instinct (so a test can steer it exactly).
func _fresh(beach: Beach, sea: Sea, p: Vector2, heading: float) -> Hatchling:
	var h := Hatchling.new(beach, sea, _lights, p, heading)
	h.emerge()
	h.step(Hatchling.EMERGE_TIME + 0.01)
	h.light_bias = 0.0
	return h


## Crawls [param h] at full throttle (sprinting if [param sprint]) for up to
## [param seconds], steering by [param steer] (a function of time), until
## [param done] (given the hatchling) is true. Returns how long that took, or INF.
func _drive(h: Hatchling, seconds: float, sprint: bool, done: Callable, steer := Callable()) -> float:
	var dt := 1.0 / 60.0
	var t := 0.0
	while t < seconds:
		h.throttle = 1.0
		h.sprint = sprint
		h.steer = steer.call(t) if steer.is_valid() else 0.0
		h.step(dt)
		t += dt
		if done.call(h):
			return t
	return INF


func _test_traces(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var pit: Array = Beach.PITS[0]
	var centre := Vector2(pit[0], pit[1])
	var rim: float = (pit[2] as float) + 0.05
	_check(beach.in_hole(centre), "a dug hole is deep enough to hold a hatchling")
	var h := _fresh(beach, sea, centre, 0.0)
	var out_of_pit := func(x: Hatchling) -> bool: return x.pos.distance_to(centre) > rim
	_check(_drive(h, 25.0, false, out_of_pit) == INF and h.slipping or h.pos.distance_to(centre) < rim,
			"crawling straight at the wall of a hole never gets out")
	h = _fresh(beach, sea, centre, 0.0)
	var took := _drive(h, 12.0, true, out_of_pit)
	_check(took < 12.0, "sprinting scrambles up and out of a hole (%.1f s)" % took)
	var weak := _fresh(beach, sea, centre, 0.0)
	weak.strength = 0.65
	_check(_drive(weak, 12.0, true, out_of_pit) == INF,
			"a weak sibling cannot scramble out")

	# Tyre ruts run along the beach: two of them, a track's width apart.
	var x := 2.0
	var inland_rut := Beach.track_z(x) + Beach.TRACK_GAUGE * 0.5
	var seaward_rut := Beach.track_z(x) - Beach.TRACK_GAUGE * 0.5
	var start := Vector2(x, inland_rut + 0.35)
	h = _fresh(beach, sea, start, 0.0)
	_check(_drive(h, 25.0, false, func(x: Hatchling) -> bool: return x.pos.y < inland_rut - 0.2) == INF,
			"crawling straight across a tyre rut gets a hatchling stuck in it")
	h = _fresh(beach, sea, start, 0.0)
	took = _drive(h, 20.0, true, func(x: Hatchling) -> bool: return x.pos.y < seaward_rut - 0.2)
	_check(took < 20.0, "sprinting gets across both ruts (%.1f s)" % took)
	h = _fresh(beach, sea, start, 1.0)
	took = _drive(h, 30.0, false, func(x: Hatchling) -> bool: return x.pos.y < inland_rut - 0.2)
	_check(took < 30.0, "climbing out of a rut at a slant works without sprinting (%.1f s)" % took)
	_lights.lights_on = true


func _test_tangles(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var line: Array = Beach.TANGLES[0]
	var at := Vector2(line[0], line[1])
	var h := _fresh(beach, sea, at + Vector2(0.0, 0.6), 0.0)
	_check(_drive(h, 8.0, false, func(x: Hatchling) -> bool: return x.tangle > 0.0) < 8.0,
			"crawling into fishing line gets a hatchling caught")
	var start := h.pos
	_check(_drive(h, 10.0, false, func(x: Hatchling) -> bool: return x.tangle <= 0.0) == INF and h.pos == start,
			"pushing forward does not free a tangled hatchling")
	var wriggle := func(t: float) -> float: return 1.0 if int(t / 0.25) % 2 == 0 else -1.0
	var took := _drive(h, 10.0, false, func(x: Hatchling) -> bool: return x.tangle <= 0.0, wriggle)
	_check(took < 10.0, "wriggling one way and then the other frees it (%.1f s)" % took)
	_check(_drive(h, 8.0, false, func(x: Hatchling) -> bool: return x.pos.distance_to(at) > (line[2] as float) + 0.1) < 8.0,
			"once free, it crawls clear of the line")
	_lights.lights_on = true


func _test_crabs(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var crabs := GhostCrabs.new()
	crabs.beach = beach
	root.add_child(crabs)
	var burrow := Beach.BURROWS[0]
	_check(crabs.watching_near(burrow + Vector2(0.0, 2.0), 3.0), "a crab watches from each burrow")
	# A hatchling resting near the burrow is caught and dragged underground.
	var resting := _fresh(beach, sea, burrow + Vector2(0.0, -0.7), 0.0)
	var group: Array[Hatchling] = [resting]
	var dt := 1.0 / 60.0
	var threatened := false
	for k in 600:
		crabs.advance(dt, group)
		resting.throttle = 0.0
		resting.step(dt)
		threatened = threatened or crabs.threat_to(resting).x != INF
	_check(threatened, "the crab's rush is visible to the hatchling it is after")
	_check(resting.state == Hatchling.State.GONE and resting.cause == Hatchling.Cause.CRAB,
			"a hatchling resting by a burrow is taken by the crab")
	# The crab has eaten; build afresh for a hungry one.
	crabs.build()
	var crawler := _fresh(beach, sea, burrow + Vector2(0.0, -0.85), 0.0)
	var sprinter := _fresh(beach, sea, burrow + Vector2(0.0, -0.85), 0.0)
	for pair: Array in [[crawler, false], [sprinter, true]]:
		crabs.build()
		var h: Hatchling = pair[0]
		var one: Array[Hatchling] = [h]
		for k in 600:
			crabs.advance(dt, one)
			if h.is_crawling():
				h.throttle = 1.0
				h.sprint = pair[1]
				h.step(dt)
	_check(crawler.cause == Hatchling.Cause.CRAB, "crawling away from a crab is too slow")
	_check(sprinter.is_crawling(), "sprinting away from a crab escapes it")
	crabs.free()
	_lights.lights_on = true


func _test_birds(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var night := Night.new()
	root.add_child(night)
	var birds := Seabirds.new()
	birds.beach = beach
	birds.night = night
	root.add_child(birds)
	night.time = Night.DAWN_START
	var start := Vector2(-4.5, -15.0)
	var results := {}
	for kind in ["straight", "dodging"]:
		birds.build()
		var h := _fresh(beach, sea, start, 0.0)
		var pilot := TurtleControllers.Autopilot.new(h, beach, null, birds)
		_send_gull(birds, h)
		var one: Array[Hatchling] = [h]
		var dt := 1.0 / 60.0
		for k in 360:
			if h.is_crawling():
				if kind == "dodging":
					pilot.update(dt)
				else:
					h.throttle = 1.0
			h.step(dt)
			birds.advance(dt, one)
		results[kind] = h
	_check(results["straight"].cause == Hatchling.Cause.BIRD, "a gull diving at a hatchling crawling straight on catches it")
	_check(results["dodging"].is_crawling(), "swerving and sprinting when the gull dives makes it miss")

	# A gull picks the hatchling on its own over one in a crowd.
	birds.build()
	var gull: Seabirds.Bird = birds.birds[0]
	gull.pos = Vector3(start.x, 3.0, start.y)
	var alone := _fresh(beach, sea, start + Vector2(1.0, 0.0), 0.0)
	var crowd: Array[Hatchling] = [alone]
	for k in 5:
		crowd.append(_fresh(beach, sea, start + Vector2(-0.8 + 0.05 * k, 0.03 * k), 0.0))
	_check(birds._choose(gull, crowd) == alone, "a gull goes for a hatchling on its own, not one in a crowd")
	birds.free()
	night.free()
	_lights.lights_on = true


## Puts the first gull over [param h], about to dive; keeps the others away.
func _send_gull(birds: Seabirds, h: Hatchling) -> void:
	for bird in birds.birds:
		bird.arrive_at = 1e9
	var gull: Seabirds.Bird = birds.birds[0]
	gull.mode = Seabirds.Mode.CIRCLE
	gull.centre = h.pos
	gull.patrol = h.pos
	gull.patrol_in = 100.0
	gull.pos = birds._circle_point(gull)
	gull.hunt_in = 0.5


func _test_sunrise(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var night := Night.new()
	root.add_child(night)
	_check(night.heat() == 1.0 and night.dawn() == 0.0, "the night starts cool and dark")
	night.time = Night.SUNRISE * 0.5 + Night.DAWN_START * 0.5
	_check(night.heat() > 1.0 and night.dawn() > 0.0 and night.dawn() < 1.0, "the sand warms as the sky pales")
	night.time = 0.0
	var clutch := Clutch.new()
	clutch.beach = beach
	clutch.sea = sea
	clutch.lights = _lights
	clutch.night = night
	root.add_child(clutch)
	clutch.setup(3, 1, Beach.NESTS)
	var pit: Array = Beach.PITS[0]
	var line: Array = Beach.TANGLES[0]
	var spots := [Vector2(pit[0], pit[1]), Vector2(line[0], line[1]), Vector2(-1.0, -9.0)]
	for k in 3:
		var h := clutch.hatchlings[k]
		h.place(spots[k], 0.0)
		h.emerge()
		h.step(Hatchling.EMERGE_TIME + 0.01)
	clutch.make_sibling(clutch.hatchlings[0])
	clutch.hatchlings[0].strength = 0.5
	clutch.hatchlings[1].tangle = 5.0
	clutch.hatchlings[2].tired = true
	clutch.hatchlings[2].stamina = 0.0
	var swimmer := _swimmer(beach, sea, Vector2(-1.0, Sea.break_line(-1.0) + 2.0))
	night.time = Night.SUNRISE - 0.05
	clutch.advance(0.1)
	var causes := clutch.hatchlings.map(func(h: Hatchling) -> Hatchling.Cause: return h.cause)
	_check(causes == [Hatchling.Cause.TRAPPED, Hatchling.Cause.TANGLED, Hatchling.Cause.SUN],
			"at sunrise those still on the beach are lost: in a hole, in fishing line, in the open (%s)" % [causes])
	_check(clutch.remaining() == 0 and clutch.lost_by.get(Hatchling.Cause.SUN, 0) == 1,
			"the clutch counts each cause")
	# A hatchling already in the surf is not on the hot sand.
	var group: Array[Hatchling] = [swimmer]
	clutch.hatchlings.append_array(group)
	clutch.call("_sunrise")
	_check(swimmer.is_swimming(), "the sunrise spares a hatchling already in the surf")
	clutch.free()
	night.free()
	_lights.lights_on = true


## A hatchling already swimming at [param p], facing the sea.
func _swimmer(beach: Beach, sea: Sea, p: Vector2) -> Hatchling:
	var h := Hatchling.new(beach, sea, _lights, p, 0.0)
	h.state = Hatchling.State.SWIMMING
	h.height = sea.surface_at(p.x, p.y)
	return h


## Steps [param h] with the sea's clock running, swimming at full throttle and
## diving when [param dive] (a function of the hatchling) says so, for up to
## [param seconds] or until it is no longer swimming. Returns the time taken.
func _swim(h: Hatchling, sea: Sea, seconds: float, dive: Callable, pilot: RefCounted = null,
		fish: PredatorFish = null) -> float:
	var dt := 1.0 / 60.0
	var t := 0.0
	var one: Array[Hatchling] = [h]
	while t < seconds and (h.is_swimming() or h.is_crawling()):
		sea.time += dt
		if pilot != null:
			pilot.update(dt)
		else:
			h.throttle = 1.0
			h.steer = 0.0
			h.sprint = dive.call(h)
		h.step(dt)
		if fish != null:
			fish.advance(dt, one)
		t += dt
	return t


func _test_surf(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var x := 1.0
	var line := Sea.break_line(x)
	var never := func(_h: Hatchling) -> bool: return false
	var on_time := func(h: Hatchling) -> bool: return TurtleControllers.wave_coming(h, 0.0)
	# Right at the break line as the wave comes down.
	var results := {}
	for kind in ["still", "diving"]:
		var h := _swimmer(beach, sea, Vector2(x, line + 0.5))
		_set_phase(sea, Sea.HIT_START - 0.04)
		var start := h.pos.y
		var dive: Callable = never if kind == "still" else on_time
		var dt := 1.0 / 60.0
		for k in 150:
			sea.time += dt
			h.throttle = 0.0
			h.sprint = dive.call(h)
			h.step(dt)
		results[kind] = [h.tumbles, h.pos.y - start]
	_check(results["still"][0] == 1 and results["still"][1] > 1.5,
			"a breaking wave rolls over a hatchling that does not dive and carries it back (%.1f m)" % results["still"][1])
	_check(results["diving"][0] == 0 and results["diving"][1] < results["still"][1] * 0.5,
			"diving under the breaking wave lets it pass over (%.1f m back)" % results["diving"][1])

	# The surf only counts as the sea once the hatchling is past it.
	var swimmer := _swimmer(beach, sea, Vector2(x, line + 4.0))
	var reached := [false, 0.0]
	var on_reached := func() -> void:
		reached[0] = true
		reached[1] = swimmer.pos.y
	swimmer.reached_sea.connect(on_reached)
	_set_phase(sea, 0.5)
	var took := _swim(swimmer, sea, 120.0, on_time)
	swimmer.reached_sea.disconnect(on_reached)
	_check(reached[0] and reached[1] < Sea.safe_line(swimmer.pos.x) + 0.05 and reached[1] > Sea.safe_line(swimmer.pos.x) - 0.1,
			"a swimmer reaches the sea only once it is past the breakers (%.1f m)" % reached[1])
	# Diving at the right moment gets through far quicker.
	var plodder := _swimmer(beach, sea, Vector2(x, line + 4.0))
	_set_phase(sea, 0.5)
	var plodded := _swim(plodder, sea, 200.0, never)
	_check(plodder.tumbles >= 1 and plodded > took + 6.0,
			"never diving, the waves roll it over and hold it back (%.0f s vs %.0f s, %d tumbles)" % [plodded, took, plodder.tumbles])

	# Hatchlings in the shallows are washed in and out, and crawl again on sand.
	var washed := _swimmer(beach, sea, Vector2(x, -24.0))
	_set_phase(sea, Sea.RUNUP_END - 0.01)
	var crawled := false
	var dt := 1.0 / 60.0
	for k in 300:
		sea.time += dt
		washed.throttle = 0.0
		washed.step(dt)
		crawled = crawled or washed.is_crawling()
	_check(crawled, "left behind by the backwash on the sand, a hatchling crawls again")
	_lights.lights_on = true


func _test_fish(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var fish := PredatorFish.new()
	fish.sea = sea
	root.add_child(fish)
	var results := {}
	for kind in ["straight", "breaking away"]:
		fish.build()
		var f: PredatorFish.Fish = fish.fish[1]
		for other in fish.fish:
			if other != f:
				other.mode = PredatorFish.Mode.DEEP
				other.timer = 1e9
		var x := f.home_x
		f.pos = Vector2(x, Sea.safe_line(x) + 1.0)
		f.heading = PI * 0.5
		var h := _swimmer(beach, sea, Vector2(x + 0.3, Sea.break_line(x) - 0.4))
		_set_phase(sea, 0.6)
		var pilot: RefCounted = null
		if kind == "breaking away":
			pilot = TurtleControllers.Autopilot.new(h, beach, null, null, fish)
		var never := func(_h: Hatchling) -> bool: return false
		_swim(h, sea, 30.0, never, pilot, fish)
		results[kind] = h
	_check(results["straight"].cause == Hatchling.Cause.FISH,
			"a fish catches a hatchling swimming straight past it (ended %s)" % Hatchling.State.keys()[results["straight"].state])
	_check(results["breaking away"].state == Hatchling.State.IN_SEA,
			"turning hard and diving as the fish charges gets away (ended %s, %s)" % [
				Hatchling.State.keys()[results["breaking away"].state], Hatchling.Cause.keys()[results["breaking away"].cause]])
	fish.free()
	_lights.lights_on = true


## One hatchling from the nest, steered by [param pilot_kind], until it reaches
## the sea or is lost. Returns the hatchling.
func _run_one(beach: Beach, sea: Sea, pilot_kind: String) -> Hatchling:
	var h := Hatchling.new(beach, sea, _lights, Beach.NEST, 0.0)
	h.emerge()
	var pilot: RefCounted
	match pilot_kind:
		"smart":
			pilot = TurtleControllers.Autopilot.new(h, beach)
		"naive":
			pilot = TurtleControllers.Naive.new(h)
		"instinct":
			pilot = TurtleControllers.Sibling.new(h, beach, 7)
	var dt := 1.0 / 60.0
	var elapsed := 0.0
	sea.time = 0.0
	while (h.is_active() or h.state == Hatchling.State.BURIED) and elapsed < 300.0:
		sea.time += dt
		if h.can_move():
			pilot.update(dt)
		h.step(dt)
		elapsed += dt
	return h


func _test_single_runs(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = true
	var smart := _run_one(beach, sea, "smart")
	_check(smart.state == Hatchling.State.IN_SEA, "steering for the sea gets past the lights")
	var on_sand := smart.crawl_time - smart.swim_time
	_check(on_sand > 60.0 and on_sand < 180.0, "the crawl lasts one to three minutes (%.0f s)" % on_sand)
	_check(smart.swim_time > 15.0 and smart.swim_time < 50.0,
			"the swim out through the surf takes under a minute (%.0f s)" % smart.swim_time)
	var sprinter := _fresh(beach, sea, Beach.NEST, 0.0)
	var worn_out := _drive(sprinter, 30.0, true, func(x: Hatchling) -> bool: return x.tired)
	_check(worn_out > 10.0 and worn_out < 20.0, "a hatchling that sprints without a break has to rest (after %.1f s)" % worn_out)
	var naive := _run_one(beach, sea, "naive")
	_check(naive.state == Hatchling.State.LOST and naive.cause == Hatchling.Cause.LIGHTS,
			"a hatchling that never steers is drawn to the lights (ended %s at %s)" % [
				Hatchling.State.keys()[naive.state], naive.pos])
	_lights.lights_on = false
	var dark := _run_one(beach, sea, "instinct")
	_check(dark.state == Hatchling.State.IN_SEA, "with the lights off, instinct alone finds the sea (ended %s at %s)" % [
				Hatchling.State.keys()[dark.state], dark.pos])
	_lights.lights_on = true


## The smart autopilot, as the player, with the crabs and gulls out and the dawn
## coming: from the nest, and from further along the beach with the gulls
## already here.
func _test_hazard_runs(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = true
	for case: Array in [[Beach.NEST, 0.0], [Vector2(4.0, -2.0), Night.DAWN_START], [Vector2(-5.0, -4.0), Night.DAWN_START + 40.0]]:
		var night := Night.new()
		night.lights = _lights
		root.add_child(night)
		night.time = case[1]
		var crabs := GhostCrabs.new()
		crabs.beach = beach
		root.add_child(crabs)
		var birds := Seabirds.new()
		birds.beach = beach
		birds.night = night
		root.add_child(birds)
		var h := Hatchling.new(beach, sea, _lights, case[0], 0.0)
		h.emerge()
		var fish := PredatorFish.new()
		fish.sea = sea
		root.add_child(fish)
		var pilot := TurtleControllers.Autopilot.new(h, beach, crabs, birds, fish)
		var one: Array[Hatchling] = [h]
		var dt := 1.0 / 60.0
		var elapsed := 0.0
		while (h.is_active() or h.state == Hatchling.State.BURIED) and elapsed < 300.0:
			sea.time += dt
			night.advance(dt)
			h.heat = night.heat()
			if h.can_move():
				pilot.update(dt)
			h.step(dt)
			crabs.advance(dt, one)
			birds.advance(dt, one)
			fish.advance(dt, one)
			elapsed += dt
		_check(h.state == Hatchling.State.IN_SEA, "the smart autopilot gets past holes, crabs, gulls, waves and fish from %s (ended %s, %s, at %s after %.0f s)" % [
				case[0], Hatchling.State.keys()[h.state], Hatchling.Cause.keys()[h.cause], h.pos, elapsed])
		crabs.free()
		birds.free()
		fish.free()
		night.free()
		_lights.sea_boost = 1.0


## A whole (smaller) clutch of siblings following instinct, through the night
## with the crabs and gulls out.
func _run_clutch(beach: Beach, sea: Sea, lights_on: bool) -> Clutch:
	_lights.lights_on = lights_on
	var clutch := Clutch.new()
	clutch.beach = beach
	clutch.sea = sea
	clutch.lights = _lights
	var night := Night.new()
	night.lights = _lights
	clutch.add_child(night)
	clutch.night = night
	var crabs := GhostCrabs.new()
	crabs.beach = beach
	clutch.add_child(crabs)
	clutch.crabs = crabs
	var birds := Seabirds.new()
	birds.beach = beach
	birds.night = night
	clutch.add_child(birds)
	clutch.birds = birds
	var fish := PredatorFish.new()
	fish.sea = sea
	clutch.add_child(fish)
	clutch.fish = fish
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
	_lights.sea_boost = 1.0
	return clutch


func _test_clutch(beach: Beach, sea: Sea) -> void:
	var dark := _run_clutch(beach, sea, false)
	_check(dark.remaining() == 0, "every hatchling's fate is settled by sunrise")
	_check(dark.reached >= 30 and dark.reached <= 50,
			"with the lights off, most siblings reach the sea (%d/60)" % dark.reached)
	var predators: int = dark.lost_by.get(Hatchling.Cause.CRAB, 0) + dark.lost_by.get(Hatchling.Cause.BIRD, 0)
	_check(predators >= 2 and predators <= 15, "crabs and gulls take some (%d/60)" % predators)
	var to_fish: int = dark.lost_by.get(Hatchling.Cause.FISH, 0)
	var entered: int = dark.reached + to_fish
	_check(to_fish >= 1 and to_fish <= entered * 0.15,
			"fish take a few of those that swim out (%d of %d)" % [to_fish, entered])
	var lit := _run_clutch(beach, sea, true)
	_check(lit.reached >= 6 and lit.reached <= 22,
			"with the lights on, most are drawn away or lost (%d/60 reached the sea)" % lit.reached)
	_check(lit.lost_by.get(Hatchling.Cause.LIGHTS, 0) > lit.reached, "the lights are the biggest killer")
	var counted := 0
	for cause: Hatchling.Cause in lit.lost_by:
		counted += lit.lost_by[cause]
	_check(lit.reached + lit.lost == 60 and counted == lit.lost, "every sibling is counted once")
	dark.free()
	lit.free()
	_lights.lights_on = true


## Protector mode's beach: holes filled, castles and ruts gone, no litter.
func _test_protected_beach(sea: Sea) -> void:
	var tidy := Beach.new()
	tidy.flat = true
	tidy.clean = true
	root.add_child(tidy)
	var pit: Array = Beach.PITS[0]
	_check(tidy.pits().is_empty() and not tidy.in_hole(Vector2(pit[0], pit[1])), "on a flat beach the holes are filled in")
	var x0 := 2.0
	var rut := Vector2(x0, Beach.track_z(x0) + Beach.TRACK_GAUGE * 0.5)
	# How far the rut's middle lies below the sand either side of it.
	var dip := func(b: Beach) -> float:
		return (b.height_at(rut.x, rut.y + 0.3) + b.height_at(rut.x, rut.y - 0.3)) * 0.5 - b.height_at(rut.x, rut.y)
	_check(dip.call(_beach) > Beach.RUT_DEPTH * 0.6 and absf(dip.call(tidy)) < Beach.RUT_DEPTH * 0.15,
			"on a flat beach there are no tyre ruts (%.3f m, %.3f m before)" % [dip.call(tidy), dip.call(_beach)])
	var kinds := {}
	for o in tidy.obstacles:
		kinds[o.kind] = true
	_check(not kinds.has("castle") and not kinds.has("line") and not kinds.has("net") and not kinds.has("bottle"),
			"a tidy beach has no sand castles, litter or fishing line")
	_check(kinds.has("rock") and kinds.has("log") and kinds.has("wrack"), "rocks, driftwood and seaweed stay")
	var line: Array = Beach.TANGLES[0]
	_check(tidy.tangle_at(Vector2(line[0], line[1])) == 0.0, "nothing tangles a hatchling on a clean beach")
	tidy.free()


## A torch or phone light pulls hatchlings it shines on, like the lights on land.
func _test_beams() -> void:
	var was_on := _lights.lights_on
	_lights.lights_on = false
	var beam := ShoreLights.Beam.new()
	beam.pos = Vector2(4.0, -10.0)
	beam.height = 1.1
	beam.dir = Vector2(-1.0, 0.0)
	beam.power = 1.0
	beam.on = true
	_lights.beams.append(beam)
	var lit := _lights.sense(Vector2(1.0, -10.0))  # 3 m along the beam
	_check(lit.z > 0.6 and lit.x > 0.5, "a torch shining on a hatchling pulls it towards the torch (%.2f)" % lit.z)
	var behind := _lights.sense(Vector2(7.0, -10.0))  # 3 m behind it
	_check(behind.z < 0.25, "a torch pointed away hardly draws a hatchling behind it (%.2f)" % behind.z)
	beam.on = false
	_check(_lights.sense(Vector2(1.0, -10.0)).z == 0.0, "a torch switched off draws nothing")
	_lights.beams.erase(beam)
	_lights.lights_on = was_on


## Visitors: people walking down in the dark step on hatchlings in their way;
## careful ones stay off the hatchlings' way with their lights off.
func _test_visitors(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var results := {}
	for careful: bool in [false, true]:
		var visitors := Visitors.new()
		visitors.beach = beach
		visitors.lights = _lights
		visitors.careful = careful
		root.add_child(visitors)
		# Resting hatchlings in a line where the first pair's left-hand person
		# puts their feet down (their left foot, beside their walking line).
		var data: Dictionary = Visitors.GROUPS[0]
		var route: Array = data["careful_come" if careful else "come"]
		var a: Vector2 = route[0]
		var b: Vector2 = route[1]
		var heading := Hatchling.heading_towards(b - a)
		var right := Vector2(cos(heading), -sin(heading))
		var resting: Array[Hatchling] = []
		for k in 40:
			var p := a + (b - a).normalized() * (3.0 + k * 0.1) - right * (Visitors.SIDE_GAP + Visitors.FOOT_GAP)
			var h := _fresh(beach, sea, p, heading)
			resting.append(h)
		var dt := 1.0 / 30.0
		var torch := false
		var t := 0.0
		while t < (data["at"] as float) + 15.0:
			visitors.advance(dt, resting)
			torch = torch or visitors.torch_near(a.lerp(b, 0.4), 3.0)
			t += dt
		var trampled := resting.filter(func(h: Hatchling) -> bool: return h.cause == Hatchling.Cause.TRAMPLED)
		var beams_on := _lights.beams.any(func(x: ShoreLights.Beam) -> bool: return x.on)
		results[careful] = [trampled.size(), torch, beams_on, visitors.people_spots().size()]
		_lights.beams.clear()
		visitors.free()
	_check(results[false][0] >= 3, "someone walking in the dark steps on hatchlings in their way (%d of 40)" % results[false][0])
	_check(results[false][1] and results[false][2], "they walk with their torches on")
	_check(results[false][3] == 2, "the pair is on the beach")
	_check(results[true][0] == 0, "careful visitors step on none")
	_check(not results[true][1] and not results[true][2], "careful visitors keep their lights off")
	# A hatchling trampled stays a moment, then is gone.
	var visitors := Visitors.new()
	visitors.beach = beach
	visitors.lights = _lights
	root.add_child(visitors)
	var h := _fresh(beach, sea, Vector2(0.0, -10.0), 0.0)
	h.take(Hatchling.Cause.TRAMPLED)
	_check(h.cause == Hatchling.Cause.TRAMPLED and not h.is_crawling(), "a trampled hatchling is lost")
	_lights.beams.clear()
	visitors.free()
	_lights.lights_on = true


## Difficulty only changes the player's hatchling and the length of the night.
func _test_difficulty(beach: Beach, sea: Sea) -> void:
	_lights.lights_on = false
	var left := {}
	for level: int in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		var h := _fresh(beach, sea, Vector2(0.0, -6.0), 0.0)
		Difficulty.apply_to(h, level)
		h.light_bias = 0.0
		_drive(h, 4.0, true, func(_x: Hatchling) -> bool: return false)
		left[level] = h.stamina
	_check(left[Difficulty.Level.EASY] > left[Difficulty.Level.NORMAL] and left[Difficulty.Level.NORMAL] > left[Difficulty.Level.HARD],
			"sprinting tires an easy hatchling least and a hard one most (%.2f, %.2f, %.2f)" % [
				left[Difficulty.Level.EASY], left[Difficulty.Level.NORMAL], left[Difficulty.Level.HARD]])
	var normal := _fresh(beach, sea, Vector2(0.0, -6.0), 0.0)
	Difficulty.apply_to(normal, Difficulty.Level.NORMAL)
	_check(normal.stamina_cost == 1.0 and normal.light_bias == 1.0 and normal.chase_factor == 1.0,
			"normal difficulty changes nothing")
	var night := Night.new()
	root.add_child(night)
	night.length_scale = Difficulty.NIGHT[Difficulty.Level.EASY]
	night.time = Night.SUNRISE + 1.0
	_check(not night.has_risen(), "on easy the night lasts longer")
	_check(Difficulty.NIGHT[Difficulty.Level.HARD] == 1.0, "on hard the night is as long as usual, so the siblings fare the same")
	night.free()
	_lights.lights_on = true


## The protector's night replays the first night's beach and clutch.
func _test_night_plan() -> void:
	var saved := Settings.first_night
	var saved_difficulty := Settings.difficulty
	Settings.first_night = {"seed": 1234, "difficulty": Difficulty.Level.HARD, "total": 100, "reached": 12}
	Settings.difficulty = Difficulty.Level.EASY
	NightPlan.protect(true, false, true, false)
	_check(NightPlan.seed_value == 1234 and NightPlan.difficulty == Difficulty.Level.HARD,
			"protecting the beach replays the first night's clutch at its difficulty")
	_check(NightPlan.is_protected() and NightPlan.lights_off and NightPlan.clean and not NightPlan.flat,
			"only the chosen protections are in place")
	NightPlan.new_beach()
	_check(NightPlan.seed_value == -1 and not NightPlan.is_protected() and NightPlan.difficulty == Difficulty.Level.EASY,
			"a new night is a new beach at the chosen difficulty, unprotected")
	Settings.first_night = saved
	Settings.difficulty = saved_difficulty
