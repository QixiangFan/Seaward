shader_type spatial;
// The underside of the sea surface, lit by the sun above: a bright sheet with
// slow, wandering lines of light where the ripples focus it. Far away the
// ripples blur out and the sheet fades into the water, as fog would, but into
// the colour of the sky behind it so its edge cannot be seen.

render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/deep_sky.gdshaderinc"

uniform vec3 bright : source_color = vec3(0.55, 0.85, 0.93);
uniform vec3 dim : source_color = vec3(0.2, 0.52, 0.66);

float ripples(vec2 p, float t) {
	// Bend the space a little so the lines wander instead of tiling.
	vec2 q = p + 0.45 * vec2(sin(p.y * 0.7 + t * 0.4), sin(p.x * 0.6 - t * 0.35));
	float a = sin(q.x * 1.5 + t * 0.7) * sin(q.y * 1.2 - t * 0.5);
	float b = sin((q.x + q.y) * 0.9 - t * 0.6) * sin((q.x - q.y) * 1.1 + t * 0.4);
	return abs(a + 0.7 * b);
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(VERTEX);
	float lines = 1.0 - smoothstep(0.0, 0.3, ripples(world.xz, TIME));
	// Ripples blur out into an even sheen with distance.
	lines = mix(lines, 0.35, smoothstep(6.0, 40.0, dist));
	vec3 sheet = mix(dim, bright, 0.3 + 0.55 * lines);
	vec3 view = normalize(world - CAMERA_POSITION_WORLD);
	ALBEDO = mix(sheet, deep_sky(view), smoothstep(12.0, 70.0, dist));
}
