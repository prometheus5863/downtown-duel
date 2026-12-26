// Shared by the shop fronts seen from the street (facade) and the rooms you walk into (inside).
float h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
// goods on shelves: rows of tins, packets and sacks. p = metres along the shelf and above the floor
vec3 shelves(vec2 p, float s, float dist) {
	float row = floor(p.y / 0.34), fy = p.y - row * 0.34, rh = h2(vec2(row, s)), w = 0.07 + 0.15 * h2(vec2(row, s + 1.0));
	float it = floor(p.x / w), fx = fract(p.x / w), a = h2(vec2(it, row + s * 7.0)), b = h2(vec2(it + 3.0, row + s)), tall = 0.16 + 0.13 * b;
	vec3 hue = a < 0.22 ? vec3(0.50, 0.10, 0.07) : a < 0.40 ? vec3(0.60, 0.42, 0.10) : a < 0.55 ? vec3(0.12, 0.26, 0.12) : a < 0.68 ? vec3(0.10, 0.17, 0.36) : a < 0.86 ? vec3(0.55, 0.52, 0.46) : vec3(0.34, 0.22, 0.12);
	hue *= 0.65 + 0.5 * h2(vec2(floor(it / 5.0), row)); hue = mix(hue, vec3(0.62, 0.60, 0.55), 0.5 * step(0.55, fract(fy * 9.0 + b)) * step(0.4, b));
	float body = step(0.08, fx) * step(fx, 0.94) * step(0.03, fy) * step(fy, tall) * step(0.12, a + rh * 0.4);
	vec3 c = mix(vec3(0.085, 0.06, 0.04), hue, body); c = mix(c, vec3(0.30, 0.21, 0.13), step(fy, 0.03));
	return mix(c, vec3(0.26, 0.20, 0.14), smoothstep(25.0, 90.0, dist));
}
