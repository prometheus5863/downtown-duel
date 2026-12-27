shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://shaders/twin/web.gdshaderinc"
#include "res://shaders/twin/parcel.gdshaderinc"
// Rings of a grid around the camera, lifted by the height map. Same surface as geo.gd height().
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D far_height : filter_nearest, repeat_disable;
uniform sampler2D cls_map : filter_nearest, repeat_disable;
uniform sampler2D sat : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D far_sat : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;      // r fine noise, g coarse, b cracks, a clumps
uniform sampler2D stones : filter_linear_mipmap_anisotropic, repeat_enable;      // rg slope, b a tone for each stone, a height; 3.2 m (make_stones.py)
uniform vec4 area;          // x0, z0, width, depth of the detailed map
uniform vec2 map_at;         // first height sample
uniform vec4 far_area;
uniform float grid = 16.0;
uniform float far_grid = 96.0;
uniform vec2 eye;
instance uniform float cell = 4.0;
instance uniform float half_cells = 96.0;
varying vec3 wp;
varying float inside_v;

float spline(sampler2D t, vec2 p) {                 // p in texels; texel centres at whole numbers
	vec2 sz = vec2(textureSize(t, 0));
	p = clamp(p, vec2(1.0), sz - 2.001);
	vec2 i = floor(p + 0.5), a = p - i;
	vec2 l = 0.5 * (0.5 - a) * (0.5 - a), r = 0.5 * (0.5 + a) * (0.5 + a), m = 1.0 - l - r;
	ivec2 c = ivec2(i);
	float s = 0.0;
	for (int y = -1; y <= 1; y++) {
		float wy = y < 0 ? l.y : (y > 0 ? r.y : m.y);
		s += wy * (l.x * texelFetch(t, c + ivec2(-1, y), 0).r + m.x * texelFetch(t, c + ivec2(0, y), 0).r + r.x * texelFetch(t, c + ivec2(1, y), 0).r);
	}
	return s;
}

#ifdef WEB
// height and slope from the same nine samples: a browser takes long to get ready for more
vec3 spline3(sampler2D t, vec2 p) {
	p = clamp(p, vec2(1.0), vec2(textureSize(t, 0)) - 2.001);
	vec2 i = floor(p + 0.5), a = p - i; ivec2 c = ivec2(i); mat3 h;
	for (int y = 0; y < 3; y++) h[y] = vec3(texelFetch(t, c + ivec2(-1, y - 1), 0).r, texelFetch(t, c + ivec2(0, y - 1), 0).r, texelFetch(t, c + ivec2(1, y - 1), 0).r);
	vec2 l = 0.5 * (0.5 - a) * (0.5 - a), r = 0.5 * (0.5 + a) * (0.5 + a);
	vec3 wx = vec3(l.x, 1.0 - l.x - r.x, r.x), wy = vec3(l.y, 1.0 - l.y - r.y, r.y), dx = vec3(a.x - 0.5, -2.0 * a.x, a.x + 0.5), dy = vec3(a.y - 0.5, -2.0 * a.y, a.y + 0.5);
	return vec3(dot(wx * h, wy), dot(dx * h, wy), dot(wx * h, dy));
}
#endif

float land(vec2 p, out float ins) {
	vec2 e = min(p - area.xy, area.xy + area.zw - p);
	ins = smoothstep(0.0, 500.0, min(e.x, e.y));
	float near_h = ins > 0.0 ? spline(height_map, (p - map_at) / grid) : 0.0;
	float far_h = ins < 1.0 ? spline(far_height, (p - far_area.xy) / far_grid) : 0.0;
	return mix(far_h, near_h, ins);
}

