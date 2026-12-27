// The ground under a point: the same smooth surface as geo.gd height()
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform vec3 height_at;                                                  // first sample x, z; metres between two
float height(vec2 w) {
	vec2 p = clamp((w - height_at.xy) / height_at.z, vec2(1.0), vec2(textureSize(height_map, 0)) - 2.001), i = floor(p + 0.5), a = p - i;
	vec2 l = 0.5 * (0.5 - a) * (0.5 - a), r = 0.5 * (0.5 + a) * (0.5 + a), m = 1.0 - l - r; ivec2 c = ivec2(i); float s = 0.0;
	for (int y = -1; y <= 1; y++) s += (y < 0 ? l.y : (y > 0 ? r.y : m.y)) * (l.x * texelFetch(height_map, c + ivec2(-1, y), 0).r + m.x * texelFetch(height_map, c + ivec2(0, y), 0).r + r.x * texelFetch(height_map, c + ivec2(1, y), 0).r);
	return s;
}
