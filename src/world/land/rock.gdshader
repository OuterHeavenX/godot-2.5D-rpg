shader_type spatial;
render_mode cull_back;
// Triplanar detail for anything that is not flat ground: cliffs, boulders,
// mounds and trunks. The map is projected along the three world axes and
// blended by the surface normal, so no mesh needs UVs; its normal map
// bends the lighting the same way.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.37, 0.36, 0.39, 1.0);
uniform vec4 tint2 : source_color = vec4(0.30, 0.29, 0.31, 1.0);
uniform float tile = 3.0;
uniform float contrast = 1.0;
uniform float normal_depth = 1.0;
uniform float rough = 0.9;
// Darkens toward the bottom, as if the ground's grime crept up.
uniform float foot = 0.0;

varying vec3 world;
varying vec3 wnormal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// From MODEL_MATRIX, which carries a MultiMesh copy's own scale (the
	// normal matrix does not, on this renderer). Rotation times scale:
	// dividing by each axis' squared length is the inverse transpose.
	mat3 m = mat3(MODEL_MATRIX);
	vec3 s2 = vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
	wnormal = normalize(m * (NORMAL / s2));
}

void fragment() {
	vec3 w = pow(abs(normalize(wnormal)), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = world / tile;
	float dx = texture(detail, p.zy).r;
	float dy = texture(detail, p.xz).r;
	float dz = texture(detail, p.xy).r;
	float d = dx * w.x + dy * w.y + dz * w.z;
	float tone = texture(detail, p.xz * 0.21 + p.y * 0.13).r;
	vec3 base = mix(tint.rgb, tint2.rgb, smoothstep(0.35, 0.65, tone));
	base *= mix(1.0, smoothstep(-0.2, 1.2, world.y), foot);
	ALBEDO = base * max(0.0, 1.0 + (d - 0.5) * 2.0 * contrast);
	// Whiteout-style blend of the three tangent normals, in world space.
	vec3 n = normalize(wnormal);
	vec2 nx = (texture(detail_normal, p.zy).rg * 2.0 - 1.0) * normal_depth;
	vec2 ny = (texture(detail_normal, p.xz).rg * 2.0 - 1.0) * normal_depth;
	vec2 nz = (texture(detail_normal, p.xy).rg * 2.0 - 1.0) * normal_depth;
	vec3 bent = n;
	bent += w.x * vec3(0.0, nx.y, nx.x) * sign(n.x);
	bent += w.y * vec3(ny.x, 0.0, ny.y) * sign(n.y);
	bent += w.z * vec3(nz.x, nz.y, 0.0) * sign(n.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bent), 0.0)).xyz);
	ROUGHNESS = rough;
}