void vertex() {
	vec2 ij = VERTEX.xz;
	vec2 p = ij * cell + NODE_POSITION_WORLD.xz;
	vec2 dd = abs(p - eye) / (half_cells * cell);
	float morph = clamp((max(dd.x, dd.y) - 0.72) / 0.2, 0.0, 1.0);
	p -= mod(ij + half_cells, 2.0) * cell * morph;                  // slide onto the next ring's grid
	float ins;
#ifdef WEB
	vec2 b = min(p - area.xy, area.xy + area.zw - p);
	ins = smoothstep(0.0, 500.0, min(b.x, b.y));
	vec3 s = mix(spline3(far_height, (p - far_area.xy) / far_grid) / vec3(1.0, far_grid, far_grid), spline3(height_map, (p - map_at) / grid) / vec3(1.0, grid, grid), ins);
	float y = s.x;
	vec3 n = normalize(vec3(-s.y, 1.0, -s.z));
#else
	float y = land(p, ins);
	float e = max(cell * 0.5, 4.0), q;
	vec3 n = normalize(vec3(land(p - vec2(e, 0), q) - land(p + vec2(e, 0), q), 2.0 * e, land(p - vec2(0, e), q) - land(p + vec2(0, e), q)));
#endif
	inside_v = ins;
	VERTEX = vec3(p.x - NODE_POSITION_WORLD.x, y - NODE_POSITION_WORLD.y, p.y - NODE_POSITION_WORLD.z);
	NORMAL = n;
	wp = vec3(p.x, y, p.y);
}

float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.11369)); p += dot(p, p.yx + 19.19); return fract((p.x + p.y) * p.x); }

// colour, roughness and bump of one ground class close up
vec4 field(vec2 p, vec4 f, vec4 g, float dist, out float bump) {
	float edge; vec2 uv, mid; uint id;
	parcel(p, area.xy, edge, uv, mid, id);
	int k = crop_of(LIN(textureLod(sat, (mid - area.xy) / area.zw, 0.0).rgb), id);
	float tone = 0.85 + 0.3 * unit(id, 16u), far = smoothstep(20.0, 90.0, dist);
	float fw = fwidth(uv.y), row = mix(0.5 + 0.5 * sin(uv.y * 10.5), 0.5, clamp(fw * 2.2 - 0.15, 0.0, 1.0));
	vec3 soil = mix(vec3(0.27, 0.19, 0.12), vec3(0.36, 0.27, 0.18), g.r) * (0.7 + 0.5 * f.r), c;
	bump = f.r;
	if (k == 0) { c = soil * (0.72 + 0.45 * row); bump = row * 1.8 + f.r; }
	else if (k == 1) c = mix(soil * 0.8, mix(vec3(0.44, 0.34, 0.12), vec3(0.36, 0.34, 0.11), g.g) * (0.7 + 0.5 * f.r), 0.45 + 0.55 * far);
	else if (k == 2) c = mix(soil * 0.8, mix(vec3(0.12, 0.23, 0.045), vec3(0.19, 0.29, 0.07), g.g) * (0.7 + 0.5 * f.r), 0.45 + 0.4 * far + 0.15 * row);
	else if (k == 3) c = mix(soil * 0.45, mix(vec3(0.11, 0.18, 0.04), vec3(0.17, 0.25, 0.07), g.g) * (0.6 + 0.6 * f.r), 0.25 + 0.75 * far);
	else c = mix(soil, vec3(0.50, 0.42, 0.25) * (0.7 + 0.5 * f.r), 0.35 + 0.35 * row);
	float bund = 1.0 - smoothstep(0.30, 0.55 + fwidth(edge), edge + (f.r - 0.5) * 0.25);
	c = mix(c * tone, mix(vec3(0.24, 0.22, 0.10), vec3(0.16, 0.20, 0.06), g.g) * (0.7 + 0.5 * f.r), bund); bump += bund * 2.0;
	return vec4(c, 0.95);
}

