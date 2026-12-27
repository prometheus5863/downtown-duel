shader_type spatial;
render_mode cull_disabled;
// People of the crowd: skinned from a texture of poses (assets/plan/figures.res), dressed by numbers. The clothes are those of shaders/twin/people.gdshader.
// Mesh: UV2 = rest position x, y; COLOR.r = rest z * 2.5 + 0.5, COLOR.b = piece (0 body, .4 kurta or kameez, .6 scarf, .8 saree or lungi, .9 eyes, 1 hair);
// CUSTOM0 = bones, CUSTOM1 = weights. INSTANCE_CUSTOM (draw.txt) = pose, chance, people per m2, state + 8 * motion + 64 * sort of person
// In the browser version nobody hands these in: each point works them out itself from the recorded film (film.gdshaderinc), as draw.txt does.
#include "res://shaders/twin/web.gdshaderinc"
#ifdef WEB
render_mode skip_vertex_transform;
#include "res://shaders/plan/film.gdshaderinc"
#include "res://shaders/plan/height.gdshaderinc"
#endif
uniform sampler2D poses : filter_nearest, repeat_disable;
uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform sampler2D eye_tex : source_color, filter_linear_mipmap;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec4 clips[8];                   // first pose, how many
uniform float neck_y = 1.525;
uniform int fine = 1;                    // 1 = blend poses and four bones, 0 = one pose and two bones, -1 = no bones (pegs of the browser version)
uniform int outfit = 0;
uniform int mode = 0;                    // 0 clothes, 1 what they are doing, 2 how full it is around them
const float ARM = 0.5;                   // who stands among them has this much room: nobody looks at the inside of a head
varying flat vec4 skin_c; varying flat vec4 upper; varying flat vec4 lower; varying flat vec4 trim; varying flat vec4 shoe; varying flat vec4 mark; varying flat vec3 hair;
const vec3 SKIN[5] = vec3[](vec3(0.448, 0.254, 0.155), vec3(0.342, 0.180, 0.100), vec3(0.254, 0.125, 0.068), vec3(0.571, 0.342, 0.214), vec3(0.188, 0.092, 0.050));
const vec3 SHIRT[12] = vec3[](vec3(0.49, 0.54, 0.60), vec3(0.10, 0.19, 0.34), vec3(0.26, 0.03, 0.022), vec3(0.52, 0.45, 0.30), vec3(0.04, 0.095, 0.06), vec3(0.20, 0.16, 0.13), vec3(0.42, 0.24, 0.07), vec3(0.015, 0.02, 0.04), vec3(0.34, 0.15, 0.18), vec3(0.62, 0.62, 0.60), vec3(0.08, 0.20, 0.24), vec3(0.44, 0.36, 0.05));
const vec3 PANTS[6] = vec3[](vec3(0.016, 0.020, 0.033), vec3(0.033, 0.027, 0.022), vec3(0.085, 0.07, 0.047), vec3(0.018, 0.033, 0.078), vec3(0.147, 0.127, 0.089), vec3(0.006, 0.006, 0.007));
const vec3 SAREE[10] = vec3[](vec3(0.34, 0.010, 0.017), vec3(0.45, 0.147, 0.005), vec3(0.010, 0.084, 0.064), vec3(0.162, 0.010, 0.107), vec3(0.013, 0.033, 0.196), vec3(0.48, 0.073, 0.084), vec3(0.119, 0.179, 0.017), vec3(0.507, 0.342, 0.107), vec3(0.010, 0.147, 0.233), vec3(0.50, 0.03, 0.14));
const vec3 KURTA[4] = vec3[](vec3(0.60, 0.57, 0.48), vec3(0.48, 0.39, 0.21), vec3(0.21, 0.27, 0.34), vec3(0.32, 0.107, 0.027));
const vec3 STATE[6] = vec3[](vec3(0.3), vec3(0.03, 0.19, 0.62), vec3(0.05, 0.42, 0.14), vec3(0.80, 0.24, 0.01), vec3(0.3), vec3(0.75, 0.01, 0.01));

