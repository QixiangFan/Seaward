shader_type spatial;
// A shaft of sunlight through the water: a tall quad, brightest at the top and
// at its middle, swaying slowly. Drawn additively.

render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.55, 0.85, 0.9);
uniform float strength = 0.25;
uniform float seed = 0.0;

void fragment() {
	float across = sin(UV.x * PI);
	float down = 1.0 - UV.y;
	float flicker = 0.75 + 0.25 * sin(TIME * 0.7 + seed * 5.0 + UV.y * 3.0);
	ALBEDO = color;
	ALPHA = across * across * down * down * strength * flicker;
}
