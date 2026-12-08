extends SceneTree
## Checks the world maths without opening a window:
##   godot --headless --path . -s tests/test_world.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0


var _beach: Beach
var _sea: Sea


func _initialize() -> void:
	_beach = Beach.new()
	root.add_child(_beach)  # builds the terrain in _ready
	_sea = Sea.new()
	_sea.beach = _beach
	root.add_child(_sea)


## The checks run on the first frame, once every node is ready.
func _process(_delta: float) -> bool:
	var beach := _beach
	var sea := _sea
	_test_profile()
	_test_terrain(beach)
	_test_heightmap(beach)
	_test_swash()
	_test_obstacles(beach)
	_test_autopilot_run(beach, sea)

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
	for x in [-Beach.PLAY_X, 0.0, Beach.PLAY_X]:
		_check(beach.height_at(x, Sea.SHORE_Z - 3.0) < Sea.BASE_LEVEL,
				"the sand is under water seaward of the shore at x=%.1f" % x)
	# The ground has no seams: tiny steps never jump.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst := 0.0
	for k in 2000:
		var x := rng.randf_range(-Beach.PLAY_X, Beach.PLAY_X)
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
		var pushed := beach.resolve(centre + Vector2(0.01, 0.0), Turtle.RADIUS)
		inside_any = inside_any or pushed.distance_to(centre) < rock[2] + Turtle.RADIUS - 1e-4
	_check(not inside_any, "rocks push hatchlings out")
	var log_centre := Vector2(Beach.LOGS[0][0], Beach.LOGS[0][1])
	var pushed_log := beach.resolve(log_centre, Turtle.RADIUS)
	_check(pushed_log.distance_to(log_centre) >= Beach.LOGS[0][4] + Turtle.RADIUS - 1e-4, "driftwood blocks hatchlings")
	var edge := beach.resolve(Vector2(50.0, 20.0), Turtle.RADIUS)
	_check(absf(edge.x) <= Beach.PLAY_X and edge.y <= Beach.PLAY_Z_MAX, "hatchlings stay on the playable strip")
	var slowed := false
	var x := -Beach.PLAY_X
	while x < Beach.PLAY_X and not slowed:
		slowed = beach.slow_factor(Vector2(x, beach.wrack_z(x))) < 1.0
		x += 0.05
	_check(slowed, "the wrack line slows hatchlings down")


## Runs the autopilot from the nest until it reaches the sea, as the game would.
func _test_autopilot_run(beach: Beach, sea: Sea) -> void:
	var turtle := Turtle.new()
	var model := TurtleModel.new()
	model.name = "Model"
	turtle.add_child(model)
	root.add_child(turtle)
	turtle.setup(beach, sea, Beach.NEST, 0.0)
	turtle.emerge()
	var pilot := TurtleControllers.Autopilot.new(turtle, beach)
	var dt := 1.0 / 60.0
	var elapsed := 0.0
	var arrived := [false]
	turtle.reached_sea.connect(func() -> void: arrived[0] = true)
	while not arrived[0] and elapsed < 300.0:
		sea.time += dt
		if turtle.is_crawling():
			pilot.update(dt)
		turtle._physics_process(dt)
		elapsed += dt
	_check(arrived[0], "the autopilot reaches the sea (after %.0f s)" % elapsed)
	_check(turtle.crawl_time > 60.0 and turtle.crawl_time < 180.0,
			"the crawl lasts one to three minutes (%.0f s)" % turtle.crawl_time)
	_check(turtle.rests >= 1, "a hatchling sprinting all the way has to rest (%d rests)" % turtle.rests)
	_check(absf(turtle.pos.x) < Beach.PLAY_X, "the autopilot stays on the beach")
