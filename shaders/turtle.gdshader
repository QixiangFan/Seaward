shader_type spatial;
// Hatchling: one mesh whose parts (tagged in UV2.x by turtle_model.gd) are posed
// here, so the player's turtle and a whole clutch drawn as one MultiMesh share the
// same animation. Part 0 is the shell, 1 the head, 2-5 the flippers (front left,
// front right, hind left, hind right).
//
// Pose: x = crawl stroke phase (0-1), y = effort (0-1),
//       z = mode (0 resting, 1 crawling, 2 swimming), w = swim beat phase (0-1).
// It comes from the `pose` uniform, or from INSTANCE_CUSTOM in a MultiMesh.

render_mode specular_schlick_ggx;

uniform vec3 pivots[6];
uniform vec4 pose = vec4(0.0, 0.0, 1.0, 0.0);
uniform bool per_instance = false;

mat3 rot_x(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

mat3 rot_y(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
}

mat3 rot_z(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

void vertex() {
	vec4 p = per_instance ? INSTANCE_CUSTOM : pose;
	float t = TAU * p.x;
	float effort = p.y;
	bool swimming = p.z > 1.5;
	bool resting = p.z < 0.5;
	float swim = TAU * p.w;
	int part = int(UV2.x + 0.5);

	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (part >= 1) {
		mat3 r;
		if (part == 1) {
			// The head droops while resting and lifts while crawling.
			r = rot_x(swimming ? 0.15 : mix(-0.35, 0.1, smoothstep(0.0, 1.0, effort)));
		} else {
			int k = part - 2;
			float side = (k == 0 || k == 2) ? -1.0 : 1.0;
			bool front = k < 2;
			if (swimming) {
				// Front flippers beat together like wings; hind ones steer.
				r = front
						? rot_y(side * (0.3 + sin(swim + 1.2) * 0.25)) * rot_z(side * sin(swim) * 0.7)
						: rot_y(-side * 0.4) * rot_z(side * 0.2);
			} else {
				// Diagonal pairs move together: front-left with hind-right.
				float offset = (k == 0 || k == 3) ? 0.0 : PI;
				float swing = sin(t + offset) * (front ? 0.55 : 0.35) * effort;
				float lift = max(0.0, cos(t + offset)) * 0.35 * effort;
				r = rot_y(side * swing * (front ? 1.0 : -1.0)) * rot_z(side * lift);
			}
		}
		vec3 pivot = pivots[part];
		v = pivot + r * (v - pivot);
		n = r * n;
	}
	mat3 body = swimming
			? rot_x(sin(swim) * 0.05)
			: rot_y(sin(t) * 0.05 * effort) * rot_z(sin(t) * 0.04 * effort);
	float breath = resting ? 1.0 + 0.025 * sin(TIME * 6.0) : 1.0;
	VERTEX = body * (v * vec3(1.0, breath, 1.0));
	NORMAL = body * n;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.65;
	SPECULAR = 0.35;
}
