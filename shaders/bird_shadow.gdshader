shader_type spatial;
// The shadow of a gull on the sand: soft, wings across and a short body along,
// darker and sharper the lower the bird flies (set by seabirds.gd).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float darkness = 0.4;
uniform float softness = 0.5;

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float edge = mix(0.85, 0.35, softness);
	float wings = 1.0 - smoothstep(edge, 1.0, length(q * vec2(1.0, 4.5)));
	float body = 1.0 - smoothstep(edge, 1.0, length(q * vec2(3.2, 1.3)));
	ALBEDO = vec3(0.0);
	ALPHA = max(wings, body) * darkness;
}
