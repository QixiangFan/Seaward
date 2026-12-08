extends SceneTree
## Generates the game's procedural sounds and saves them as resources:
##   audio/surf_loop.res    one wave cycle of surf, looping in step with the Sea
##   audio/sand_scrape.res  a flipper stroke in dry sand
## All sound is made here from filtered noise, so there are no third-party files.
##
## Run after changing the wave timing in scripts/world/sea.gd:
##   godot --headless --path . -s tools/synth_audio.gd

const RATE := 22050


func _initialize() -> void:
	_save(_surf(), "res://audio/surf_loop.res")
	_save(_scrape(), "res://audio/sand_scrape.res")
	quit()


func _save(wav: AudioStreamWAV, path: String) -> void:
	var err := ResourceSaver.save(wav, path)
	print("%s: %s (%.1f s)" % [path, error_string(err), wav.get_length()])


## One-pole low-pass coefficient for a cutoff frequency.
static func _alpha(cutoff: float) -> float:
	return 1.0 - exp(-TAU * cutoff / RATE)


## Rises over [param attack] after [param start], then dies away (phase units).
static func _envelope(p: float, start: float, attack: float, decay: float) -> float:
	if p < start:
		return 0.0
	if p < start + attack:
		return smoothstep(0.0, 1.0, (p - start) / attack)
	return exp(-3.0 * (p - start - attack) / decay)


static func _bell(p: float, start: float, end: float) -> float:
	if p <= start or p >= end:
		return 0.0
	return sin(PI * (p - start) / (end - start))


func _surf() -> AudioStreamWAV:
	var count := int(Sea.PERIOD * RATE)
	var fade := int(0.3 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var samples := PackedFloat32Array()
	samples.resize(count + fade)
	var low := 0.0
	var mid_lp := 0.0
	var rumble := 0.0
	var fizz := 0.0
	var a_low := _alpha(500.0)
	var a_mid := _alpha(2200.0)
	var a_rumble := _alpha(140.0)
	for i in count + fade:
		var p := fposmod(float(i) / RATE, Sea.PERIOD) / Sea.PERIOD
		var w := rng.randf() * 2.0 - 1.0
		low += a_low * (w - low)
		mid_lp += a_mid * (w - mid_lp)
		rumble += a_rumble * (w - rumble)
		var mid := mid_lp - low
		var hiss := w - mid_lp
		if rng.randf() < 0.02:
			fizz = rng.randf()  # bubbles popping as the water drains
		fizz *= 0.995
		var crash := _envelope(p, Sea.BREAK_PHASE - 0.01, 0.03, 0.2)
		var rush := _envelope(p, Sea.BREAK_PHASE + 0.02, 0.08, 0.18)
		var drain := _bell(p, Sea.RUNUP_END - 0.02, Sea.BACKWASH_END)
		var s := rumble * 1.8 * (0.8 + 0.2 * sin(TAU * p))  # distant surf, always there
		s += crash * (low * 2.6 + mid * 1.2)
		s += rush * mid * 0.9
		s += drain * hiss * (0.25 + fizz * 0.6)
		samples[i] = s
	# Cross-fade the extra tail into the head so the loop has no seam.
	for i in fade:
		var t := float(i) / fade
		samples[i] = samples[i] * t + samples[count + i] * (1.0 - t)
	samples.resize(count)
	return _to_wav(samples, true)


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


func _to_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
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
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
