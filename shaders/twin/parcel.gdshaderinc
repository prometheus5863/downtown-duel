// Field plots: the plain is cut into strips that follow the streets around them. The same sums as geo.gd parcel().
uniform sampler2D dirs : filter_nearest, repeat_disable;
uint mixh(uint a, uint b, uint c) { uint h = a * 374761393u + b * 668265263u + c * 2246822519u; h = (h ^ (h >> 13u)) * 1274126177u; return h ^ (h >> 16u); }
float unit(uint h, uint s) { return float((h >> s) & 255u) / 255.0; }
// edge = metres to the border of the plot, uv = metres inside it, centre = its middle on the map
void parcel(vec2 p, vec2 corner, out float edge, out vec2 uv, out vec2 centre, out uint id) {
	ivec2 b = ivec2(floor((p - corner) / 512.0));
	uint hb = mixh(uint(b.x), uint(b.y), 7u);
	float a = radians(floor(texelFetch(dirs, b, 0).r * 255.0 + 0.5) + ((hb & 1u) == 1u ? 90.0 : 0.0));
	vec2 o = corner + (vec2(b) + 0.5) * 512.0, x = vec2(cos(a), sin(a)), y = vec2(-x.y, x.x), q = vec2(dot(p - o, x), dot(p - o, y));
	float w = 20.0 + 18.0 * unit(hb, 1u), l = 52.0 + 60.0 * unit(hb, 9u), row = floor(q.y / w);
	uint hr = mixh(uint(int(row)), hb, 11u);
	float off = unit(hr, 0u) * l, c = floor((q.x + off) / l);
	id = mixh(uint(int(row)), uint(int(c)), hb);
	uv = vec2(q.x + off - c * l, q.y - row * w);
	edge = min(min(uv.x, l - uv.x), min(uv.y, w - uv.y));
	vec2 m = vec2((c + 0.5) * l - off, (row + 0.5) * w);
	centre = o + x * m.x + y * m.y;
	vec2 bb = p - o; edge = min(edge, 256.0 - max(abs(bb.x), abs(bb.y)));
}
// 0 ploughed, 1 ripe paddy, 2 low green crop, 3 sugarcane, 4 stubble: read from the satellite colour of late October
int crop_of(vec3 s, uint id) {
	float g = (s.g - 0.5 * (s.r + s.b)) / (s.r + s.g + s.b + 0.0001), r = unit(id, 0u);
	if (g > 0.30) return r < 0.45 ? 3 : 2;
	if (g > 0.17) return r < 0.5 ? 2 : (r < 0.85 ? 1 : 3);
	if (g > 0.07) return r < 0.5 ? 1 : (r < 0.8 ? 4 : 0);
	return r < 0.6 ? 0 : 4;
}
