shader_type spatial;
#include "res://shaders/twin/web.gdshaderinc"
// Trees from 700 m on: one rough ball each.
varying flat vec3 tint;
varying vec3 wp;
void vertex() { tint = INSTANCE_CUSTOM.rgb; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
void fragment() {
	float n = h(floor(wp * 1.1));
	ALBEDO = vec3(0.112, 0.195, 0.040) * tint * (0.6 + 0.7 * n) * (0.45 + 0.55 * clamp(COLOR.r, 0.0, 1.0)); ROUGHNESS = 0.95; SPECULAR = 0.1;
	BACKLIGHT = vec3(0.025, 0.035, 0.008);
	WEB_LIGHT(1.0, vec3(0.0));
}
