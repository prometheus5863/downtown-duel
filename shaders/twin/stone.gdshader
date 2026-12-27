shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/twin/web.gdshaderinc"
// Stones lying on the ground (verge.gd). Instance colour = tone. They sink into the ground at the edge of their ring.
uniform float reach = 92.0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying flat vec3 c;
varying vec3 at;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	VERTEX *= 1.0 - smoothstep(reach * 0.75, reach, distance(o, CAMERA_POSITION_WORLD));
	float t = fract(o.x * 3.71 + o.z * 5.13), k = fract(o.x * 1.37 + o.z * 2.91);
	c = k > 0.88 ? vec3(0.40, 0.30, 0.245) : (k < 0.10 ? vec3(0.34, 0.375, 0.36) : mix(vec3(0.27, 0.265, 0.26), vec3(0.60, 0.575, 0.525), t));
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float n = texture(detail, at.xz * 1.1 + at.y * 0.9).r, up = (inverse(VIEW_MATRIX) * vec4(NORMAL, 0.0)).y;
	ALBEDO = c * (0.68 + 0.6 * n) * mix(0.62, 1.0, smoothstep(-0.5, 0.5, up)); ROUGHNESS = 0.88; SPECULAR = 0.25;
	WEB_LIGHT(1.0, vec3(0.0));
}
