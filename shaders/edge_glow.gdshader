shader_type canvas_item;
// Warm glow along the screen edge on the side artificial light is pulling from.
render_mode blend_add;

uniform vec2 dir = vec2(1.0, 0.0);  // screen direction of the pull (y down)
uniform float strength = 0.0;
uniform float aspect = 1.7778;
uniform vec3 color : source_color = vec3(1.0, 0.55, 0.22);

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float along = max(dot(normalize(p + vec2(1e-5)), normalize(dir)), 0.0);
	float edge = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	float glow = strength * pow(along, 2.5) * smoothstep(0.45, 1.0, edge);
	COLOR = vec4(color, glow * 0.55);
}
