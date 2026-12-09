extends SceneTree
## Generates the game's synthesised sounds and saves them as resources:
##   audio/sand_scrape.res   a flipper stroke in dry sand
##   audio/crab_scuttle.res  a ghost crab's legs racing over the sand
##   audio/bubbles.res       a hatchling diving under
##   audio/chime_card.res    a fact card appearing
##   audio/chime_sea.res     the player's hatchling reaching the sea
##   audio/lost_tone.res     the player's hatchling being lost
##   audio/click.res         a button
##   audio/footstep.res      a shoe on dry sand
##   audio/shutter.res       a phone's camera
## They are made here from noise and sine waves, so there are no third-party
## files. The recorded sounds are cut by tools/prepare_sounds.py instead.
##
##   godot --headless --path . -s tools/synth_audio.gd

const RATE := 22050
const CHIME_RATE := 44100


func _initialize() -> void:
	_save(_scrape(), "res://audio/sand_scrape.res")
	_save(_scuttle(), "res://audio/crab_scuttle.res")
	_save(_bubbles(), "res://audio/bubbles.res")
	_save(_chime([659.26, 987.77], 0.14, 1.4, 0.5), "res://audio/chime_card.res")
	_save(_chime([587.33, 739.99, 880.0, 1174.66], 0.16, 1.8, 0.6), "res://audio/chime_sea.res")
	_save(_chime([440.0, 329.63], 0.32, 1.6, 0.0), "res://audio/lost_tone.res")
	_save(_click(), "res://audio/click.res")
	_save(_footstep(), "res://audio/footstep.res")
	_save(_shutter(), "res://audio/shutter.res")
	quit()


func _save(wav: AudioStreamWAV, path: String) -> void:
	var err := ResourceSaver.save(wav, path)
	print("%s: %s (%.1f s)" % [path, error_string(err), wav.get_length()])


## One-pole low-pass coefficient for a cutoff frequency.
static func _alpha(cutoff: float) -> float:
	return 1.0 - exp(-TAU * cutoff / RATE)


func _scrape() -> AudioStreamWAV:
	var count := int(0.16 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	var floor_lp := 0.0
	var a_top := _alpha(5000.0)
	var a_floor := _alpha(1200.0)
	for i in count:
		var t := float(i) / RATE
		var w := rng.randf() * 2.0 - 1.0
		lp += a_top * (w - lp)
		floor_lp += a_floor * (lp - floor_lp)
		var grain := 1.0 if rng.randf() < 0.3 else 0.4
		samples[i] = (lp - floor_lp) * grain * minf(1.0, t / 0.012) * exp(-t / 0.05)
	return _to_wav(samples, false)


## A shoe pressing into dry sand: a soft thud, then the grains crunching.
func _footstep() -> AudioStreamWAV:
	var count := int(0.26 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var samples := PackedFloat32Array()
	samples.resize(count)
	var thud := 0.0
	var crunch := 0.0
	var crunch_floor := 0.0
	for i in count:
		var t := float(i) / RATE
		var w := rng.randf() * 2.0 - 1.0
		thud += _alpha(220.0) * (w - thud)
		crunch += _alpha(3800.0) * (w - crunch)
		crunch_floor += _alpha(700.0) * (crunch - crunch_floor)
		var grain := 1.0 if rng.randf() < 0.25 else 0.35
		var heel := thud * 6.0 * minf(1.0, t / 0.006) * exp(-t / 0.035)
		var toe := (crunch - crunch_floor) * grain * smoothstep(0.02, 0.05, t) * exp(-maxf(0.0, t - 0.05) / 0.06)
		samples[i] = heel + toe * 0.8
	return _to_wav(samples, false)


## A phone camera's shutter: two short ticks.
func _shutter() -> AudioStreamWAV:
	var count := int(0.14 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp := 0.0
	var floor_lp := 0.0
	for i in count:
		var t := float(i) / RATE
		var w := rng.randf() * 2.0 - 1.0
		lp += _alpha(7000.0) * (w - lp)
		floor_lp += _alpha(2500.0) * (lp - floor_lp)
		var tick := exp(-t / 0.004) + 0.7 * exp(-maxf(0.0, t - 0.07) / 0.005) * float(t >= 0.07)
		samples[i] = (lp - floor_lp) * tick
	return _to_wav(samples, false)


## A ghost crab's eight legs ticking over the sand, fast and uneven, for about
## a second.
func _scuttle() -> AudioStreamWAV:
	var count := int(1.0 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var samples := PackedFloat32Array()
	samples.resize(count)
	var hp := 0.0
	var tick := 0.0
	var next := 0
	for i in count:
		var t := float(i) / RATE
		if i >= next:
			tick = rng.randf_range(0.5, 1.0)
			next = i + int(RATE * rng.randf_range(0.012, 0.045))
		var w := rng.randf() * 2.0 - 1.0
		hp += _alpha(2500.0) * (w - hp)
		var click := (w - hp) * tick
		tick *= 0.9
		var sand := (w - hp) * 0.06
		samples[i] = (click + sand) * minf(1.0, t / 0.05) * minf(1.0, (1.0 - t) / 0.2)
	return _to_wav(samples, false)


## Air escaping as a hatchling ducks under: a dozen small rising bloops.
func _bubbles() -> AudioStreamWAV:
	var count := int(0.8 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var samples := PackedFloat32Array()
	samples.resize(count)
	for k in 14:
		var start := int(RATE * rng.randf_range(0.0, 0.5) * (0.4 + 0.6 * float(k) / 14.0))
		var f0 := rng.randf_range(350.0, 900.0)
		var length := int(RATE * rng.randf_range(0.03, 0.07))
		var amp := rng.randf_range(0.3, 1.0)
		var phase := 0.0
		for j in length:
			var i := start + j
			if i >= count:
				break
			var t := float(j) / RATE
			phase += TAU * f0 * (1.0 + 2.5 * t / (float(length) / RATE)) / RATE
			samples[i] += sin(phase) * amp * exp(-t / 0.018) * minf(1.0, t / 0.002)
	return _to_wav(samples, false)


## Soft bells: [param notes] (Hz) struck [param step] seconds apart, ringing for
## about [param ring] seconds. [param shimmer] adds a faint octave above.
func _chime(notes: Array, step: float, ring: float, shimmer: float) -> AudioStreamWAV:
	var count := int((step * notes.size() + ring) * CHIME_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for k in notes.size():
		var f: float = notes[k]
		var start := int(k * step * CHIME_RATE)
		for i in range(start, count):
			var t := float(i - start) / CHIME_RATE
			var env := minf(1.0, t / 0.006) * exp(-t / (ring * 0.35))
			var tone := sin(TAU * f * t) + 0.25 * sin(TAU * f * 2.0 * t) * exp(-t / 0.25) \
					+ shimmer * 0.12 * sin(TAU * f * 4.0 * t) * exp(-t / 0.15)
			samples[i] += tone * env * (1.0 - 0.15 * k)
	return _to_wav(samples, false, CHIME_RATE)


## A short, soft tick.
func _click() -> AudioStreamWAV:
	var count := int(0.04 * CHIME_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / CHIME_RATE
		samples[i] = sin(TAU * 1800.0 * t) * exp(-t / 0.006) + 0.5 * sin(TAU * 900.0 * t) * exp(-t / 0.01)
	return _to_wav(samples, false, CHIME_RATE)


func _to_wav(samples: PackedFloat32Array, loop: bool, rate := RATE) -> AudioStreamWAV:
	var peak := 0.0
	for s in samples:
		peak = maxf(peak, absf(s))
	var gain := 0.9 / maxf(peak, 1e-6)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
