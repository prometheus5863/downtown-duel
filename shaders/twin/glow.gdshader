shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// A lamp seen from anywhere: a small star that never gets smaller than a few pixels.
#include "res://shaders/twin/night.gdshaderinc"
varying float dim;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz, to = CAMERA_POSITION_WORLD - o; float d = length(to), s = max(0.5, d * 0.0030);
	dim = twin_night * mix(1.0, 0.35, smoothstep(200.0, 3000.0, d));
	VERTEX = (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s * step(0.03, twin_night) + to / max(d, 0.01) * min(0.4, d * 0.1);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0; ALBEDO = vec3(1.0, 0.90, 0.72) * (exp(-r * r * 7.0) * 0.55 + smoothstep(0.30, 0.05, r) * 1.6) * step(r, 1.0) * dim;
}
