shader_type spatial;
// River surface: like water.gdshader, but it flows along UV.y and its edges are at UV.x = -1 and 1.
render_mode specular_schlick_ggx, cull_disabled;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;


void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 a = texture(detail, vec2(UV.x * 0.22, UV.y * 0.05 - TIME * 0.05)).rg - 0.5;
	vec2 b = texture(detail, vec2(UV.x * 0.35 + 0.3, UV.y * 0.09 - TIME * 0.085)).rg - 0.5;
	float far = 1.0 - smoothstep(20.0, 110.0, length(VERTEX)) * 0.7;
	vec3 n = normalize(vec3((a.x + b.x) * 0.16 * far, 1.0, (a.y + b.y) * 0.16 * far));
	float ripple = texture(detail, vec2(UV.x * 0.3, UV.y * 0.07 - TIME * 0.06)).b;
	float d = abs(UV.x) + (ripple - 0.5) * 0.5;
	float shallow = smoothstep(0.25, 1.0, d);
	float foam = max(smoothstep(0.86, 1.05, d), smoothstep(0.66, 0.8, ripple) * 0.6);
	ALBEDO = mix(mix(vec3(0.015, 0.075, 0.08), vec3(0.12, 0.17, 0.13), shallow), vec3(0.5, 0.52, 0.48), foam * 0.55);
	ROUGHNESS = mix(0.03, 0.5, foam);
	SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
