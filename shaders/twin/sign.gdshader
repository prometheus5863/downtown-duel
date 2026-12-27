shader_type spatial;
#include "res://shaders/twin/web.gdshaderinc"
// Painted shop boards; many have a tube light behind or above them after dark.
#include "res://shaders/twin/night.gdshaderinc"
uniform sampler2D boards : source_color, filter_linear_mipmap_anisotropic;
void fragment() { vec3 c = LIN(texture(boards, UV).rgb) * 0.85; ALBEDO = c; ROUGHNESS = 0.6; SPECULAR = 0.3; EMISSION = c * twin_night * 0.55; WEB_LIGHT(1.0, vec3(0.0)); }
