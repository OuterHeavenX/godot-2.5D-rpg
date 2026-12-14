shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
// Far mountains. Drawn with their own haze instead of the scene fog: the
// fog that hides the near forest would swallow them whole, so here the
// feet melt into it (haze_color follows the live fog, see weather.gd)
// while the peaks stay as pale silhouettes against the night.

global uniform vec4 haze_color;
uniform vec4 rock : source_color = vec4(0.16, 0.17, 0.2, 1.0);
uniform vec4 peak : source_color = vec4(0.30, 0.32, 0.38, 1.0);
uniform float snow = 0.0;
uniform float density = 0.007;

varying vec3 world;
varying float height01;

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
	height01 = UV.y;
}

void fragment() {
	vec2 q = vec2(world.x + world.z, world.y);
	// Gullies and ledges: streaks running down the slope, broken by bands.
	float gully = vnoise(vec2(q.x * 0.35, q.y * 0.06)) * 0.6 + vnoise(q * 0.9) * 0.4;
	float ledge = vnoise(vec2(q.x * 0.05, q.y * 0.5));
	vec3 col = mix(rock.rgb, peak.rgb, smoothstep(0.1, 1.0, height01));
	col *= 0.7 + gully * 0.45 + ledge * 0.15;
	// Snow on the heights where the slope holds it.
	float s = snow * smoothstep(0.55, 0.8, height01 + (gully - 0.5) * 0.35);
	col = mix(col, vec3(0.62, 0.66, 0.74), s);
	// Moonlight catching the crests.
	col += peak.rgb * 0.35 * smoothstep(0.82, 1.0, height01) * (0.6 + gully * 0.6);
	float dist = length(world - CAMERA_POSITION_WORLD);
	float f = 1.0 - exp(-dist * density);
	// The foot sinks into the low mist.
	f = max(f, smoothstep(0.42, 0.0, height01));
	ALBEDO = mix(col, haze_color.rgb, clamp(f, 0.0, 1.0));
}
