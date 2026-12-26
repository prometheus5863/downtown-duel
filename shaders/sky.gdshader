shader_type sky;
// Late-afternoon sky: gradient, warm haze around the sun, noise clouds lit from the sun's side.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.17, 0.40, 0.68);
uniform vec3 horizon : source_color = vec3(0.86, 0.79, 0.68);
uniform vec3 ground : source_color = vec3(0.74, 0.67, 0.59);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.90, 0.78);
uniform vec3 cloud_dark : source_color = vec3(0.52, 0.52, 0.60);
uniform float cover : hint_range(0.0, 1.0) = 0.52;

// Skyline of a mountain range at azimuth a (0 = north): straight-flanked summits of mixed size, roughened by noise.
float tri(float x, float seed) {
	float i = floor(x), f = x - i;
	float h0 = fract(sin((i + seed) * 91.7) * 437.5), h1 = fract(sin((i + 1.0 + seed) * 91.7) * 437.5);
	return max(h0 * (1.0 - f * 1.5), h1 * (1.0 - (1.0 - f) * 1.5));
}
float skyline(float a, float seed, float freq) {
	float h = max(tri(a * freq, seed), tri(a * freq * 1.7 + 0.4, seed + 7.0) * 0.8);
	return max(h, tri(a * freq * 4.3, seed + 3.0) * 0.45) + tri(a * freq * 13.0, seed + 5.0) * 0.09;
}

void sky() {
	float up = EYEDIR.y;
	vec3 c = mix(horizon, zenith, pow(clamp(up, 0.0, 1.0), 0.45));
	float sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += LIGHT0_COLOR * (pow(sun, 6.0) * 0.22 + pow(sun, 90.0) * 0.5);
	if (up > 0.015) {
		vec2 p = EYEDIR.xz / (up + 0.12);
		float base = textureLod(detail, p * 0.045, 0.0).a * 0.72 + textureLod(detail, p * 0.16 + 0.3, 0.0).a * 0.28;
		float d = smoothstep(cover, cover + 0.24, base);
		float lit = clamp((base - textureLod(detail, (p + LIGHT0_DIRECTION.xz * 0.35) * 0.045, 0.0).a) * 2.2 + 0.6, 0.0, 1.0);
		vec3 cl = mix(cloud_dark, cloud_lit, lit) + LIGHT0_COLOR * pow(sun, 10.0) * 0.4;
		c = mix(c, cl, d * smoothstep(0.015, 0.2, up) * 0.92);
	}
	// the Kumaon hills to the north, and behind them the snow peaks (Trishul, Nanda Devi) seen from Nainital
	float a = atan(EYEDIR.x, -EYEDIR.z);
	float north = smoothstep(1.75, 0.9, abs(a));
	if (north > 0.0 && up < 0.2) {
		float peaks = (0.03 + 0.125 * skyline(a, 2.0, 4.0)) * north;
		float slope = skyline(a + 0.012, 2.0, 4.0) - skyline(a - 0.012, 2.0, 4.0);
		float rock = textureLod(detail, vec2(a * 2.6 + up * 3.0, up * 6.5 - a), 0.0).b;
		vec3 snow = mix(vec3(0.62, 0.68, 0.80), vec3(1.0, 0.94, 0.86), smoothstep(-0.06, 0.06, slope + (rock - 0.5) * 0.12));
		snow = mix(snow, vec3(0.45, 0.50, 0.60), smoothstep(0.55, 0.8, rock) * 0.45);
		c = mix(c, mix(snow, horizon, smoothstep(0.09, 0.015, up) * 0.8), smoothstep(peaks + 0.0015, peaks - 0.0015, up) * 0.9);
		float far_h = (0.022 + 0.042 * skyline(a, 11.0, 5.0)) * north;
		c = mix(c, mix(vec3(0.42, 0.50, 0.58), horizon, 0.35), smoothstep(far_h + 0.0015, far_h - 0.0015, up));
		float near_h = (0.008 + 0.03 * skyline(a, 23.0, 7.0)) * north;
		c = mix(c, mix(vec3(0.33, 0.40, 0.38), horizon, 0.3), smoothstep(near_h + 0.0015, near_h - 0.0015, up));
	}
	c = mix(c, ground, smoothstep(0.0, -0.03, up));
	if (LIGHT0_ENABLED && !AT_CUBEMAP_PASS) {
		c += LIGHT0_COLOR * smoothstep(0.99985, 0.99995, sun) * 12.0;
	}
	COLOR = c;
}
