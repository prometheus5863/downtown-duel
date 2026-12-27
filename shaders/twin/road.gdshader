shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/twin/web.gdshaderinc"
#include "res://shaders/twin/night.gdshaderinc"
// Roads as ribbons. UV.x = metres from the middle, UV.y = metres along; UV2.x = half width; UV2.y = kind + paved * 32 + oneway * 64,
// + 0.4 inside a junction (no paint there). Kind 9 is the raised divider between two carriageways.
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
float dice(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL;
	VERTEX.y += clamp(distance(wp, CAMERA_POSITION_WORLD) * 0.0016, 0.0, 2.5);       // stay above the coarser far ground
}
#include "res://shaders/plan/heat.gdshaderinc"
void fragment() {
	float raw = UV2.y + 0.01, code = floor(raw), paint_ = 1.0 - smoothstep(0.1, 0.3, raw - code); bool oneway = code > 63.5; code = mod(code, 64.0); bool paved = code > 31.5; float kind = mod(code, 32.0);
	float half_w = UV2.x, x = UV.x, ax = abs(x), along = UV.y, bump = 0.0;
	vec2 at = wn.y < 0.5 && kind == 9.0 ? vec2(along, wp.y) : wp.xz;
	vec4 n = texture(detail, at * 0.35), g = texture(detail, at * 0.021), f = texture(detail, at * 1.3);
	vec3 dust = mix(vec3(0.36, 0.30, 0.22), vec3(0.46, 0.40, 0.31), g.g) * (0.72 + 0.56 * n.r); dust = mix(dust, vec3(0.40, 0.38, 0.35) * mix(0.4 + 0.8 * f.a, 0.8, smoothstep(3.0, 9.0, length(VERTEX))), smoothstep(0.45, 0.75, n.g) * 0.5);
	vec3 c; float rough = 0.9;
	if (kind == 9.0) {                                                                                                                       // divider: painted kerb, earth and grass on top
		if (wn.y < 0.5) { c = mix(vec3(0.045), vec3(0.62, 0.46, 0.06), step(0.5, fract(along * 0.5))); c = mix(c, vec3(0.40, 0.38, 0.35), smoothstep(0.42, 0.75, n.r) * 0.55 + 0.1); c *= 0.8 + 0.3 * f.r; }
		else {
			c = mix(vec3(0.27, 0.21, 0.14), vec3(0.17, 0.21, 0.07), smoothstep(0.35, 0.6, g.g * 0.5 + n.g * 0.5)) * (0.6 + 0.8 * n.r);
			c = mix(c, vec3(0.42, 0.40, 0.37) * (0.8 + 0.35 * f.r), smoothstep(half_w - 0.17, half_w - 0.15, ax));
		}
		// the lamp posts stand on it, 30 m apart (tile.gd _divider); the light on the road around it is pool.gdshader
		float off = abs(fract((along - 15.0) / 30.0 + 0.5) - 0.5) * 30.0, q = 42.0 / (46.0 + off * off);
		EMISSION = c * vec3(1.0, 0.92, 0.78) * max(q * sqrt(q) - 0.075, 0.0) * (wn.y < 0.5 ? 0.55 : 0.95) * twin_night;
	}
	else if (kind == 10.0) { c = mix(vec3(0.22, 0.20, 0.19), vec3(0.44, 0.41, 0.38), f.a) * (0.55 + 0.6 * n.r); float sl = step(fract(along / 0.65), 0.38) * step(ax, 1.35); c = mix(c, vec3(0.40, 0.385, 0.36) * (0.75 + 0.3 * n.r), sl * (1.0 - smoothstep(60.0, 160.0, length(VERTEX)))); bump = f.a; }        // rail ballast
	else if (kind == 11.0) { c = vec3(0.36, 0.33, 0.31) * (0.8 + 0.3 * n.r); rough = 0.35; }                                        // rails
	else if (kind > 12.5) {                                                                                                                    // canal between concrete edges
		float wet = 1.0 - smoothstep(half_w - 0.28, half_w - 0.22, ax);
		c = mix(vec3(0.42, 0.40, 0.36) * (0.8 + 0.3 * n.r), mix(vec3(0.06, 0.085, 0.07), vec3(0.10, 0.12, 0.09), g.g), wet); rough = mix(0.9, 0.06, wet);
	}
	else if (!paved) {
		float ruts = smoothstep(0.38, 0.05, abs(ax - 0.75) + (n.g - 0.5) * 0.3); c = mix(dust * 0.88, dust * 1.12, ruts); bump = f.r * 0.6 + f.a * 0.5;
		c = mix(c, vec3(0.22, 0.25, 0.09) * (0.6 + 0.7 * n.r), (1.0 - ruts) * smoothstep(0.45, 0.62, g.g * 0.5 + n.g * 0.5) * step(6.5, kind));
	} else {
		bool conc = kind > 4.5 && dice(floor(wp.x / 180.0) * 7.0 + floor(wp.z / 180.0) * 13.0) > 0.5;                                        // many lanes are concrete
		float crack = texture(detail, wp.xz * 0.10).b, cell = floor(along / 7.3), d0 = dice(cell + half_w * 3.0), d1 = dice(cell * 3.1 + 5.0), d2 = dice(cell * 5.7 + 9.0);
		if (conc) {
			c = mix(vec3(0.27, 0.265, 0.25), vec3(0.36, 0.35, 0.33), g.g) * (0.78 + 0.44 * n.g) * (0.86 + 0.28 * f.r); bump = f.r * 0.5;
			float joint = 1.0 - smoothstep(0.012, 0.03 + fwidth(along), abs(fract(along / 4.5) - 0.5) * 4.5); c *= 1.0 - 0.5 * joint * (1.0 - smoothstep(20.0, 60.0, length(VERTEX)));
		} else {
			c = mix(vec3(0.115, 0.115, 0.12), vec3(0.185, 0.18, 0.172), g.g) * (0.84 + 0.32 * n.g) * (0.66 + 0.68 * f.r); bump = f.r;
			float lane = half_w > 2.6 ? half_w * 0.5 : 0.0, from = abs(ax - lane);
			float track = smoothstep(0.42, 0.10, abs(from - 0.75)); c *= 1.0 - 0.13 * track; rough = 0.86 - 0.16 * track; c *= 1.0 - 0.13 * smoothstep(0.35, 0.05, from + (n.g - 0.5) * 0.3);          // polished wheel tracks, oil between them
			if (d0 > 0.80) {                                                                                                                 // a mended piece, its edges worn round
				vec2 q = vec2(x - (d1 - 0.5) * half_w * 1.3, fract(along / 7.3) * 7.3 - 3.6), s = vec2(0.45 + 0.8 * d2, 0.6 + 1.9 * dice(cell + 71.0)), m = max(abs(q) - s + 0.35, 0.0);
				float e = length(m) - 0.35 + (texture(detail, at * 0.16).g - 0.5) * 0.9 + (n.g - 0.5) * 0.28, in_ = smoothstep(0.05, -0.05, e);
				c = mix(c, vec3(0.088, 0.088, 0.092) * (0.72 + 0.56 * f.r), in_ * 0.72); c *= 1.0 - 0.22 * smoothstep(0.05, 0.0, abs(e)); rough = mix(rough, 0.78, in_);
			}
		}
		float old = smoothstep(0.50, 0.72, texture(detail, wp.xz * 0.0043 + 0.31).g + (kind > 2.5 ? 0.10 : 0.0)); crack = smoothstep(0.30, 1.0, crack) * mix(0.15, 1.0, old);      // here and there a stretch nobody has mended
		c *= 1.0 - 0.30 * crack; bump -= crack * 0.7;
		if (kind > 2.5) {                                                                                                                    // a pothole now and then
			vec2 q = vec2(x - (d2 - 0.5) * half_w * 1.2, fract(along / 7.3) * 7.3 - 1.5 - 4.0 * d1); float r = length(q * vec2(1.0, 0.8)) + (n.g - 0.5) * 0.5, big = d0 < 0.10 ? 0.24 + 0.3 * d2 : 0.0;
			if (big > 0.0) { c = mix(c, dust * 0.8, smoothstep(big, big - 0.08, r)); c *= 1.0 - 0.4 * smoothstep(0.10, 0.0, abs(r - big)); }
		}
		if (kind < 3.5) {
			float w = max(fwidth(x), 0.01) * 0.7, wear = smoothstep(0.78, 0.40, f.r * 0.45 + n.g * 0.55) * 0.85;
			float dash = kind < 0.5 ? step(fract(along / 9.0), 0.36) : step(fract(along / 6.0), 0.5), mid = (1.0 - smoothstep(0.06, 0.06 + w, ax)) * dash;
			float edge = 1.0 - smoothstep(0.06, 0.06 + w, abs(ax - (half_w - 0.35)));
			c = mix(c, vec3(0.70, 0.69, 0.65) * (0.85 + 0.2 * f.r), max(mid, edge * step(kind, 1.5)) * wear * paint_);
		}
		float side = smoothstep(half_w - 0.75, half_w + 0.05, ax + (n.g - 0.5) * 1.1 + (f.r - 0.5) * 0.25);
		c = mix(c, dust, side); bump = mix(bump, f.a, side);                                                                                  // sand creeping in from the side
	}
	float ragged = half_w + 0.35 - ((n.g - 0.3) * 0.7 + f.r * 0.12);
	ALPHA = kind > 8.5 ? 1.0 : 1.0 - smoothstep(ragged - 0.12, ragged + 0.05, ax);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec4 plan = plan_ground(wp.xz); c = mix(c, plan.rgb, plan.a); EMISSION += plan.rgb * plan.a * 0.12;
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = 0.3;
	float amt = 1.0 - smoothstep(8.0, 30.0, length(VERTEX));
	vec3 gx = dFdx(VERTEX), gy = dFdy(VERTEX); vec2 gb = vec2(dFdx(bump), dFdy(bump));      // not inside the if: at its edge they are no numbers
	if (amt > 0.0 && kind != 11.0) {
		vec3 r1 = cross(gy, NORMAL), r2 = cross(NORMAL, gx); float det = dot(gx, r1);
		if (abs(det) > 0.0) NORMAL = normalize(mix(NORMAL, normalize(abs(det) * NORMAL - sign(det) * (gb.x * r1 + gb.y * r2) * 0.008), amt));
	}
	WEB_LIGHT(1.0, vec3(0.0));
}
