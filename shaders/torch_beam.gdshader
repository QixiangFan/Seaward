shader_type spatial;
// The beam of a torch or phone light in the night air: an open cone that adds a
// faint glow, brightest at the lens and along its middle, fading with distance.
// The cone is a CylinderMesh 4 m long whose narrow top is at the lens.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.95, 0.86);
uniform float strength = 0.08;

varying float along;

void vertex() {
	along = clamp((2.0 - VERTEX.y) / 4.0, 0.0, 1.0);
}

void fragment() {
	// Seen side on, the edge of the cone is thin air; its middle is the beam.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fade = (1.0 - along) * (1.0 - along);
	ALBEDO = color * strength * facing * facing * fade;
}
