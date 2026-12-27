shader_type spatial;
#include "res://shaders/twin/web.gdshaderinc"
// Rooms and furniture. COLOR = paint (sRGB), a * 20 = what it is made of (scripts/twin/kit.gd), UV = metres.
#include "goods.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec4 col;
void vertex() { col = COLOR; }
void fragment() {
	int p = int(col.a * 20.0 + 0.5); vec3 c = pow(max(col.rgb, 0.0), vec3(2.2)), e = vec3(0.0); vec2 u = UV; float dist = length(VERTEX);
	float n = texture(detail, u * 0.9).r, n2 = texture(detail, u * 0.13).g, rough = 0.9, metal = 0.0, ao = 0.55, spec = 0.3;
	vec2 w = fwidth(u); float px = max(w.x, w.y);
	if (p >= 19) {
		c *= (0.93 + 0.12 * n) * (0.90 + 0.18 * n2);
		if (p == 20) { float dado = 1.0 - smoothstep(1.05 - px, 1.05 + px, u.y); c = mix(c, c * vec3(0.50, 0.58, 0.60), dado); c *= 1.0 - 0.4 * (1.0 - smoothstep(0.0, 0.012 + px, abs(u.y - 1.05))); c *= 1.0 - 0.45 * (1.0 - smoothstep(0.08, 0.10, u.y)); c *= mix(0.62, 1.0, smoothstep(0.0, 0.7, u.y) * smoothstep(3.0, 2.4, u.y)); }
	} else if (p == 18) {                       // glazed tiles
		vec2 f = abs(fract(u / 0.6) - 0.5); float g = smoothstep(0.492 - px, 0.492, max(f.x, f.y)) * (1.0 - smoothstep(0.02, 0.10, px)); c *= 0.88 + 0.12 * h2(floor(u / 0.6)) + 0.10 * n2; c = mix(c, c * 0.45, g); rough = 0.22 + 0.2 * n; spec = 0.5;
	} else if (p == 17) { c *= (0.78 + 0.3 * n2) * (0.9 + 0.2 * n); rough = 0.45 + 0.3 * n; }
	else if (p == 16) { float g = texture(detail, vec2(u.x * 0.35, u.y * 5.0)).r; c *= 0.70 + 0.5 * g; rough = 0.55; }
	else if (p == 15) { float g = sin(u.x * 700.0) * sin(u.y * 700.0) * (1.0 - smoothstep(0.0005, 0.003, px)); c *= 0.86 + 0.18 * n + 0.08 * g; rough = 1.0; }
	else if (p == 14) { c *= 0.92 + 0.1 * n2; rough = 0.38; metal = 0.25; spec = 0.5; }
	else if (p == 13) { c *= 0.9 + 0.15 * n; rough = 0.24; metal = 0.9; }
	else if (p == 12) { c = shelves(u, floor(col.r * 255.0 + 0.5), dist); rough = 0.7; }
	else if (p == 11) { e = c * 2.6; }
	else if (p == 10) { vec2 q = floor(u * 9.0); e = 0.35 * mix(vec3(0.10, 0.25, 0.55), vec3(0.75, 0.55, 0.30), h2(q + floor(TIME * 0.7))) * (0.6 + 0.4 * sin(TIME * 7.0 + u.x * 3.0)); c = vec3(0.01); rough = 0.1; }
	else if (p == 9) { rough = 0.35; spec = 0.5; }
	else if (p == 7) { c *= 0.6 + 0.9 * step(0.72, texture(detail, u * 6.0).r) + 0.3 * n; rough = 0.2; spec = 0.5; }
	else if (p == 6) { c *= 0.85 + 0.25 * n; rough = 0.5; }
	else if (p == 5) { vec2 q = u * 5.0; c = mix(c, vec3(0.75, 0.70, 0.6), step(0.5, h2(floor(q * 1.3)))) * (0.7 + 0.5 * n2); rough = 0.4; }
	else if (p == 4) { vec2 q = fract(u / 0.16) - 0.5; float d = length(q); c = mix(c, vec3(0.80, 0.74, 0.62), (1.0 - smoothstep(0.18, 0.18 + px * 8.0, abs(d - 0.24))) * 0.0 + (1.0 - smoothstep(0.20, 0.22 + px * 6.0, d)) * 0.7); c *= 0.88 + 0.2 * n; rough = 1.0; }
	else if (p == 3) { vec2 q = abs(fract(u / 0.045) - 0.5); c *= 0.55 + 0.6 * smoothstep(0.1, 0.4, max(q.x, q.y)) * (1.0 - smoothstep(0.01, 0.05, px)) + 0.3 * smoothstep(0.01, 0.05, px); rough = 1.0; }
	else { c *= 0.85 + 0.25 * n; }
	ALBEDO = c; EMISSION = e; ROUGHNESS = rough; METALLIC = metal; SPECULAR = spec; AO = ao; AO_LIGHT_AFFECT = 0.0;
	WEB_LIGHT(1.0, vec3(0.0));
}
