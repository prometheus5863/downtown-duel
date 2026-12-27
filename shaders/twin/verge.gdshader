shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/twin/web.gdshaderinc"
// Grass, crops, weeds. COLOR = blade colour, UV.y = height share. They shrink into the ground at the edge of their ring.
uniform float reach = 92.0;
uniform vec4 open_box[4];                                    // buildings you can walk into: nothing grows in there
varying vec3 c;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float k = 1.0 - smoothstep(reach * 0.62, reach, distance(o, CAMERA_POSITION_WORLD));
	float t = TIME * 1.6 + o.x * 0.21 + o.z * 0.17, up = UV.y * UV.y;
	VERTEX.xz += (vec2(sin(t), cos(t * 0.83)) * 0.05 + vec2(sin(TIME * 5.0 + o.x * 3.0 + VERTEX.x * 9.0)) * 0.012) * up;
	for (int i = 0; i < 4; i++) if (all(greaterThan(o.xz, open_box[i].xy)) && all(lessThan(o.xz, open_box[i].zw))) k = 0.0;
	VERTEX *= k;
	c = COLOR.rgb * INSTANCE_CUSTOM.rgb * vec3(0.72, 0.80, 0.78) * mix(0.45, 1.05, UV.y);
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75));
}
void fragment() {
	ALBEDO = c; ROUGHNESS = 0.8; SPECULAR = 0.15; BACKLIGHT = c * 0.7;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	WEB_LIGHT(1.0, BACKLIGHT);
}
