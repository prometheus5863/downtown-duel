shader_type spatial;
#include "res://shaders/twin/web.gdshaderinc"
// Street lamps: grey steel; vertex alpha 0 = the underside that shines at night.
#include "res://shaders/twin/night.gdshaderinc"
void fragment() {
	ALBEDO = COLOR.rgb; METALLIC = 0.35; ROUGHNESS = 0.55;
	if (COLOR.a < 0.5) EMISSION = vec3(1.0, 0.93, 0.80) * (0.02 + 7.0 * twin_night);
	WEB_LIGHT(1.0, vec3(0.0));
}
