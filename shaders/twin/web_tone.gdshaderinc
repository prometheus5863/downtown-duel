// Light to picture for the browser version: the same as the tone curve and the colour settings of the Windows program (light.gd: AgX, contrast 1.5,
// exposure 0.97, saturation 1.12, contrast 1.06), fitted to 1,152 measured colours, 1.3 of 255 off on average.
// The Compatibility renderer takes every ALBEDO for a colour of the screen (sRGB) and hands paints and photographs over as such too: web_lin()
// makes light of them, and what web_tone() gives is for the screen. Its own way there and back eats the darkest tones, the last line puts them back.
vec3 web_lin(vec3 c) { return c * (c * (c * 0.305306 + 0.682171) + 0.012523); }
vec3 web_tone(vec3 c) {
	c = pow(max(mat3(vec3(0.7171, 0.0841, 0.0553), vec3(0.2374, 0.8126, 0.1054), vec3(0.0455, 0.1033, 0.8393)) * c, vec3(0.000001)), vec3(0.9762));
	c = 1.061 * pow(c / (c + 0.2027), vec3(1.0762)) - 0.0343;
	c = clamp(mat3(vec3(1.4641, -0.1663, -0.1349), vec3(-0.3660, 1.2322, -0.1655), vec3(-0.0981, -0.0660, 1.3004)) * c, 0.0, 1.0);
	return c + 0.027 * exp(-9.0 * c);
}
