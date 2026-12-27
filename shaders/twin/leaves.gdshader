shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley;
#include "res://shaders/twin/web.gdshaderinc"
// Crowns: leaf cluster cards. COLOR.r = shade inside the crown, COLOR.g = how much it sways, COLOR.b = bark (1) or leaf (0). Instance colour = tint.
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying flat vec3 tint;
varying vec3 base;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	base = VERTEX;
	tint = INSTANCE_CUSTOM.rgb;
	float t = TIME * 1.3 + o.x * 0.11 + o.z * 0.07;
	VERTEX.xz += vec2(sin(t) + 0.4 * sin(t * 2.7 + VERTEX.y * 9.0), cos(t * 0.8)) * 0.010 * COLOR.g * COLOR.g;
	VERTEX.y += sin(TIME * 4.0 + VERTEX.x * 40.0 + o.x) * 0.0016 * COLOR.g;
}
void fragment() {
	if (COLOR.b > 0.5) {
		float n = texture(detail, vec2(UV.x * 2.0, UV.y * 0.7)).r;
		ALBEDO = mix(vec3(0.15, 0.115, 0.08), vec3(0.33, 0.28, 0.22), n) * COLOR.r; ROUGHNESS = 0.95; SPECULAR = 0.15;
	} else {
		vec4 c = texture(leaves, UV); c.rgb = LIN(c.rgb);
		ALPHA = clamp((c.a - 0.5) / max(fwidth(c.a), 0.0001) + 0.5, 0.0, 1.0) * step(0.12, c.a);
		ALPHA_SCISSOR_THRESHOLD = 0.4;
		vec3 l = mix(vec3(dot(c.rgb, vec3(0.30, 0.55, 0.15))), c.rgb, 0.80) * tint;                         // winter leaves, dusty
		ALBEDO = l * COLOR.r; ROUGHNESS = 0.72; SPECULAR = 0.22;
		BACKLIGHT = l * vec3(0.95, 1.0, 0.40) * 0.75;
		if (!FRONT_FACING) NORMAL = -NORMAL;                       // both sides use the round normal of the crown
#ifdef WEB
		ROUGHNESS = 1.0; SPECULAR = 0.0;                           // no sky in the leaves at the rim of the crown
#endif
	}
	WEB_LIGHT(0.55 + 0.45 * COLOR.r, BACKLIGHT);
}
