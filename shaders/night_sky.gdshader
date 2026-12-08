shader_type sky;
// Night sky: dark zenith, a brighter horizon over the sea (towards -Z) than over
// the land, the moon (follows the first DirectionalLight3D) and a field of stars.
// The brighter seaward horizon is what real hatchlings steer by.

uniform vec3 zenith_color : source_color = vec3(0.008, 0.012, 0.04);
uniform vec3 sea_horizon_color : source_color = vec3(0.15, 0.18, 0.3);
uniform vec3 land_horizon_color : source_color = vec3(0.035, 0.04, 0.07);
uniform vec3 moon_color : source_color = vec3(1.0, 0.97, 0.9);
uniform float moon_radius = 0.03;  // radians
uniform float star_density = 180.0;
uniform float star_size = 0.32;
uniform float star_brightness = 1.6;
// Orange glow of the town's lights over the dunes (set by shore_lights.gd); it
// also drowns out the stars above it.
uniform vec3 town_dir = vec3(0.7, 0.0, 0.7);
uniform float town_glow = 0.0;
uniform vec3 town_color : source_color = vec3(0.42, 0.24, 0.1);

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	float seaward = smoothstep(-0.3, 0.9, -d.z);
	vec3 horizon = mix(land_horizon_color, sea_horizon_color, seaward);
	vec3 col = mix(horizon, zenith_color, pow(up, 0.4));
	vec2 flat_dir = normalize(d.xz + vec2(1e-5));
	float town = town_glow * pow(max(dot(flat_dir, normalize(town_dir.xz)), 0.0), 3.0) * exp(-up * 5.0);
	col += town_color * town;

	float moon_glow = 0.0;
	if (LIGHT0_ENABLED) {
		float angle = acos(clamp(dot(d, LIGHT0_DIRECTION), -1.0, 1.0));
		float disk = 1.0 - smoothstep(moon_radius * 0.9, moon_radius, angle);
		moon_glow = exp(-angle * 7.0);
		float shade = 1.0 - 0.15 * smoothstep(0.0, moon_radius, angle);
		col += moon_color * (disk * 2.2 * shade + moon_glow * 0.22 + exp(-angle * 2.2) * 0.05);
	}

	if (d.y > 0.0) {
		vec3 p = d * star_density;
		vec3 cell = floor(p);
		vec3 r = hash33(cell);
		float exists = step(0.86, hash13(cell + 17.0));
		float dist = length(p - (cell + 0.25 + 0.5 * r));
		float star = exists * (1.0 - smoothstep(0.0, star_size * mix(0.6, 1.2, r.x), dist));
		vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.92, 0.8), r.y);
		float fade = smoothstep(0.02, 0.25, d.y) * (1.0 - moon_glow * 0.9) * (1.0 - clamp(town * 1.5, 0.0, 0.9));
		col += tint * star * star_brightness * mix(0.35, 1.0, r.z) * fade;
	}
	COLOR = col;
}
