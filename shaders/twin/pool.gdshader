shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// Light on the ground at night, laid over it: round below a street lamp, or the beam in front of a vehicle (beam = 1).
#include "res://shaders/twin/night.gdshaderinc"
uniform float beam = 0.0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (beam < 0.5) VERTEX.y += clamp(distance(wp, CAMERA_POSITION_WORLD) * 0.0018, 0.0, 2.6);
	if (twin_night < 0.03) VERTEX = vec3(0.0);
}
void fragment() {
	float i;
	if (beam > 0.5) { float d = clamp(1.0 - UV.y, 0.0, 1.0),       // edge smoothing also asks a little past the edge
			 x = abs(UV.x - 0.5) * 2.0; i = smoothstep(1.0, 0.15, x / (0.30 + 0.70 * d)) * smoothstep(0.0, 0.10, d) * pow(1.0 - d, 1.5) * 1.1; }
	else { float r = length(UV - 0.5) * 28.0, q = 42.0 / (42.0 + r * r); i = max(q * sqrt(q) - 0.075, 0.0); }
	ALBEDO = vec3(1.0, 0.92, 0.78) * i * (beam > 0.5 ? 0.13 : 0.074) * twin_night * (0.55 + 0.5 * texture(detail, wp.xz * 0.35).r + 0.5 * texture(detail, wp.xz * 1.3).r - 0.12 * texture(detail, wp.xz * 0.10).b);
}
