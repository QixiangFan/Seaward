shader_type spatial;
// The sea. One swell crest per wave cycle rolls in, steepens and breaks; the
// broken wave then runs up the beach as a rise of water_level. Depth over the sand
// comes from the beach heightmap, which drives colour, foam and transparency.
// Every wave uniform is set by sea.gd each frame. The mesh sits at the origin, so
// object space is world space.

render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

#include "res://shaders/waves.gdshaderinc"

uniform sampler2D heightmap : filter_linear, repeat_disable;
uniform vec2 hm_origin;
uniform float hm_cell = 0.3;
uniform vec2 hm_dims = vec2(1.0);
uniform vec2 hm_range = vec2(-1.5, 0.5);

uniform vec3 deep_color : source_color = vec3(0.012, 0.045, 0.085);
uniform vec3 shallow_color : source_color = vec3(0.06, 0.16, 0.2);
uniform vec3 foam_color : source_color = vec3(0.82, 0.88, 0.94);

// Predatory fish just under the surface (set by predator_fish.gd). Pose: x, z,
// heading, length (0 = none). Look: how visible (0-1), speed (0-1), tail beat
// (0-1), unused. At night a fish shows as a dark shape traced by the faint glow
// of plankton it disturbs; the faster it swims, the brighter its wake.
uniform vec4 fish_pose[4];
uniform vec4 fish_look[4];
uniform vec3 glow_color : source_color = vec3(0.35, 0.95, 0.85);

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

// How much of a fish covers q (x) and how much its wake glows there (y).
vec2 fish_marks(vec2 q) {
	vec2 marks = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		vec4 f = fish_pose[i];
		vec4 look = fish_look[i];
		if (f.w <= 0.0 || look.x <= 0.0) {
			continue;
		}
		vec2 d = q - f.xy;
		if (dot(d, d) > 1.6 * f.w * f.w) {
			continue;
		}
		vec2 ahead = vec2(-sin(f.z), -cos(f.z));
		vec2 side = vec2(-ahead.y, ahead.x);
		float u = dot(d, ahead) / f.w;  // -0.5 at the tail, 0.5 at the snout
		float v = dot(d, side) / f.w;
		// The body flexes, the tail most.
		v -= sin(look.z * 6.2832 - u * 4.0) * 0.05 * smoothstep(0.3, -0.5, u);
		float body = length(vec2((u - 0.04) / 0.44, v / 0.12));
		float covered = 1.0 - smoothstep(0.8, 1.0, body);
		float t = clamp((-0.32 - u) / 0.2, 0.0, 1.0);
		float tail_half = mix(0.02, 0.11, t);
		covered = max(covered, step(u, -0.3) * step(-0.54, u)
				* (1.0 - smoothstep(tail_half * 0.6, tail_half, abs(v))));
		float rim = covered * smoothstep(0.55, 0.95, body) + 0.25 * covered;
		// A V of glowing water spreads behind the head as it swims.
		float spread = (0.3 - u) * 0.28;
		float wake = step(u, 0.3) * smoothstep(-1.2, -0.2, u)
				* (1.0 - smoothstep(0.0, 0.035, abs(abs(v) - spread)));
		marks.x = max(marks.x, covered * look.x);
		marks.y = max(marks.y, (rim * 0.5 + wake * (0.3 + look.y)) * look.x);
	}
	return marks;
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
	// The broken wave: a band of white water rushing in from the break line to
	// the beach, leaving fading lace behind it.
	float since = wave_phase - break_phase;
	float line = break_line(q.x);
	float front = mix(line, shore_z + 3.0, clamp(since / 0.15, 0.0, 1.0));
	float behind = front - q.y;
	float band = smoothstep(-0.4, 0.2, behind) * (1.0 - smoothstep(1.0, 4.5, behind));
	float lace_left = 0.4 * smoothstep(-0.2, 0.5, behind) * (1.0 - smoothstep(0.1, 0.45, since));
	float bore = step(0.0, since) * step(line - 1.0, q.y) * max(band * (1.0 - smoothstep(0.12, 0.3, since)), lace_left);
	// The crest whitens as it steepens, in the last moments before it breaks.
	float whitecap = smoothstep(0.2, 0.36, crest) * (1.0 - smoothstep(0.3, 1.6, until_break()))
			* step(since, 0.0) + smoothstep(0.15, 0.3, crest) * step(0.0, since);
	float foam = clamp(edge * 0.9 + (bore * 0.85 + whitecap) * smoothstep(0.35, 0.65, lace), 0.0, 1.0);
	foam = max(foam, smoothstep(0.62, 0.8, lace) * (1.0 - smoothstep(0.0, 0.12, depth)) * 0.7);

	vec2 fish = fish_marks(q);
	col *= 1.0 - 0.7 * fish.x;
	ALBEDO = mix(col, foam_color, foam);
	EMISSION = glow_color * fish.y * 0.35 * (1.0 - foam);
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
	ALPHA = clamp(max(max(alpha, smoothstep(0.3, 1.2, depth)), fish.x * 0.9), 0.0, 1.0);
}
