shader_type sky;
// Winter sky of the Tarai: pale haze on the horizon, thin clouds, sun with a wide warm halo, stars at night.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 top_c = vec3(0.20, 0.38, 0.66);
uniform vec3 low_c = vec3(0.70, 0.765, 0.82);
uniform float day = 1.0;
uniform float clouds = 0.35;
void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 c = mix(low_c, top_c, 1.0 - exp(-h * 3.4));
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	vec3 sun = LIGHT0_COLOR * day;
	c += sun * (0.10 * pow(s, 6.0) + 0.18 * pow(s, 60.0));
	if (EYEDIR.y > 0.01) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.12);
		float a = texture(detail, p * 0.055 + TIME * 0.0002).g, b = texture(detail, p * 0.21 + 0.3 + TIME * 0.0004).g, w = texture(detail, p * vec2(0.6, 0.35)).r;
		float n = a * 0.62 + b * 0.28 + w * 0.10, m = smoothstep(1.0 - clouds * 1.15, 1.35 - clouds, n + 0.12) * smoothstep(0.02, 0.22, EYEDIR.y);
		vec3 lit = mix(low_c * 0.95, vec3(1.0) * max(day, 0.05), 0.55 + 0.4 * pow(s, 3.0));
		c = mix(c, lit, m * 0.75);
		if (day < 0.3) { vec2 q = EYEDIR.xz / (0.3 + EYEDIR.y) * 90.0, i = floor(q); float r = fract(sin(dot(i, vec2(12.9898, 78.233))) * 43758.5453); c += step(0.985, r) * smoothstep(0.35, 0.05, length(fract(q) - 0.5)) * (1.0 - day * 3.3) * (1.0 - m) * 0.7; }
	}
	if (!AT_CUBEMAP_PASS) c += sun * smoothstep(0.99992, 0.99997, s) * 12.0;
	if (EYEDIR.y < 0.0) c = mix(low_c, low_c * vec3(0.45, 0.42, 0.36), smoothstep(0.0, -0.3, EYEDIR.y));
	COLOR = c;
}
