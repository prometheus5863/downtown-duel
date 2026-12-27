shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/twin/web.gdshaderinc"
// Concrete: flat roofs, slabs, steps, boundary walls. Rain marks, cracks and dust from the noise picture; vertex colour = paint (roofs: from
// the satellite picture), its alpha 0 = corrugated sheet.
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	bool flat_ = abs(wn.y) > 0.7;
	vec2 p = flat_ ? wp.xz : vec2(dot(wp.xz, vec2(wn.z, -wn.x)), wp.y);
	vec4 a = texture(detail, p * 0.31), b = texture(detail, p * 0.037 + 0.2), f = texture(detail, p * 1.4);
	vec3 c = COLOR.rgb * (flat_ ? 0.82 : 0.92) * (0.84 + 0.18 * a.r + 0.14 * f.r); float rough = 0.93, metal = 0.0;
	if (COLOR.a < 0.5) {
		float r = 0.5 + 0.5 * sin(p.x * 78.0); r = mix(r, 0.5, clamp(fwidth(p.x) * 14.0, 0.0, 1.0)); c *= 0.62 + 0.55 * r; c = mix(c, vec3(0.27, 0.13, 0.07) * (0.6 + 0.8 * a.r), smoothstep(0.56, 0.78, b.g * 0.6 + a.g * 0.4) * 0.75); rough = 0.55; metal = 0.25;
	} else if (flat_) {
		c *= 1.0 - 0.17 * smoothstep(0.30, 0.80, texture(detail, p * 0.09).g) - 0.10 * smoothstep(0.45, 0.62, a.g * 0.5 + b.g * 0.5) - 0.14 * b.g; c = mix(c, c * vec3(1.06, 0.98, 0.86), a.g); c *= 1.0 - 0.4 * texture(detail, p * 0.07).b;
	} else { c *= 1.0 - 0.32 * smoothstep(0.42, 0.80, texture(detail, vec2(p.x * 0.35, p.y * 0.05)).g); c *= 1.0 - 0.3 * texture(detail, p * 0.2).b; }
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = 0.2; METALLIC = metal;
	WEB_LIGHT(1.0, vec3(0.0));
}
