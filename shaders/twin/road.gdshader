shader_type spatial;
render_mode cull_disabled;
// Roads as ribbons. UV.x = metres from the middle, UV.y = metres along; UV2.x = half width; UV2.y = kind + paved * 32 + oneway * 64.
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += clamp(distance(wp, CAMERA_POSITION_WORLD) * 0.0016, 0.0, 2.5);       // stay above the coarser far ground
}
void fragment() {
	float code = UV2.y + 0.5; bool oneway = code > 64.0; code = mod(code, 64.0); bool paved = code > 32.0; float kind = floor(mod(code, 32.0));
	float half_w = UV2.x, x = UV.x, ax = abs(x);
	vec4 n = texture(detail, wp.xz * 0.35), g = texture(detail, wp.xz * 0.021), p = texture(detail, vec2(UV.x * 0.11, UV.y * 0.03));
	vec3 dust = mix(vec3(0.40, 0.33, 0.24), vec3(0.50, 0.43, 0.33), g.r) * (0.75 + 0.45 * n.r);
	vec3 c; float rough = 0.9;
	if (kind > 9.5 && kind < 10.5) { c = mix(vec3(0.24, 0.22, 0.20), vec3(0.44, 0.41, 0.38), n.a) * (0.6 + 0.6 * n.r); float sl = step(fract(UV.y / 0.65), 0.38) * step(ax, 1.35); c = mix(c, vec3(0.40, 0.385, 0.36) * (0.75 + 0.3 * n.r), sl * (1.0 - smoothstep(60.0, 160.0, length(VERTEX)))); }        // rail ballast
	else if (kind > 10.5 && kind < 11.5) { c = vec3(0.36, 0.33, 0.31) * (0.8 + 0.3 * n.r); rough = 0.35; }                                        // rails
	else if (kind > 12.5) {                                                                                                                    // canal between concrete edges
		float wet = 1.0 - smoothstep(half_w - 0.28, half_w - 0.22, ax);
		c = mix(vec3(0.42, 0.40, 0.36) * (0.8 + 0.3 * n.r), mix(vec3(0.06, 0.085, 0.07), vec3(0.10, 0.12, 0.09), g.r), wet); rough = mix(0.9, 0.06, wet);
	}
	else if (!paved) {
		float ruts = smoothstep(0.35, 0.0, abs(ax - 0.75)); c = mix(dust * 0.9, dust * 1.15, ruts);
		c = mix(c, vec3(0.24, 0.26, 0.10) * (0.7 + 0.5 * n.r), (1.0 - ruts) * smoothstep(0.45, 0.65, g.g) * step(6.5, kind));
	} else {
		vec3 tar = mix(vec3(0.13, 0.13, 0.135), vec3(0.22, 0.215, 0.21), g.g * 0.7 + p.r * 0.3) * (0.8 + 0.4 * n.r);
		tar = mix(tar, vec3(0.09, 0.09, 0.095) * (0.8 + 0.4 * n.r), smoothstep(0.60, 0.80, texture(detail, wp.xz * 0.034).g) * 0.35);                 // patches of fresh tar
		tar *= 1.0 - 0.25 * smoothstep(0.93, 0.99, texture(detail, wp.xz * 0.045).b) * step(2.5, kind);                    // cracks
		if (kind > 4.5 && fract(sin(dot(floor(wp.xz / 180.0), vec2(12.99, 78.23))) * 43758.5) > 0.5) tar = mix(vec3(0.36, 0.35, 0.33), vec3(0.45, 0.44, 0.41), g.r) * (0.8 + 0.35 * n.r);  // many lanes are concrete
		c = tar; rough = 0.85;
		float w = max(fwidth(x), 0.01) * 0.7, wear = smoothstep(0.75, 0.35, n.r) * 0.75;
		if (kind < 3.5) {
			float dash = kind < 0.5 ? step(fract(UV.y / 9.0), 0.36) : step(fract(UV.y / 6.0), 0.5);
			float mid = (1.0 - smoothstep(0.06, 0.06 + w, ax)) * dash;
			float edge = 1.0 - smoothstep(0.06, 0.06 + w, abs(ax - (half_w - 0.35)));
			c = mix(c, vec3(0.78, 0.77, 0.72), max(mid, edge * step(kind, 1.5)) * wear);
		}
		c = mix(c, dust, smoothstep(half_w - 0.7, half_w, ax + (n.r - 0.5) * 0.9 + (g.r - 0.5) * 0.7));                    // sand creeping in from the side
	}
	float ragged = half_w + 0.35 - (n.r * 0.5 + g.g * 0.4);
	ALPHA = kind > 9.5 ? 1.0 : 1.0 - smoothstep(ragged - 0.25, ragged + 0.05, ax);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = 0.3;
}
