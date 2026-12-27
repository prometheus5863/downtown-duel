shader_type spatial;
#include "res://shaders/twin/web.gdshaderinc"
// The board under a real shop name; lit after dark.
#include "res://shaders/twin/night.gdshaderinc"
instance uniform vec3 paint : source_color = vec3(0.6);
void fragment() { ALBEDO = LIN(paint); ROUGHNESS = 0.6; SPECULAR = 0.3; EMISSION = LIN(paint) * twin_night * 0.5; WEB_LIGHT(1.0, vec3(0.0)); }
