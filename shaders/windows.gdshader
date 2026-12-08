shader_type spatial;
// Hotel walls with rows of windows, some lit. Windows are laid out in world space
// on each vertical face, so a plain box needs no UVs or textures.

uniform vec3 wall_color : source_color = vec3(0.09, 0.09, 0.1);
uniform vec3 window_color : source_color = vec3(1.0, 0.78, 0.48);
uniform float lit_fraction = 0.6;
uniform float brightness = 1.3;
uniform float lit = 1.0;  // 0 switches every light off
uniform vec2 spacing = vec2(2.6, 3.0);

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 facade = abs(world_normal.z) > 0.5 ? world_pos.xy : world_pos.zy;
	vec2 grid = facade / spacing;
	vec2 cell = floor(grid);
	vec2 local = fract(grid);
	float pane = step(0.22, local.x) * step(local.x, 0.78) * step(0.3, local.y) * step(local.y, 0.75);
	pane *= step(abs(world_normal.y), 0.5);
	float on = step(1.0 - lit_fraction, hash(cell + floor(world_normal.xz * 3.0)));
	float warmth = 0.65 + 0.35 * hash(cell * 1.7 + 3.1);
	ALBEDO = mix(wall_color, vec3(0.03), pane);
	ROUGHNESS = 0.8;
	EMISSION = window_color * pane * on * warmth * brightness * lit;
}