// stones lying on sand or earth. much = how many of them (0..1), size = metres of one repeat
vec3 pebbles(vec3 c, vec2 p, float size, float much, inout vec2 lean) {
	vec4 s = texture(stones, p / size); float on = smoothstep(0.03, 0.07, s.a) * step(s.b * 0.95, much), kind = fract(s.b * 13.0);
	vec3 rock = mix(vec3(0.27, 0.265, 0.26), vec3(0.64, 0.61, 0.56), fract(s.b * 5.3)); rock = kind > 0.86 ? vec3(0.42, 0.31, 0.25) : (kind < 0.10 ? vec3(0.36, 0.40, 0.38) : rock);
	c *= 1.0 - 0.45 * much * smoothstep(0.02, 0.22, textureLod(stones, p / size, 4.0).a) * (1.0 - on);      // shade between them
	lean = mix(lean, (s.rg - 0.5) * 2.0, on);
	return mix(c, rock * (0.72 + 0.42 * s.a), on);
}

vec4 ground(int c, vec2 p, vec4 f, vec4 g, float dist, out float bump, out vec2 lean) {
	lean = vec2(0.0);
	if (c == 2) return field(p, f, g, dist, bump);
	bump = f.r;
	if (c == 1 || c == 3 || c == 4) {                                // grass, orchards, forest floor: green where it's damp, straw and bare soil where it isn't
		vec4 q = texture(detail, p * 0.057 + 0.11); float v = texture(detail, p.yx * 0.83).r, dry = clamp(g.g * 0.7 + q.g * 0.8 - 0.25, 0.0, 1.0), bare = smoothstep(0.52, 0.70, q.g + (v - 0.5) * 0.25);
		vec3 a = c == 1 ? vec3(0.120, 0.150, 0.050) : (c == 3 ? vec3(0.145, 0.160, 0.060) : vec3(0.105, 0.110, 0.045));
		vec3 b = c == 1 ? vec3(0.290, 0.260, 0.130) : (c == 3 ? vec3(0.220, 0.180, 0.095) : vec3(0.175, 0.115, 0.062));
		vec3 r = mix(mix(a, b, dry), vec3(0.30, 0.235, 0.16) * (c == 4 ? 0.62 : 1.0), bare * 0.75); bump = f.r * 0.45 + v * 0.35;
		return vec4(r * (0.42 + 0.55 * f.r + 0.62 * v), 0.95);
	}
	if (c == 5) {                                                    // the bed of the Gaula: sand bars and fields of stones
		float q = texture(detail, p * 0.031 + 0.23).g, bar = smoothstep(0.36, 0.60, q + (f.g - 0.5) * 0.2), near = 1.0 - smoothstep(35.0, 110.0, dist); bump = f.r * 0.45;
		vec3 r = mix(vec3(0.54, 0.505, 0.445), vec3(0.47, 0.425, 0.36), g.g) * (0.80 + 0.34 * f.r);
		if (near > 0.0) { vec3 a = pebbles(pebbles(r, p, 3.2, 0.25 + 0.75 * bar, lean), p.yx + 1.7, 8.3, bar * 0.9, lean); r = mix(r, a, near); lean *= near; }
		return vec4(mix(r, mix(r, vec3(0.44, 0.425, 0.395) * (0.75 + 0.5 * f.r), bar * 0.7), 1.0 - near), 0.88);
	}
	if (c == 6) { bump = 0.3 * f.g; return vec4(vec3(0.10, 0.14, 0.12), 0.08); }
	if (c == 7) return vec4(vec3(0.40, 0.38, 0.35) * (0.8 + 0.3 * f.r), 0.9);
	if (c == 8) return vec4(mix(vec3(0.27, 0.22, 0.13), vec3(0.24, 0.26, 0.10), g.g) * (0.7 + 0.6 * f.r), 0.95);
	vec3 y = mix(vec3(0.33, 0.265, 0.19), vec3(0.42, 0.355, 0.27), g.r) * (0.75 + 0.45 * f.r); bump = f.r * 0.8;      // yards: earth, a few pebbles
	if (dist < 40.0) y = mix(y, pebbles(y, p, 2.1, 0.05 + 0.30 * smoothstep(0.45, 0.70, texture(detail, p * 0.05 + 0.6).g), lean), 1.0 - smoothstep(18.0, 40.0, dist));
	return vec4(y, 0.93);
}

