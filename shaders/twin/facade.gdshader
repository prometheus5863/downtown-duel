shader_type spatial;
render_mode cull_back;
#include "res://shaders/twin/web.gdshaderinc"
// Walls of north Indian town houses, drawn per storey and bay: plaster, paint bands, windows with sills, shades and grilles,
// doors, rolling shutters on shop fronts, rain streaks. UV = metres along the wall and above the ground;
// UV2 = wall length, building height; COLOR rgb = paint, a = kind (0 house, .2 shop front, .4 bare brick, .6 shed, .8 institution).
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float storey = 3.1;
varying flat vec4 col;
varying vec3 wp;
varying flat float seed;
varying flat float front_side;
varying flat vec3 wn;

#include "res://shaders/twin/goods.gdshaderinc"
#include "res://shaders/twin/night.gdshaderinc"
uint mixh(uint a, uint b, uint c) { uint h = a * 374761393u + b * 668265263u + c * 2246822519u; h = (h ^ (h >> 13u)) * 1274126177u; return h ^ (h >> 16u); }
// the same dice as scripts/twin/facade.gd: doors and windows inside a house are where they are outside
float hk(uint k, uint c) { return float(mixh(k, c, 5u) & 65535u) / 65535.0; }
#ifdef HOLES
// buildings that are open right now (scripts/twin/doors.gd): their windows, shop fronts and doors are real holes, the rooms stand behind them
uniform int open_k[4]; uniform vec4 open_box[4];              // paint seed; x0, z0, x1, z1
uniform vec4 open_side[4];                                   // the side you walk in at: normal x, z, distance; 1 = the house door is open
uniform float open_slot[4];                                  // the half hour at which its rooms were built
uniform vec4 open_bay[4];                                    // a shutter you raised: middle x, z, half width; how many floors have rooms
#endif
float box(vec2 p, vec2 a, vec2 b, vec2 w) { vec2 s = smoothstep(a - w, a + w, p) * (1.0 - smoothstep(b - w, b + w, p)); return s.x * s.y; }

// what is seen through a shop front at x, y (metres): a room 2.6 m deep with shelves on three sides, a counter and a tube light
vec3 shop_room(vec2 o, vec3 d, float bay, float s, float dist, out vec3 glow) {
	float x0 = 0.12, x1 = bay - 0.12, top_ = 2.75, deep = 2.6; vec3 p = vec3(o, 0.0); d.z = max(d.z, 0.02); d.x = d.x > 0.0 ? max(d.x, 0.0005) : min(d.x, -0.0005); d.y = d.y > 0.0 ? max(d.y, 0.0005) : min(d.y, -0.0005);
	float tx = ((d.x > 0.0 ? x1 : x0) - p.x) / d.x, ty = ((d.y > 0.0 ? top_ : 0.05) - p.y) / d.y, tz = deep / d.z, t = min(tx, min(ty, tz));
	vec3 q = p + d * t, c; glow = vec3(0.0); float look = h1(s + 3.0);
	vec3 paint = mix(vec3(0.42, 0.44, 0.36), mix(vec3(0.30, 0.42, 0.46), vec3(0.50, 0.42, 0.30), step(0.6, look)), step(0.3, look));
	if (t == tz) c = q.y < 2.35 ? shelves(q.xy, s, dist) : paint * 0.6;
	else if (t == tx) c = q.y < 2.2 && q.z > 0.35 ? shelves(vec2(q.z, q.y), s + (d.x > 0.0 ? 5.0 : 9.0), dist) : paint * 0.6;
	else if (d.y < 0.0) c = vec3(0.36, 0.33, 0.29) * (0.7 + 0.3 * step(0.5, fract(q.x * 1.6)) * step(0.5, fract(q.z * 1.6)));
	else { c = paint * 0.7; if (abs(q.z - 1.3) < 0.03 && abs(q.x - bay * 0.5) < 0.6) glow = vec3(0.9, 0.95, 1.0); }
	// counter 0.9 m high, 0.45 to 1.0 m behind the front, with an opening on one side
	float tc = 0.45 / d.z; vec3 k = p + d * tc; float gap = h1(s + 8.0) > 0.5 ? 1.0 : 0.0;
	if (k.y < 0.92 && k.x > x0 + (gap > 0.5 ? 0.8 : 0.0) && k.x < x1 - (gap > 0.5 ? 0.0 : 0.8) && k.y > 0.0) { c = mix(vec3(0.26, 0.15, 0.08), shelves(k.xy + 3.0, s + 2.0, dist) * 0.9, step(0.12, k.y) * step(k.y, 0.80) * step(0.45, look)); q = k; t = tc; }
	else { float tt = (0.92 - p.y) / d.y; vec3 u = p + d * tt; if (d.y < 0.0 && tt < t && u.z > 0.45 && u.z < 1.0 && u.x > x0 && u.x < x1) { c = vec3(0.34, 0.24, 0.15); q = u; } }
	float day_ = exp(-q.z * 0.75), lamp = 0.35 / (0.4 + dot(q - vec3(bay * 0.5, 2.6, 1.3), q - vec3(bay * 0.5, 2.6, 1.3)) * 0.35);
	glow += c * twin_night * (0.35 + lamp * 1.1);
	return c * (0.22 + 0.75 * day_ + lamp * 0.55);
}

