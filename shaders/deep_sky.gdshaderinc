// Open water seen from below the surface in the morning: bright towards the
// surface and the sun, fading to deep blue below. Shared by the sky of the deep
// sea and the underside of its surface, which fades into it with distance so
// the two meet without a seam.

const vec3 DEEP_TOP = vec3(0.22, 0.58, 0.72);
const vec3 DEEP_MID = vec3(0.03, 0.22, 0.38);
const vec3 DEEP_LOW = vec3(0.005, 0.04, 0.1);
const vec3 DEEP_SUN = vec3(0.25, 0.95, -0.2);

vec3 deep_sky(vec3 dir) {
	float y = dir.y;
	vec3 col = mix(DEEP_LOW, DEEP_MID, smoothstep(-0.7, 0.05, y));
	col = mix(col, DEEP_TOP, smoothstep(0.05, 0.75, y));
	// The sun through the surface: a soft bright patch overhead.
	float sun = max(dot(dir, normalize(DEEP_SUN)), 0.0);
	return col + vec3(0.5, 0.75, 0.8) * pow(sun, 12.0) * 0.6;
}