#include "res://shaders/plan/heat.gdshaderinc"
void fragment() {
	vec2 p = wp.xz;
	float dist = length(VERTEX);
	vec3 macro = LIN(mix(texture(far_sat, (p - far_area.xy) / far_area.zw).rgb, texture(sat, (p - area.xy) / area.zw).rgb, inside_v));
	macro = pow(macro, vec3(1.08)) * 1.05;
	vec4 f = texture(detail, p * 0.21), g = texture(detail, p * 0.013 + 0.37);
	// blend the classes of the four neighbouring 4 m cells, with a ragged edge
	vec2 cp = (p - area.xy) / 4.0 - 0.5 + (vec2(texture(detail, p * 0.061).g, texture(detail, p * 0.061 + 0.47).g) - 0.5) * 1.9 + (f.r - 0.5) * 0.25;
	vec2 ci = floor(cp), cf = smoothstep(0.2, 0.8, cp - ci);
	vec4 sum = vec4(0.0); float bump = 0.0; vec2 lean = vec2(0.0), le;
#ifdef WEB
	{                                                                // one of the four, chosen by a fine grain
		int c = int(texelFetch(cls_map, ivec2(ci) + ivec2(step(vec2(f.r, g.b), cf)), 0).r * 255.0 + 0.5);
		sum = ground(c, p, f, g, dist, bump, lean);
	}
#else
	if (dist < 900.0 && inside_v > 0.5) {
		for (int k = 0; k < 4; k++) {
			ivec2 o = ivec2(k & 1, k >> 1);
			float wt = (o.x == 1 ? cf.x : 1.0 - cf.x) * (o.y == 1 ? cf.y : 1.0 - cf.y), b;
			if (wt < 0.01) continue;
			int c = int(texelFetch(cls_map, ivec2(ci) + o, 0).r * 255.0 + 0.5);
			sum += ground(c, p, f, g, dist, b, le) * wt; bump += b * wt; lean += le * wt;
		}
	}
#endif
	float close = (1.0 - smoothstep(120.0, 900.0, dist)) * step(0.5, inside_v);
	// close up the satellite only tints: its 10 m pixels must not show
	float lum = dot(macro, vec3(0.3, 0.6, 0.1));
	vec3 tint = clamp(macro / max(lum, 0.02), 0.5, 1.7);
	vec3 near_c = sum.rgb * mix(vec3(1.0), tint, 0.34) * clamp(0.65 + lum * 2.2, 0.7, 1.35);
	float slope = 1.0 - normalize(inverse(mat3(VIEW_MATRIX)) * NORMAL).y;
	near_c *= vec3(0.80, 0.83, 0.82) * mix(1.0, 0.76, smoothstep(60.0, 500.0, dist));
	near_c = mix(near_c, vec3(0.33, 0.29, 0.24) * (0.6 + 0.7 * f.r), smoothstep(0.28, 0.5, slope));
	ALBEDO = mix(macro * (0.86 + 0.28 * g.g), near_c, close);
	vec4 plan = plan_ground(p); ALBEDO = mix(ALBEDO, plan.rgb, plan.a); EMISSION = plan.rgb * plan.a * 0.12;
	ROUGHNESS = mix(0.95, sum.a, close);
	SPECULAR = 0.25;
	float amt = close * (1.0 - smoothstep(25.0, 90.0, dist));
	vec3 gx = dFdx(VERTEX), gy = dFdy(VERTEX); vec2 gb = vec2(dFdx(bump), dFdy(bump));      // not inside the if: at its edge they are no numbers
	if (amt > 0.0) {
		vec3 r1 = cross(gy, NORMAL), r2 = cross(NORMAL, gx);
		float det = dot(gx, r1);
		vec3 gr = sign(det) * (gb.x * r1 + gb.y * r2);
		if (abs(det) > 0.0) NORMAL = normalize(mix(NORMAL, normalize(abs(det) * NORMAL - gr * 0.015), amt));
	}
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean.x, 0.0, lean.y, 0.0)).xyz * 1.1 * close);
	WEB_LIGHT(1.0, vec3(0.0));
}
