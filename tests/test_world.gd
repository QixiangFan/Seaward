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
	_test_traces(beach, sea)
	_test_tangles(beach, sea)
	_test_crabs(beach, sea)
	_test_birds(beach, sea)
	_test_sunrise(beach, sea)
	_test_single_runs(beach, sea)
	_test_hazard_runs(beach, sea)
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
	night.time = Night.SUNRISE - 0.05
	clutch.advance(0.1)
	var causes := clutch.hatchlings.map(func(h: Hatchling) -> Hatchling.Cause: return h.cause)
	_check(causes == [Hatchling.Cause.TRAPPED, Hatchling.Cause.TANGLED, Hatchling.Cause.SUN],
			"at sunrise those still on the beach are lost: in a hole, in fishing line, in the open (%s)" % [causes])
	_check(clutch.remaining() == 0 and clutch.lost_by.get(Hatchling.Cause.SUN, 0) == 1,
			"the clutch counts each cause")
	clutch.free()
	night.free()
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
		var pilot := TurtleControllers.Autopilot.new(h, beach, crabs, birds)
		var one: Array[Hatchling] = [h]
		var dt := 1.0 / 60.0
		var elapsed := 0.0
		while (h.is_active() or h.state == Hatchling.State.BURIED) and elapsed < 300.0:
			sea.time += dt
			night.advance(dt)
			h.heat = night.heat()
			if h.is_crawling():
				pilot.update(dt)
			h.step(dt)
			crabs.advance(dt, one)
			birds.advance(dt, one)
			elapsed += dt
		_check(h.state == Hatchling.State.IN_SEA, "the smart autopilot gets past holes, crabs and gulls from %s (ended %s, %s, at %s after %.0f s)" % [
				case[0], Hatchling.State.keys()[h.state], Hatchling.Cause.keys()[h.cause], h.pos, elapsed])
		crabs.free()
		birds.free()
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