float dice(float s, float k) { return fract(sin(s * 517.31 + k * 78.233) * 43758.5453); }
void bone(int f, int b, inout vec4 x, inout vec4 y, inout vec4 z, float w) {
	x += texelFetch(poses, ivec2(b * 3, f), 0) * w; y += texelFetch(poses, ivec2(b * 3 + 1, f), 0) * w; z += texelFetch(poses, ivec2(b * 3 + 2, f), 0) * w;
}
void vertex() {
#ifdef WEB
	int i = person(INSTANCE_ID); vec4 m0 = made(i, 0), m1 = made(i, 1), inst = vec4(0.0); Now a_ = now(i, m1.z); vec3 place = vec3(0.0); mat3 turned = mat3(0.0);
	if (a_.here) {
		place = vec3(a_.p.x, height(a_.p) + 0.09, a_.p.y); a_.here = distance(CAMERA_POSITION_WORLD.xz, place.xz) > ARM || CAMERA_POSITION_WORLD.y > place.y + 2.5; float size = m0.x * clamp(distance(CAMERA_POSITION_WORLD, place) * plan_crowd.z / 420.0, 1.0, 2.4), pos, sn = sin(a_.face), cs = cos(a_.face); int c;
		if (a_.speed > 1.9) { c = 2; pos = a_.phase; } else if (a_.speed > 0.12) { c = m0.y < 0.5 ? 0 : 1; pos = a_.phase; }
		else { c = m0.y < 0.52 ? 3 : (m0.y < 0.90 ? 4 : 6); if (a_.state != 2 && c == 6) c = 3; pos = plan_film.w / max(clips[c].z, 0.1) * m0.z + m0.w; }
		inst = vec4(clips[c].x + fract(pos) * clips[c].y, m1.x, a_.full, float(a_.state) + 8.0 * float(c) + 64.0 * floor(m1.y + 0.5));
		turned = mat3(vec3(sn, 0.0, -cs) * size, vec3(0.0, size, 0.0), vec3(cs, 0.0, sn) * size); if (fine < 0) place.y += 0.03 * abs(sin(fract(pos) * 6.283185)) * float(c < 3);
	}
#else
	vec4 inst = INSTANCE_CUSTOM;
#endif
	int code = int(inst.w + 0.5), clip = (code >> 3) & 7, sort_ = code >> 6;
	float s = inst.y, at = inst.x; int f0 = int(at), f1 = f0 + 1; if (f1 >= int(clips[clip].x + clips[clip].y)) f1 = int(clips[clip].x);
	vec4 x = vec4(0.0), y = vec4(0.0), z = vec4(0.0); float t = fract(at);
	ivec4 bi = ivec4(CUSTOM0 * 255.0 + 0.5); vec4 bw = CUSTOM1;
	if (fine < 0) { x.x = 1.0; y.y = 1.0; z.z = 1.0; }
	else if (fine == 1) {
		for (int k = 0; k < 4; k++) if (bw[k] > 0.0) { bone(f0, bi[k], x, y, z, bw[k] * (1.0 - t)); bone(f1, bi[k], x, y, z, bw[k] * t); }
	} else {
		float two = bw[0] + bw[1]; bone(f0, bi[0], x, y, z, bw[0] / two); if (bw[1] > 0.0) bone(f0, bi[1], x, y, z, bw[1] / two);
	}
	vec4 v = vec4(VERTEX, 1.0); VERTEX = vec3(dot(x, v), dot(y, v), dot(z, v));
	NORMAL = normalize(vec3(dot(x.xyz, NORMAL), dot(y.xyz, NORMAL), dot(z.xyz, NORMAL)));
	// what this person wears
	float a = dice(s, 1.0), b = dice(s, 2.0), c = dice(s, 3.0), d = dice(s, 4.0);
	bool old = sort_ > 2, child = sort_ == 2;
	skin_c = vec4(SKIN[int(a * 4.99)], b < 0.55 && !child ? 0.7 : 1.0); upper = vec4(SHIRT[int(b * 11.99)], c < 0.55 ? 0.40 : 0.68); lower = vec4(PANTS[int(c * 5.99)], 0.075);
	trim = vec4(min(SAREE[int(d * 9.99)] * 1.25 + 0.03, vec3(0.8)), a < 0.5 ? 0.0 : (a < 0.83 ? 0.2 : 0.4)); shoe = d < 0.6 ? vec4(0.005, 0.004, 0.0035, 0.09) : vec4(0.033, 0.013, 0.006, 0.022);
	hair = old ? mix(vec3(0.10, 0.09, 0.085), vec3(0.34, 0.33, 0.31), b) : vec3(0.0045, 0.0035, 0.003);
	if (outfit == 2 || outfit == 7) { upper = vec4(KURTA[int(b * 3.99)], 0.68); lower.rgb = vec3(0.57, 0.54, 0.45); trim = vec4(0.34, 0.073, 0.013, 0.0); skin_c.a = 0.0; shoe = vec4(0.033, 0.013, 0.006, 0.022); }
	else if (outfit == 3 || outfit == 8) { lower = vec4(SAREE[int(c * 9.99)], 0.0); upper = vec4(trim.rgb * 0.5, 0.30); trim.a = 0.8; skin_c.a = 0.0; }
	else if (outfit == 4) { upper = vec4(mix(SAREE[int(c * 9.99)], vec3(0.32, 0.26, 0.21), b * 0.4), b < 0.5 ? 0.46 : 0.62); lower.rgb = a < 0.6 ? trim.rgb : vec3(0.52, 0.48, 0.39); trim.a = c < 0.4 ? 0.0 : 0.6; skin_c.a = 0.0; }
	else if (child) { if (a < 0.4) { upper.rgb = vec3(0.48, 0.57, 0.67); lower.rgb = vec3(0.013, 0.022, 0.064); } trim = vec4(lower.rgb, 0.0); if (outfit == 6) { skin_c.a = 0.0; upper.rgb = a < 0.4 ? upper.rgb : SAREE[int(c * 9.99)]; } }
	mark = vec4(STATE[code & 7], inst.z);
#ifdef WEB
	VERTEX = (VIEW_MATRIX * vec4(turned * VERTEX + place, 1.0)).xyz * float(a_.here); NORMAL = mat3(VIEW_MATRIX) * normalize(turned * NORMAL + vec3(0.0, 0.0001, 0.0));
#else
	if (distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz) < ARM && CAMERA_POSITION_WORLD.y < MODEL_MATRIX[3].y + 2.5) VERTEX = vec3(0.0);
