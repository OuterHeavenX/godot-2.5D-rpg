shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Still, dark fen water: slow ripples from two drifting copies of a
// detail normal map, a glint of sky, and drifts of green scum that
// gather in patches and hide the mud below. At a low angle the open
// water takes on the sky (the haze colour at the horizon), and moonlight
// catches the ripple crests in small bright glints that bloom.

uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 deep : source_color = vec4(0.06, 0.11, 0.10, 1.0);
uniform vec4 scum : source_color = vec4(0.22, 0.27, 0.13, 1.0);
uniform float alpha = 0.8;
uniform float scum_amount = 0.35;
/// How strongly open water mirrors the sky and glints.
uniform float sheen = 1.0;
global uniform vec4 haze_color;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 a = p / 9.0 + vec2(TIME * 0.012, TIME * 0.007);
	vec2 b = p / 5.3 - vec2(TIME * 0.009, -TIME * 0.013);
	vec3 n = normalize(texture(ripple, a).rgb * 2.0 - 1.0 + texture(ripple, b).rgb * 2.0 - 1.0);
	float s = vnoise(p / 7.0) * 0.6 + vnoise(p / 2.3) * 0.3 + vnoise(p * 1.7) * 0.1;
	float patch = smoothstep(1.0 - scum_amount, 1.0 - scum_amount + 0.12, s);
	ALBEDO = mix(deep.rgb, scum.rgb * (0.8 + vnoise(p * 3.0) * 0.4), patch);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(0.6, 0.15, patch);
	ROUGHNESS = mix(0.06, 0.8, patch);
	METALLIC = mix(0.35, 0.0, patch);
	SPECULAR = 0.6;
	ALPHA = mix(alpha, 0.97, patch);
	// Sky at grazing angles, faded where the scum lies.
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 4.0) * (1.0 - patch);
	vec3 sky = haze_color.rgb * 1.6 + vec3(0.03, 0.04, 0.07);
	// Glints: the brightest crests of the two ripple layers, twinkling as
	// they cross.
	float crest = texture(ripple, a * 3.1).r * texture(ripple, b * 2.7 + vec2(0.37, 0.11)).g;
	float glint = smoothstep(0.52, 0.62, crest) * (1.0 - patch) * (0.35 + rim * 2.0);
	EMISSION = (sky * rim * 0.9 + vec3(0.75, 0.82, 1.0) * glint * 1.4) * sheen;
}
