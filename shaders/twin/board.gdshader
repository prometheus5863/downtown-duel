shader_type spatial;
// The board under a real shop name; lit after dark.
#include "res://shaders/twin/night.gdshaderinc"
instance uniform vec3 paint : source_color = vec3(0.6);
void fragment() { ALBEDO = paint; ROUGHNESS = 0.6; SPECULAR = 0.3; EMISSION = paint * twin_night * 0.5; }