#endif
}
vec3 cloth(vec3 c, float k, vec2 p) {
	float fw = fwidth(p.x) + fwidth(p.y), soft = 1.0 - smoothstep(0.004, 0.02, fw);
	if (k > 0.15 && k < 0.3) { vec2 q = abs(fract(p / 0.055) - 0.5); float l = max(step(0.40, q.x), step(0.40, q.y)); c = mix(c, trim.rgb, 0.45 * l * soft + 0.15 * (1.0 - soft)); }
	else if (k > 0.35 && k < 0.5) c = mix(c, trim.rgb, 0.45 * step(0.80, fract(p.x / 0.030)) * soft + 0.09 * (1.0 - soft));
	else if (k > 0.55 && k < 0.7) { vec2 q = fract(p / 0.07 + vec2(0.0, 0.5 * floor(p.x / 0.07))) - 0.5; float d = length(q * vec2(1.0, 0.75)); c = mix(c, trim.rgb, (1.0 - smoothstep(0.16, 0.2, d)) * soft * 0.8 + 0.09 * (1.0 - soft)); }
	return c;
}
void fragment() {
	float x = abs(UV2.x), y = UV2.y, z = (COLOR.r - 0.5) * 0.4, piece = COLOR.b; bool front = z > 0.0;
	vec2 p = vec2(UV2.x + (front ? 0.0 : 0.31), y);
	float n = texture(detail, p * 2.3).r, fold = texture(detail, vec2(UV2.x * 1.4 + (front ? 0.5 : 0.0), y * 0.35)).g;
	vec3 c; float rough = 0.88, is_cloth = 1.0; vec3 over = trim.a > 0.7 ? lower.rgb : upper.rgb;
	if (piece > 0.95) { c = hair * (0.6 + 0.8 * n); rough = 0.6; is_cloth = 0.0; }
	else if (piece > 0.85) { c = LIN(texture(eye_tex, UV).rgb); rough = 0.2; is_cloth = 0.0; }
	else if (piece > 0.55 && piece < 0.7) {
		c = trim.a > 0.7 ? lower.rgb : trim.rgb; float edge = max(step(UV.x, 0.08), step(0.92, UV.x));
		c = mix(c, trim.a > 0.7 ? trim.rgb : c * 0.7, max(edge, trim.a > 0.7 ? step(0.93, UV.y) : 0.0));
	} else if (piece > 0.1) {
		bool low = piece > 0.7; c = cloth(low ? lower.rgb : upper.rgb, trim.a, vec2(UV.x * 1.1, y)); c = mix(c, trim.rgb, step(0.945, UV.y) * step(0.5, trim.a));
	} else {
		bool arm = x > 0.19 && y > 1.2, leg = y < 0.95;
		float neck = neck_y - 0.6 * z - (front ? 0.055 * smoothstep(0.034, 0.0, x) : 0.0), hem = skin_c.a > 0.85 ? 0.955 : 0.865;
		if (fine == 1) { c = LIN(texture(skin_tex, UV).rgb); c = mix(vec3(dot(c, vec3(0.35, 0.5, 0.15))), c, 0.30) * mix(vec3(dot(skin_c.rgb, vec3(0.35, 0.5, 0.15))), skin_c.rgb, 0.82) * 2.25; } else c = skin_c.rgb * 0.62;
		rough = 0.55; is_cloth = 0.0;
		if (arm ? x < upper.a : (y > hem && (y < neck || x > 0.155))) {
			c = cloth(upper.rgb, trim.a, p); is_cloth = 1.0;
			if (arm && x > upper.a - 0.016) c *= 0.74;
			if (!arm) {
				float below = neck - y;
				if (below < 0.028 && x < 0.13) c *= 0.80; if (below > 0.028 && below < 0.032 && x < 0.13) c *= 0.5;
				if (front && skin_c.a > 0.1 && x < 0.014) { c *= 0.88; if (fract(y / 0.085) < 0.13 && x < 0.0055) c = vec3(0.62); }
				if (y < hem + 0.012) c *= 0.7;
			}
		} else if (leg && y > lower.a) { c = lower.rgb; is_cloth = 1.0; if (y > 0.925) c = vec3(0.07, 0.05, 0.04); if (y < lower.a + 0.02) c *= 0.8; if (abs(x - 0.114) < 0.002 && front) c *= 0.8; }
		if (skin_c.a < 0.5 && y < 1.12 && y > 0.78 && !arm) { c = over; is_cloth = 1.0; }
		if (leg && y < shoe.a) { c = shoe.rgb; rough = 0.5; is_cloth = 0.0; }
	}
	c *= mix(1.0, (0.80 + 0.26 * n) * (0.78 + 0.38 * fold), is_cloth);
	if (mode > 0) {                                                        // working colours instead of clothes
		vec3 m = mark.rgb;
		if (mode == 2) { float d = mark.a; m = d < 1.0 ? vec3(0.468, 0.665, 0.939) : (d < 2.0 ? vec3(0.144, 0.407, 0.880) : (d < 3.0 ? vec3(0.888, 0.571, 0.058) : (d < 4.0 ? vec3(0.880, 0.254, 0.014) : (d < 5.0 ? vec3(0.672, 0.028, 0.020) : vec3(0.147, 0.003, 0.112))))); }
		float g = clamp(dot(c, vec3(0.3, 0.6, 0.1)) * 1.6 + 0.55, 0.55, 1.25); c = piece > 0.95 ? c : m * g; rough = 0.9; EMISSION = m * 0.10;
	}
	ALBEDO = c; ROUGHNESS = mix(rough, 0.92, is_cloth); SPECULAR = 0.3;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	WEB_LIGHT(1.0, vec3(0.0));
}
