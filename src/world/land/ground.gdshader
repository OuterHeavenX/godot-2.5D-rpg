shader_type spatial;
render_mode cull_back;
// Textured ground in world space, so any plane can use it and edges line
// up between pieces. Two scales of the same detail map hide the tiling;
// broad noise patches drift between two tints so no field reads as one
// flat colour. An optional ragged edge (along the plane's UV v) lets a
// road melt into the ground beside it.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.4, 0.38, 0.36, 1.0);
uniform vec4 tint2 : source_color = vec4(0.3, 0.28, 0.27, 1.0);
uniform float tile = 6.0;
uniform float contrast = 1.0;
uniform float macro = 18.0;
uniform float normal_depth = 1.0;
uniform float rough = 0.95;
uniform float ragged = 0.0;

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
	vec2 uv1 = p / tile;
	// The second scale is turned so its grid never lines up with the first.
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / (tile * 2.9) + vec2(0.37, 0.71);
	float d = mix(texture(detail, uv1).r, texture(detail, uv2).r, 0.4);
	float m = vnoise(p / macro) * 0.65 + vnoise(p / (macro * 0.37)) * 0.35;
	vec3 base = mix(tint.rgb, tint2.rgb, smoothstep(0.25, 0.75, m));
	ALBEDO = base * max(0.0, 1.0 + (d - 0.5) * 2.0 * contrast);
	NORMAL_MAP = texture(detail_normal, uv1).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = rough;
	if (ragged > 0.0) {
		float e = min(UV.y, 1.0 - UV.y);
		float n = vnoise(vec2(p.x * 1.3, p.y * 1.3)) * 0.7 + vnoise(p * 4.0) * 0.3;
		ALPHA = smoothstep(0.0, ragged * (0.3 + n), e);
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	}
}