void vertex() {
	col = COLOR;
	seed = mod(CUSTOM0.x, 65536.0) / 65535.0;
	front_side = CUSTOM0.x < 0.0 ? -1.0 : step(65535.5, CUSTOM0.x);         // -1: a garden wall, no openings
	wn = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 m = UV;
	uint k = uint(seed * 65535.0 + 0.5);
	bool open_here = false, way_in = false, door_open = false, raised = false; float rooms = 0.0, slot = twin_slot;
#ifdef HOLES
	for (int i = 0; i < 4; i++) if (open_k[i] == int(k) && all(greaterThan(wp.xz, open_box[i].xy)) && all(lessThan(wp.xz, open_box[i].zw))) {
		open_here = true; rooms = open_bay[i].w; slot = open_slot[i]; way_in = dot(wn.xz, open_side[i].xy) > 0.99 && abs(dot(wp.xz, open_side[i].xy) - open_side[i].z) < 0.2;
		door_open = way_in && open_side[i].w > 0.5; raised = way_in && distance(wp.xz, open_bay[i].xy) < open_bay[i].z;
	}
#endif
	float len = UV2.x, top = UV2.y;
	vec2 w = max(fwidth(m) * 0.7, vec2(0.004));
	float dist = length(VERTEX);
	vec4 n = texture(detail, m * 0.33 + seed), n2 = texture(detail, m * 0.045 + seed * 3.0), n3 = texture(detail, m * 1.5);
	vec3 paint = col.rgb;
	float kind = col.a, floor_i = floor(m.y / storey), y = m.y - floor_i * storey;
	bool ground_floor = floor_i < 0.5;
	float rough = 0.92, spec = 0.25, metal = 0.0, bump = n3.r * 0.10 + n.r * 0.08;
	vec3 c = paint * (0.92 + 0.08 * n.r + 0.07 * n3.r) * (0.84 + 0.32 * n2.g);
	vec3 emit = vec3(0.0);
	bool brick = kind > 0.3 && kind < 0.5, shed = kind > 0.5 && kind < 0.7, shop = kind > 0.1 && kind < 0.3 && ground_floor;
	if (brick) {
		vec2 b = m / vec2(0.24, 0.085); b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 f = fract(b), bw = fwidth(b);
		float mort = max(1.0 - smoothstep(0.05, 0.05 + bw.x + 0.02, min(f.x, 1.0 - f.x)), 1.0 - smoothstep(0.1, 0.1 + bw.y + 0.03, min(f.y, 1.0 - f.y)));
		mort = mix(mort, 0.3, clamp(max(bw.x, bw.y) * 1.4, 0.0, 1.0));
		c = mix(mix(vec3(0.42, 0.18, 0.11), vec3(0.55, 0.27, 0.17), h2(floor(b))), vec3(0.50, 0.47, 0.42), mort) * (0.8 + 0.3 * n.r);
		bump = (1.0 - mort) * 0.6 + n.r * 0.2;
		// concrete frame: columns, beams
		float bay0 = max(len / max(round(len / 3.4), 1.0), 1.0), fx = mod(m.x, bay0);
		float frame = max(1.0 - box(vec2(fx, y), vec2(0.13, 0.0), vec2(bay0 - 0.13, storey - 0.28), w), 0.0);
		c = mix(c, vec3(0.47, 0.45, 0.42) * (0.8 + 0.3 * n.r), frame);
	}
	if (shed) {
		float r = abs(fract(m.x / 0.12) - 0.5) * 2.0; r = mix(r, 0.5, clamp(fwidth(m.x) * 8.0, 0.0, 1.0));
		c = paint * (0.6 + 0.5 * r) * (0.8 + 0.3 * n2.r); c = mix(c, vec3(0.32, 0.16, 0.08), smoothstep(0.55, 0.8, n2.g) * 0.5); rough = 0.5; metal = 0.35; bump = r * 0.5;
	}
	// painted band at the foot, floor lines, rain streaks under the parapet
	if (!brick && !shed && kind < 0.9) {
		float dado = 1.0 - smoothstep(0.75 - w.y, 0.75 + w.y, m.y); c = mix(c, c * vec3(0.55, 0.42, 0.40) * (0.8 + h1(seed) * 0.6), dado * step(0.45, h1(seed + 2.0)));
		float line = smoothstep(storey - 0.22 - w.y, storey - 0.22 + w.y, y) * step(0.3, h1(seed + 5.0)); c = mix(c, mix(c * 0.7, vec3(0.85, 0.83, 0.78), step(0.5, h1(seed + 6.0))), line * 0.8); bump += line * 0.6;
	}
	float old = h1(seed + 9.0), streak = smoothstep(0.42, 0.80, texture(detail, vec2(m.x * 0.42 + seed, m.y * 0.035)).g) * smoothstep(3.8, 0.0, top - m.y);
	c *= 1.0 - 0.50 * streak * (0.3 + 0.7 * old);
	if (!shed && !brick) {
		float damp = smoothstep(0.50, 0.62, n.g * 0.35 + n2.g * 0.65 + (0.55 - m.y) * 0.22 + (old - 0.6) * 0.20) * smoothstep(2.2, 0.3, m.y), bare = smoothstep(0.66, 0.70, n.g * 0.55 + n2.g * 0.45 + (0.35 - m.y) * 0.12 + (old - 0.7) * 0.12);
		c *= 1.0 - 0.30 * damp; c = mix(c, vec3(0.36, 0.34, 0.31) * (0.7 + 0.5 * n3.r), bare * 0.85); bump -= bare * 0.4;              // rising damp, plaster that has come off
		float crack = texture(detail, m * 0.16 + seed * 5.0).b * step(0.55, old); c *= 1.0 - 0.32 * crack; bump -= crack * 0.4;
	}
	c *= 1.0 - 0.30 * (1.0 - smoothstep(0.0, 0.45, m.y + (n.g - 0.5) * 0.5));                                                                          // splashed by the rain
	// openings
	float bay = shop ? 3.0 : mix(2.7, 3.6, hk(k, 1u));
	float bays = max(floor(len / bay), 0.0); bay = len / max(bays, 1.0);
	float bi = floor(m.x / bay), x = m.x - bi * bay;
	float r = hk(k, 100u + uint(max(bi, 0.0)) + uint(max(floor_i, 0.0)) * 64u);
	if (shed && front_side > 0.5 && len > 1.2) {              // the big steel door of a workshop or store
		float gh = min(1.3, len * 0.5 - 0.2), gate = box(m, vec2(len * 0.5 - gh, 0.02), vec2(len * 0.5 + gh, 2.62), w), rib = abs(fract(m.y / 0.12) - 0.5) * 2.0; rib = mix(rib, 0.5, clamp(fwidth(m.y) * 8.0, 0.0, 1.0));
		if (door_open && gate > 0.5) discard;
		c = mix(c, vec3(0.20, 0.25, 0.30) * (0.6 + 0.5 * rib) * (0.8 + 0.3 * n2.r), gate); bump = mix(bump, rib, gate); rough = mix(rough, 0.5, gate); metal = mix(metal, 0.4, gate);
	}
	bool slim = (len < 2.2 || bays < 0.5) && len > 1.2 && ground_floor && front_side > 0.5;               // a narrow front: just the door
	if (slim) { shop = false; bays = 1.0; bay = len; bi = 0.0; x = m.x; }
	bool wall_end = kind > 0.9 || front_side < -0.5 || m.y > top - 0.5 || ((len < 2.2 || bays < 0.5) && !slim);
	if (!wall_end && !shed) {
		if (shop && r < 0.86) {
			// a shop: rolling shutter down, or open and dim inside
			float open_s = shop_open(r, slot) ? 1.0 : 0.0;
			float in_ = box(vec2(x, y), vec2(0.22, 0.12), vec2(bay - 0.22, 2.35), w);
			vec3 sc = mix(vec3(0.42, 0.45, 0.48), mix(vec3(0.16, 0.28, 0.45), vec3(0.40, 0.16, 0.12), h1(bi + seed * 31.0)), step(0.5, h1(bi * 3.0 + seed * 17.0)));
			float slat = abs(fract(y / 0.09) - 0.5) * 2.0; slat = mix(slat, 0.5, clamp(fwidth(y) * 11.0, 0.0, 1.0));
			vec3 shut = sc * (0.65 + 0.45 * slat);
			vec3 vd = -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, glow, inside = vec3(0.0);
			if (way_in && in_ > 0.5 && (open_s > 0.5 || raised)) discard;
			if (open_s > 0.5 && in_ > 0.0) { inside = shop_room(vec2(x, y), vec3(dot(vd, vec3(wn.z, 0.0, -wn.x)), vd.y, -dot(vd, wn)), bay, floor(seed * 911.0) + bi * 3.0, dist, glow); emit = glow * in_; }
			c = mix(c, mix(shut, inside, open_s), in_); rough = mix(rough, mix(0.45, 0.9, open_s), in_); metal = in_ * (1.0 - open_s) * 0.4; bump = mix(bump, slat * 0.5, in_ * (1.0 - open_s));
		} else {
			bool door = ground_floor && bi == floor(bays * 0.5) && front_side > 0.5;
			bool blank = r > 0.80 && !door;
			if (!blank) {
				float ww = door ? min(1.05, len - 0.3) : mix(1.0, 1.7, hk(k, 4u)), hh = door ? 2.15 : mix(1.15, 1.4, hk(k, 7u));
				float y0 = door ? 0.05 : 0.95, xa = (bay - ww) * 0.5;
				float frame = box(vec2(x, y), vec2(xa - 0.09, y0 - 0.09), vec2(xa + ww + 0.09, y0 + hh + 0.09), w);
				float hole = box(vec2(x, y), vec2(xa, y0), vec2(xa + ww, y0 + hh), w);
				vec3 wood = mix(vec3(0.30, 0.17, 0.09), mix(vec3(0.75, 0.74, 0.70), vec3(0.16, 0.30, 0.30), step(0.75, hk(k, 12u))), step(0.45, hk(k, 11u)));
				c = mix(c, mix(paint * 0.6 + 0.35, wood, 0.6), frame); bump = mix(bump, 1.0, frame);
				vec2 q = vec2(x - xa, y - y0) / vec2(ww, hh);
				if (open_here && hole > 0.5 && floor_i < rooms && (door ? door_open : true)) discard;
				if (door) {
					float pan = box(fract(q * vec2(2.0, 3.0)), vec2(0.12), vec2(0.88), fwidth(q * vec2(2.0, 3.0)));
					c = mix(c, wood * (0.7 + 0.25 * pan), hole); bump = mix(bump, pan * 0.5, hole); rough = mix(rough, 0.55, hole);
				} else {
					float who = h2(vec2(bi, floor_i) + seed * 13.0), lit = step(who, max(lit_share(), 0.03));
					vec3 glass = mix(vec3(0.035, 0.045, 0.05), vec3(0.20, 0.18, 0.15), step(0.6, h2(vec2(bi, floor_i) + seed)) * smoothstep(0.3, 0.9, abs(q.x - 0.5) * 2.0));
					float mull = 1.0 - box(vec2(fract(q.x * 2.0), q.y), vec2(0.06, 0.04), vec2(0.94, 0.96), fwidth(q * 2.0));
					// iron grille in front of the pane
					vec2 gr = vec2(q.x * ww / 0.13, q.y * hh / 0.32), gw = fwidth(gr);
					float bars = max(1.0 - smoothstep(0.07, 0.07 + gw.x, abs(fract(gr.x) - 0.5)), 1.0 - smoothstep(0.04, 0.04 + gw.y, abs(fract(gr.y) - 0.5)));
					bars = mix(bars, 0.22, clamp(max(gw.x, gw.y) * 1.3, 0.0, 1.0));
					vec3 pane = mix(mix(glass, wood, mull), vec3(0.10, 0.10, 0.10) + 0.25 * step(0.6, h1(seed + 14.0)), bars * 0.85);
					c = mix(c, pane, hole); rough = mix(rough, 0.12, hole * (1.0 - max(mull, bars))); spec = mix(spec, 0.6, hole); bump = mix(bump, 0.0, hole);
					vec3 bulb = mix(vec3(0.78, 0.90, 1.0), vec3(1.0, 0.70, 0.36), step(0.45, fract(who * 57.0))) * (0.55 + 0.6 * fract(who * 91.0));                      // tube light or bulb, some behind a curtain
					emit = bulb * lit * hole * (0.05 + 0.80 * twin_night) * (1.0 - 0.75 * max(mull, bars)) * (0.45 + 0.55 * smoothstep(0.0, 0.9, q.y)) * (fract(who * 23.0) > 0.45 ? 0.62 + 0.25 * sin(q.x * ww * 42.0) * sin(q.x * ww * 17.0 + 1.0) : 0.7 + 0.3 * smoothstep(0.75, 0.1, abs(q.x - 0.5) * 1.4));
				}
				// shade (chajja) above, drawn as a slab with its shadow
				float slab = box(vec2(x, y), vec2(xa - 0.25, y0 + hh + 0.12), vec2(xa + ww + 0.25, y0 + hh + 0.21), w);
				float shadow = box(vec2(x, y), vec2(xa - 0.2, y0 + hh - 0.42), vec2(xa + ww + 0.3, y0 + hh + 0.12), w + 0.05);
				c *= 1.0 - 0.45 * shadow; c = mix(c, vec3(0.62, 0.60, 0.56) * (0.8 + 0.3 * n.r), slab);
			}
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough; SPECULAR = spec; METALLIC = metal;
	EMISSION = emit;
	AO = mix(0.6, 1.0, smoothstep(0.0, 1.2, m.y)); AO_LIGHT_AFFECT = 0.3;
	float amt = 1.0 - smoothstep(18.0, 60.0, dist);
	vec3 gx = dFdx(VERTEX), gy = dFdy(VERTEX); vec2 gb = vec2(dFdx(bump), dFdy(bump));      // not inside the if: at its edge they are no numbers
	if (amt > 0.0) {
		vec3 r1 = cross(gy, NORMAL), r2 = cross(NORMAL, gx);
		float det = dot(gx, r1);
		vec3 gd = sign(det) * (gb.x * r1 + gb.y * r2);
		if (abs(det) > 0.0) NORMAL = normalize(mix(NORMAL, normalize(abs(det) * NORMAL - gd * 0.010), amt));
	}
	WEB_LIGHT(AO, vec3(0.0));
}
