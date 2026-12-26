shader_type sky;
// Late-afternoon sky: gradient, warm haze around the sun, noise clouds lit from the sun's side.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.17, 0.40, 0.68);
uniform vec3 horizon : source_color = vec3(0.86, 0.79, 0.68);
uniform vec3 ground : source_color = vec3(0.74, 0.67, 0.59);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.90, 0.78);
uniform vec3 cloud_dark : source_color = vec3(0.52, 0.52, 0.60);
uniform float cover : hint_range(0.0, 1.0) = 0.52;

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
	c = mix(c, ground, smoothstep(0.0, -0.03, up));
	if (LIGHT0_ENABLED && !AT_CUBEMAP_PASS) {
		c += LIGHT0_COLOR * smoothstep(0.99985, 0.99995, sun) * 12.0;
	}
	COLOR = c;
}
