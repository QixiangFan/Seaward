shader_type spatial;
// The sea. One swell crest per wave cycle rolls in, steepens and breaks; the
// broken wave then runs up the beach as a rise of water_level. Depth over the sand
// comes from the beach heightmap, which drives colour, foam and transparency.
// Every wave uniform is set by sea.gd each frame. The mesh sits at the origin, so
// object space is world space.

render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform float wave_time = 0.0;
uniform float wave_phase = 0.0;    // 0-1 through the current cycle
uniform float water_level = 0.0;   // swash level over the beach (m)
uniform float break_phase = 0.3;
uniform float break_z = -33.0;
uniform float shore_z = -26.0;

uniform sampler2D heightmap : filter_linear, repeat_disable;
uniform vec2 hm_origin;
uniform float hm_cell = 0.3;
uniform vec2 hm_dims = vec2(1.0);
uniform vec2 hm_range = vec2(-1.5, 0.5);

uniform vec3 deep_color : source_color = vec3(0.012, 0.045, 0.085);
uniform vec3 shallow_color : source_color = vec3(0.06, 0.16, 0.2);
uniform vec3 foam_color : source_color = vec3(0.82, 0.88, 0.94);

varying vec3 world_pos;
varying float crest;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float sand_height(vec2 xz) {
	vec2 uv = ((xz - hm_origin) / hm_cell + 0.5) / hm_dims;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return -5.0;
	}
	return mix(hm_range.x, hm_range.y, texture(heightmap, uv).r);
}

float swell(vec2 xz) {
	float bend = sin(xz.x * 0.07) * 1.5 + sin(xz.x * 0.19 + 1.3) * 0.5;
	float centre;
	float amp;
	if (wave_phase < break_phase) {
		float u = wave_phase / break_phase;
		centre = break_z + bend - 45.0 * (1.0 - u);
		amp = mix(0.1, 0.45, u * u);
	} else {
		float u = clamp((wave_phase - break_phase) / 0.07, 0.0, 1.0);
		centre = break_z + bend + 2.0 * u;
		amp = 0.45 * (1.0 - u);
	}
	float d = xz.y - centre;
	float width = d > 0.0 ? 1.4 : 5.0;  // steep face towards the shore
	float h = amp * exp(-d * d / (width * width));
	return h * (1.0 - smoothstep(break_z + 2.0, shore_z - 2.0, xz.y));
}

float chop(vec2 xz) {
	return 0.012 * sin(xz.x * 1.1 + wave_time * 1.6) * sin(xz.y * 0.9 - wave_time * 1.2)
			+ 0.008 * sin(xz.x * 2.3 - xz.y * 1.7 + wave_time * 2.1);
}

float surface(vec2 xz) {
	return water_level + swell(xz) + chop(xz);
}

void vertex() {
	vec2 xz = VERTEX.xz;
	float h = surface(xz);
	float e = 0.15;
	float hx = surface(xz + vec2(e, 0.0));
	float hz = surface(xz + vec2(0.0, e));
	VERTEX.y = h;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
	world_pos = vec3(xz.x, h, xz.y);
	crest = swell(xz);
}

void fragment() {
	float depth = world_pos.y - sand_height(world_pos.xz);
	vec3 col = mix(shallow_color, deep_color, smoothstep(0.05, 0.9, depth));

	vec2 q = world_pos.xz;
	float lace = value_noise(q * 3.0 + vec2(0.0, wave_time * 0.3)) * 0.6
			+ value_noise(q * 9.0 - vec2(wave_time * 0.2)) * 0.4;
	float edge = 1.0 - smoothstep(0.0, 0.03, depth);
	float after_break = step(break_phase, wave_phase)
			* (1.0 - smoothstep(break_phase, break_phase + 0.28, wave_phase));
	float bore = after_break * smoothstep(break_z - 1.0, break_z + 1.5, q.y);
	float whitecap = smoothstep(0.25, 0.4, crest)
			* smoothstep(break_phase - 0.08, break_phase, wave_phase);
	float foam = clamp(edge * 0.9 + (bore * 0.85 + whitecap) * smoothstep(0.35, 0.65, lace), 0.0, 1.0);
	foam = max(foam, smoothstep(0.62, 0.8, lace) * (1.0 - smoothstep(0.0, 0.12, depth)) * 0.7);

	ALBEDO = mix(col, foam_color, foam);
	ROUGHNESS = mix(0.12, 0.7, foam);
	SPECULAR = 0.6;
	METALLIC = 0.0;

	// Fine ripples that break the moonlight into glitter.
	vec2 slope = vec2(
			sin(q.x * 6.0 + q.y * 2.0 + wave_time * 2.3) + sin(q.x * 13.0 - q.y * 7.0 - wave_time * 3.1) * 0.5,
			sin(q.y * 5.0 - q.x * 3.0 + wave_time * 1.9) + sin(q.y * 11.0 + q.x * 9.0 + wave_time * 2.7) * 0.5);
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(slope.x, 0.0, slope.y) * 0.13 * (1.0 - foam));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float alpha = mix(smoothstep(0.0, 0.15, depth) * 0.85, 1.0, foam);
	ALPHA = clamp(max(alpha, smoothstep(0.3, 1.2, depth)), 0.0, 1.0);
}
