shader_type sky;
// The night over the valley: near-black overhead, a glow along the
// horizon in the colour of the haze, sparse stars, and a soft halo where
// the moon (the scene's directional light) hangs. No TIME: the sky is
// drawn once and only redrawn when the haze changes.

global uniform vec4 haze_color;
uniform vec4 zenith : source_color = vec4(0.012, 0.016, 0.035, 1.0);
uniform float star_density = 0.0035;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, -1.0, 1.0);
	vec3 col = mix(haze_color.rgb * 1.15, zenith.rgb, smoothstep(-0.02, 0.45, up));
	// Stars: one candidate per cell of a fine grid on the sphere.
	vec3 cell = floor(d * 180.0);
	float h = hash3(cell);
	if (h < star_density && up > 0.08) {
		vec3 centre = (cell + 0.5) / 180.0;
		float k = smoothstep(0.0045, 0.0, length(d - normalize(centre)));
		col += vec3(0.75, 0.8, 1.0) * k * hash3(cell + 7.0) * smoothstep(0.08, 0.3, up);
	}
	// Moon halo toward the light.
	if (LIGHT0_ENABLED) {
		vec3 m = -LIGHT0_DIRECTION;
		float a = max(dot(d, m), 0.0);
		col += vec3(0.20, 0.24, 0.34) * pow(a, 60.0) * 0.6 + vec3(0.6, 0.66, 0.8) * smoothstep(0.9993, 0.9997, a);
	}
	COLOR = col;
}
