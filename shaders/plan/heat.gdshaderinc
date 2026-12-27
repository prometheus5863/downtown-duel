// The plan on the ground (terrain.gdshader, road.gdshader): how full it is, and tinted areas. Set by scripts/plan/crowd.gd and app.gd
global uniform sampler2D plan_heat : filter_linear, repeat_disable;      // one texel per m2: r now (or r mean, g highest, b seconds above the limit, a person seconds)
global uniform sampler2D plan_marks : filter_nearest, repeat_disable;    // half-metre cells: r place, g arrival point, b area
global uniform sampler2D plan_ways : filter_linear, repeat_disable;      // the same cells: b kept free for ambulances
global uniform vec4 plan_box;                                            // corner x, z; size (0 = no plan); how strongly areas are tinted
// In the browser version (scripts/plan/replay.gd, crowd_gl.gd) these are bytes: people per m2 / 12, seconds and person seconds as logarithms
global uniform vec4 plan_show;                                           // mode 0 off, 1 now, 2 highest, 3 time above the limit, 4 how many passed; the limit; strength; 1 = ambulance ways too (when walking; from above they are drawn as lines)
vec3 plan_band(float d) {                                                // people per m2, the colours of the legend (scripts/plan/look.gd BANDS)
	return d < 1.0 ? vec3(0.468, 0.665, 0.939) : (d < 2.0 ? vec3(0.144, 0.407, 0.880) : (d < 3.0 ? vec3(0.888, 0.571, 0.058) : (d < 4.0 ? vec3(0.880, 0.254, 0.014) : (d < 5.0 ? vec3(0.672, 0.028, 0.020) : vec3(0.147, 0.003, 0.112)))));
}
vec4 plan_ground(vec2 w) {
	if (plan_box.z <= 0.0) return vec4(0.0);
	vec2 u = (w - plan_box.xy) / plan_box.z; vec4 o = vec4(0.0);
	if (any(lessThan(u, vec2(0.0))) || any(greaterThan(u, vec2(1.0)))) return o;
	if (plan_box.w > 0.0) {
		vec3 k = texture(plan_marks, u).rgb;
		if (k.r > 0.0) o = vec4(0.16, 0.42, 0.72, 0.30 * plan_box.w); else if (k.b > 0.0) o = vec4(0.95, 0.80, 0.40, 0.16 * plan_box.w);
	}
	if (plan_show.w > 0.0) {                                                                                             // striped like paint on a road, so that nobody takes it for a crowd
		float k = texture(plan_ways, u).b, s = abs(fract((w.x + w.y) * 0.36) - 0.5) * 4.0 - 1.0, e = max(fwidth(k), 0.02);
		o = mix(o, mix(vec4(0.85, 0.80, 0.76, 0.34), vec4(0.62, 0.02, 0.02, 0.62), smoothstep(-0.12, 0.12, s)), smoothstep(0.5 - e, 0.5 + e, k));
	}
	int mode = int(plan_show.x + 0.5);
	if (mode == 0) return o;
	vec4 h = texture(plan_heat, u); vec4 c = vec4(0.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	h = vec4(h.rg * 12.0, exp2(h.b * 13.0) - 1.0, (exp2(h.a * 9.0) - 1.0) * 20.0);
#endif
	if (mode < 3) { float d = mode == 1 ? h.r : h.g; c = vec4(mix(plan_band(d - 0.06), plan_band(d + 0.06), 0.5), smoothstep(0.12, 0.45, d)); }
	else if (mode == 3) { float s = h.b; c = vec4(s < 60.0 ? vec3(0.888, 0.571, 0.058) : (s < 300.0 ? vec3(0.880, 0.254, 0.014) : (s < 900.0 ? vec3(0.672, 0.028, 0.020) : vec3(0.147, 0.003, 0.112))), smoothstep(3.0, 10.0, s)); }
	else { float f = log2(1.0 + h.a / 20.0) / 9.0; c = vec4(mix(vec3(0.60, 0.80, 0.93), vec3(0.01, 0.06, 0.25), clamp(f, 0.0, 1.0)), smoothstep(0.02, 0.12, f)); }
	float k = c.a * plan_show.z; o.rgb = mix(o.rgb, c.rgb, k / max(k + o.a * (1.0 - k), 0.001)); o.a = k + o.a * (1.0 - k);
	return o;
}
