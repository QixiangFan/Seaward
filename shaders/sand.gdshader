shader_type spatial;
// Sand: dry and pale up the beach, darker where the sea reaches, and glossy for a
// moment after each wave drains away. The wave uniforms are set by sea.gd.

render_mode specular_schlick_ggx;

uniform float cycle_high = -1.0;  // highest the current wave has run up (m)
uniform float drain = 1.0;        // 0 just after the wave, 1 when the sand has drained
uniform float runup_top = 0.18;   // highest any wave reaches (m)

uniform vec3 dry_color : source_color = vec3(0.55, 0.47, 0.35);
uniform vec3 damp_color : source_color = vec3(0.38, 0.33, 0.26);
uniform vec3 wet_color : source_color = vec3(0.24, 0.21, 0.17);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float y = world_pos.y;
	float damp = 1.0 - smoothstep(runup_top - 0.01, runup_top + 0.07, y);
	float fresh = (1.0 - smoothstep(cycle_high - 0.012, cycle_high + 0.004, y)) * (1.0 - drain);
	vec3 base = mix(dry_color, damp_color, damp);
	base = mix(base, wet_color, fresh);
	ALBEDO = base * COLOR.rgb;
	ROUGHNESS = mix(0.95, 0.2, fresh);
	SPECULAR = mix(0.2, 0.7, fresh);

	// Wind ripples on the dry sand, as a normal tweak only.
	vec2 q = world_pos.xz;
	float warp = sin(q.y * 1.7 + q.x * 0.4) * 1.6;
	float phase = q.x * 2.2 + q.y * 8.5 + warp;
	vec2 slope = -cos(phase) * vec2(2.2, 8.5) * 0.006 * (1.0 - damp);
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(slope.x, 0.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
}
