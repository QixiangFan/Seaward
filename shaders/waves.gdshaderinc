// The swell and chop of the sea surface. sea.gd sets these uniforms every frame
// and works out the same surface on the CPU (Sea.swell_at, Sea.chop_at), so a
// floating hatchling rides exactly the waves that are drawn: change both together.

uniform float wave_time = 0.0;
uniform float wave_phase = 0.0;    // 0-1 through the current cycle
uniform float water_level = 0.0;   // swash level over the beach (m)
uniform float break_phase = 0.3;
uniform float break_z = -33.0;
uniform float shore_z = -26.0;
uniform float wave_period = 8.0;

// Each swell is in sight for APPROACH seconds before it breaks, rolling in at
// SWELL_SPEED and growing as it comes; once broken it collapses over COLLAPSE
// of a cycle.
const float APPROACH = 6.0;
const float SWELL_SPEED = 6.0;
const float SWELL_HEIGHT = 0.45;
const float COLLAPSE = 0.07;

// Where the swell breaks: a little further out in some places along the beach.
float break_line(float x) {
	return break_z + sin(x * 0.07) * 1.5 + sin(x * 0.19 + 1.3) * 0.5;
}

// Seconds until the next swell breaks.
float until_break() {
	return fract(break_phase - wave_phase) * wave_period;
}

float swell(vec2 xz) {
	float line = break_line(xz.x);
	float since = wave_phase - break_phase;
	float centre;
	float amp;
	if (since >= 0.0 && since < COLLAPSE) {
		float u = since / COLLAPSE;
		centre = line + 2.0 * u;
		amp = SWELL_HEIGHT * (1.0 - u);
	} else {
		float until = until_break();
		if (until > APPROACH) {
			return 0.0;
		}
		centre = line - SWELL_SPEED * until;
		amp = SWELL_HEIGHT * pow(1.0 - until / APPROACH, 1.5);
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
