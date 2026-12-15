shader_type sky;
// The night over the valley: near-black overhead, a glow along the
// horizon in the colour of the haze, stars (thicker along a faint band of
// the galaxy), and a low moon with a wide soft glow. The moon is drawn
// where the scene's light comes from, but lower in the sky, so the low
// camera sees it; the light itself stays high enough for honest shadows.
// No TIME: the sky is drawn once and only redrawn when the haze changes.

global uniform vec4 haze_color;
uniform vec4 zenith : source_color = vec4(0.012, 0.016, 0.035, 1.0);
uniform float star_density = 0.0035;
/// Unit vector toward the moon (set from the light by Backdrop).
uniform vec3 moon_dir = vec3(0.3, 0.2, -0.93);
/// Normal of the galaxy's plane: the band runs where dot(d, n) ~ 0.
uniform vec3 band_normal = vec3(0.55, 0.35, 0.76);

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), u.x),
		mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), u.x),
		mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

float stars(vec3 d, float scale, float density) {
	vec3 cell = floor(d * scale);
	float h = hash3(cell);
	if (h >= density) {
		return 0.0;
	}
	vec3 centre = (cell + 0.5) / scale;
	float k = smoothstep(0.8 / scale, 0.0, length(d - normalize(centre)));
	return k * (0.35 + 0.65 * hash3(cell + 7.0));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, -1.0, 1.0);
	vec3 col = mix(haze_color.rgb * 1.15, zenith.rgb, smoothstep(-0.02, 0.45, up));
	float above = smoothstep(0.03, 0.25, up);
	// The galaxy: a faint dusty band, mottled, with stars crowded into it.
	float off = dot(d, normalize(band_normal));
	float band = exp(-off * off / 0.018);
	float dust = vnoise3(d * 9.0) * 0.6 + vnoise3(d * 23.0) * 0.4;
	col += vec3(0.10, 0.11, 0.17) * band * (0.35 + 0.65 * dust) * above * 0.55;
	float s = stars(d, 180.0, star_density) + stars(d, 320.0, star_density * 0.6 + band * 0.05) * 0.7;
	col += vec3(0.78, 0.83, 1.0) * s * above;
	// The moon: a soft wide glow, a tight halo, then the disc itself with
	// darker seas across its face.
	vec3 m = normalize(moon_dir);
	float a = max(dot(d, m), 0.0);
	col += vec3(0.16, 0.19, 0.28) * pow(a, 18.0) * 0.55;
	col += vec3(0.30, 0.34, 0.48) * pow(a, 260.0) * 0.45;
	float disc = smoothstep(0.99935, 0.99952, a);
	if (disc > 0.0) {
		vec3 tangent = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
		vec3 bitan = cross(tangent, m);
		vec2 uv = vec2(dot(d - m, tangent), dot(d - m, bitan)) / 0.031;
		float seas = vnoise3(vec3(uv * 3.0, 1.7)) * 0.6 + vnoise3(vec3(uv * 7.0, 4.1)) * 0.4;
		vec3 face = mix(vec3(0.98, 0.97, 0.9), vec3(0.55, 0.58, 0.64), smoothstep(0.4, 0.7, seas));
		col = mix(col, face, disc);
	}
	COLOR = col;
}
