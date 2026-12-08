shader_type spatial;
// Dune grass blades swaying in the night breeze. UV.y is 0 at the root, 1 at the tip.

render_mode cull_disabled;

uniform vec3 root_color : source_color = vec3(0.16, 0.2, 0.12);
uniform vec3 tip_color : source_color = vec3(0.55, 0.56, 0.42);

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = UV.y * UV.y;
	float sway = sin(TIME * 1.2 + world.x * 0.6 + world.z * 0.4) * 0.05
			+ sin(TIME * 2.7 + world.x * 2.1) * 0.012;
	VERTEX.x += sway * bend;
	VERTEX.z += sway * 0.4 * bend;
}

void fragment() {
	ALBEDO = mix(root_color, tip_color, UV.y) * COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
