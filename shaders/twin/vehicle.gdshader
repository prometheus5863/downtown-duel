shader_type spatial;
#include "res://shaders/twin/web.gdshaderinc"
// Vehicles and street things. Vertex colour alpha says what it is: 1 matt, .9 body paint (instance colour), .8 rubber, .6 bare metal, .4 glass, .2 lamp.
instance uniform vec3 paint : source_color = vec3(0.6);
instance uniform float lamps = 0.0;
#include "res://shaders/twin/night.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying vec3 op;
void vertex() { op = VERTEX; }
void fragment() {
	float k = COLOR.a, n = texture(detail, op.zy * 0.6 + op.x).r, dust = smoothstep(0.9, 0.2, op.y) * (0.35 + 0.4 * n);
	vec3 c = COLOR.rgb; ROUGHNESS = 0.85; SPECULAR = 0.3;
	if (k > 0.85 && k < 0.95) { c = LIN(paint) * COLOR.rgb; ROUGHNESS = mix(0.22, 0.8, dust); CLEARCOAT = 0.6 * (1.0 - dust); CLEARCOAT_ROUGHNESS = 0.1; SPECULAR = 0.5; }
	else if (k > 0.55 && k < 0.7) { METALLIC = 0.8; ROUGHNESS = 0.35; }
	else if (k > 0.35 && k < 0.5) { ROUGHNESS = 0.05; SPECULAR = 0.7; dust *= 0.3; }
	else if (k < 0.3) { EMISSION = c * (0.10 + 5.0 * lamps * twin_night); ROUGHNESS = 0.2; }
	ALBEDO = mix(c, vec3(0.40, 0.34, 0.27), dust * 0.42);
	WEB_LIGHT(1.0, vec3(0.0));
}
