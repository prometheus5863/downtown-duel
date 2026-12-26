shader_type spatial;
// Lake surface. Opaque on purpose: opaque surfaces are what screen-space and ray-traced reflections can use.
render_mode specular_schlick_ggx;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 radius = vec2(34.0);
varying vec3 wp;
varying vec2 local;

void vertex() {
	local = VERTEX.xz / radius;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 a = texture(detail, wp.xz * 0.045 + TIME * vec2(0.011, 0.006)).rg - 0.5;
	vec2 b = texture(detail, wp.zx * 0.083 - TIME * vec2(0.008, 0.013)).rg - 0.5;
	float far = 1.0 - smoothstep(20.0, 110.0, length(VERTEX)) * 0.7;
	vec3 n = normalize(vec3((a.x + b.x) * 0.16 * far, 1.0, (a.y + b.y) * 0.16 * far));
	float ripple = texture(detail, wp.xz * 0.05 + TIME * 0.01).b;
	float d = length(local) + (ripple - 0.5) * 0.05;
	float shallow = smoothstep(0.72, 1.0, d);
	float foam = smoothstep(0.955, 0.985, d + sin(TIME * 0.7 + ripple * 9.0) * 0.008);
	ALBEDO = mix(mix(vec3(0.006, 0.035, 0.045), vec3(0.09, 0.14, 0.095), shallow), vec3(0.5, 0.52, 0.48), foam * 0.55);
	ROUGHNESS = mix(0.03, 0.5, foam);
	SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
