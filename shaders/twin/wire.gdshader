shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "res://shaders/twin/web.gdshaderinc"
// Overhead cables: never thinner than a pixel, fading instead. NORMAL = sideways direction * side.
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; float d = distance(w, CAMERA_POSITION_WORLD), need = d * 0.00055, r = max(0.011, need);
	vec3 along = vec3(-NORMAL.z, 0.0, NORMAL.x), s = normalize(cross(along, w - CAMERA_POSITION_WORLD)) * sign(UV.x - 0.5);
	VERTEX += s * r; COLOR.a = clamp(0.011 / need, 0.12, 1.0) * (1.0 - smoothstep(350.0, 520.0, d));
}
void fragment() { ALBEDO = vec3(0.03); ROUGHNESS = 0.7; ALPHA = COLOR.a; WEB_LIGHT(1.0, vec3(0.0)); }
