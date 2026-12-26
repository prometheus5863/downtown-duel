shader_type spatial;
render_mode cull_disabled;
// Concrete: flat roofs, slabs, steps, boundary walls. Rain marks and dust from the noise picture; vertex colour = paint.
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	bool flat_ = abs(wn.y) > 0.7;
	vec2 p = flat_ ? wp.xz : vec2(dot(wp.xz, vec2(wn.z, -wn.x)), wp.y);
	vec4 a = texture(detail, p * 0.31), b = texture(detail, p * 0.037 + 0.2);
	vec3 c = COLOR.rgb * (0.80 + 0.32 * a.r);
	if (flat_) { c *= 1.0 - 0.26 * smoothstep(0.30, 0.80, texture(detail, p * 0.011).r) - 0.12 * b.r; c = mix(c, c * vec3(1.08, 0.98, 0.84), b.g); c *= 1.0 - 0.3 * smoothstep(0.93, 0.98, texture(detail, p * 0.09).b); }
	else c *= 1.0 - 0.25 * smoothstep(0.45, 0.8, texture(detail, vec2(p.x * 0.12, p.y * 0.05)).g);
	ALBEDO = c; ROUGHNESS = 0.93; SPECULAR = 0.2;
}
