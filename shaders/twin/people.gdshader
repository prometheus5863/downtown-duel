shader_type spatial;
render_mode cull_disabled;
// Clothes and skin of everyday people. UV2 = rest position (x, y), COLOR.r = rest z * 2.5 + 0.5, COLOR.b = piece (0 body, .4 kurta or kameez,
// .6 scarf or pallu, .8 saree or lungi). In the rest pose the arms point sideways, so the position alone says what a point belongs to.
uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float neck_y = 1.525;
instance uniform vec4 skin_c : source_color = vec4(0.9, 0.7, 0.55, 1.0);      // a: 1 shirt tucked in, .7 shirt worn out, 0 long cloth over it
instance uniform vec4 upper : source_color = vec4(0.5, 0.6, 0.75, 1.0);      // a = sleeve end (metres from the middle)
instance uniform vec4 lower : source_color = vec4(0.12, 0.14, 0.2, 1.0);       // a = trouser hem height
instance uniform vec4 trim : source_color = vec4(0.7, 0.5, 0.2, 1.0);          // a = pattern: 0 plain, .2 checks, .4 stripes, .6 prints, .8 border
instance uniform vec4 shoe : source_color = vec4(0.06, 0.05, 0.045, 0.085);     // a = shoe height
vec3 cloth(vec3 c, float k, vec2 p) {
	float fw = fwidth(p.x) + fwidth(p.y), soft = 1.0 - smoothstep(0.004, 0.02, fw);
	if (k > 0.15 && k < 0.3) { vec2 q = abs(fract(p / 0.055) - 0.5); float l = max(step(0.40, q.x), step(0.40, q.y)); c = mix(c, trim.rgb, 0.45 * l * soft + 0.15 * (1.0 - soft)); }
	else if (k > 0.35 && k < 0.5) c = mix(c, trim.rgb, 0.45 * step(0.80, fract(p.x / 0.030)) * soft + 0.09 * (1.0 - soft));
	else if (k > 0.55 && k < 0.7) { vec2 q = fract(p / 0.07 + vec2(0.0, 0.5 * floor(p.x / 0.07))) - 0.5; float d = length(q * vec2(1.0, 0.75)); c = mix(c, trim.rgb, (1.0 - smoothstep(0.16, 0.2, d)) * soft * 0.8 + 0.09 * (1.0 - soft)); c = mix(c, c * 0.5, (1.0 - smoothstep(0.05, 0.08, d)) * soft); }
	return c;
}
void fragment() {
	float x = abs(UV2.x), y = UV2.y, z = (COLOR.r - 0.5) * 0.4, piece = COLOR.b; bool front = z > 0.0;
	vec2 p = vec2(UV2.x + (front ? 0.0 : 0.31), y);
	float n = texture(detail, p * 2.3).r, fold = texture(detail, vec2(UV2.x * 1.4 + (front ? 0.5 : 0.0), y * 0.35)).g;
	vec3 c; float rough = 0.88, is_cloth = 1.0; vec3 over = trim.a > 0.7 ? lower.rgb : upper.rgb;
	if (piece > 0.55 && piece < 0.7) {                          // scarf, dupatta, pallu
		c = trim.a > 0.7 ? lower.rgb : trim.rgb; float edge = max(step(UV.x, 0.08), step(0.92, UV.x));
		c = mix(c, trim.a > 0.7 ? trim.rgb : c * 0.7, max(edge, trim.a > 0.7 ? step(0.93, UV.y) : 0.0));
	} else if (piece > 0.1) {
		bool low = piece > 0.7; c = cloth(low ? lower.rgb : upper.rgb, trim.a, vec2(UV.x * 1.1, y)); c = mix(c, trim.rgb, step(0.945, UV.y) * step(0.5, trim.a));
	} else {
		bool arm = x > 0.19 && y > 1.2, leg = y < 0.95;
		float neck = neck_y - 0.6 * z - (front ? 0.055 * smoothstep(0.034, 0.0, x) : 0.0), hem = skin_c.a > 0.85 ? 0.955 : 0.865;
		c = texture(skin_tex, UV).rgb; c = mix(vec3(dot(c, vec3(0.35, 0.5, 0.15))), c, 0.30) * mix(vec3(dot(skin_c.rgb, vec3(0.35, 0.5, 0.15))), skin_c.rgb, 0.82) * 2.25; rough = 0.55; is_cloth = 0.0;
		if (arm ? x < upper.a : (y > hem && (y < neck || x > 0.155))) {
			c = cloth(upper.rgb, trim.a, p); is_cloth = 1.0;
			if (arm && x > upper.a - 0.016) c *= 0.74;
			if (!arm) {
				float below = neck - y;
				if (below < 0.028 && x < 0.13) c *= 0.80; if (below > 0.028 && below < 0.032 && x < 0.13) c *= 0.5;      // collar band
				if (front && skin_c.a > 0.1 && x < 0.014) { c *= 0.88; if (fract(y / 0.085) < 0.13 && x < 0.0055) c = vec3(0.62); }
				if (y < hem + 0.012) c *= 0.7;
			}
		} else if (leg && y > lower.a) { c = lower.rgb; is_cloth = 1.0; if (y > 0.925) c = vec3(0.07, 0.05, 0.04); if (y < lower.a + 0.02) c *= 0.8; if (abs(x - 0.114) < 0.002 && front) c *= 0.8; }
		if (skin_c.a < 0.5 && y < 1.12 && y > 0.78 && !arm) { c = over; is_cloth = 1.0; }
		if (leg && y < shoe.a) { c = shoe.rgb; rough = 0.5; is_cloth = 0.0; }
	}
	c *= mix(1.0, (0.80 + 0.26 * n) * (0.78 + 0.38 * fold), is_cloth);
	ALBEDO = c; ROUGHNESS = mix(rough, 0.92, is_cloth); SPECULAR = 0.3; if (is_cloth < 0.5) SSS_STRENGTH = 0.25;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
