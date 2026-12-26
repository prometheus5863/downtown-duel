shader_type spatial;
// Cows, buffaloes, goats, dogs (scripts/twin/animal.gd). UV = pivot (z, y) of a leg, UV2 = (phase, part: 0 body, 1 leg, 2 tail), COLOR.rgb = tint,
// COLOR.a = how much a vertex follows the head.
render_mode cull_back;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
instance uniform vec4 coat : source_color = vec4(0.7, 0.66, 0.6, 0.0);        // a = share of the second colour
instance uniform vec4 coat2 : source_color = vec4(0.2, 0.13, 0.09, 1.0);
instance uniform vec4 pose = vec4(0.0, 0.0, 0.0, 0.0);                         // step (radians, runs while walking), stride, head down, lying
instance uniform vec4 neck = vec4(0.6, 1.0, 0.55, 0.3);                        // pivot z, y; how far the body sinks when lying; seed
varying vec3 obj;

void vertex() {
	vec3 v = VERTEX;
	obj = v;
	float t = TIME + neck.w * 40.0;
	// head: down to the grass, small nods
	float w = COLOR.a;
	float a = w * (pose.z + sin(t * 1.3) * 0.04 + (pose.z > 0.4 ? sin(t * 3.1) * 0.05 : 0.0));
	if (w > 0.0) {
		vec2 q = vec2(v.z - neck.x, v.y - neck.y);
		v.z = neck.x + q.x * cos(a) + q.y * sin(a);
		v.y = neck.y - q.x * sin(a) + q.y * cos(a);
		v.x += w * sin(t * 0.37) * 0.10 * (v.z - neck.x + 0.3);
	}
	if (UV2.y > 0.5 && UV2.y < 1.5) {                       // legs
		float s = sin(pose.x + UV2.x * 6.2832) * pose.y;
		float down = UV.y - v.y;
		float knee = max(cos(pose.x + UV2.x * 6.2832), 0.0) * pose.y;
		v.z += s * down;
		v.y += knee * down * 0.22;
		if (pose.w > 0.0) {                                // folded under the body
			v.y = mix(v.y, neck.z + 0.03 + v.y * 0.16, pose.w);
			v.z = mix(v.z, UV.x + (UV.x > 0.0 ? 1.0 : -0.3) * down * 0.45, pose.w);
			v.x *= 1.0 + 0.25 * pose.w;
		}
	} else if (UV2.y > 1.5) {                              // tail
		float down = max(UV.y - v.y, 0.0);
		v.x += sin(t * 2.1 + down * 2.0) * down * 0.22;
		v.z += sin(t * 1.4) * down * 0.06;
	}
	v.y -= neck.z * pose.w;
	VERTEX = v;
}

void fragment() {
	// patches: a few soft waves, different on every animal
	vec3 p = obj * 5.2 / max(neck.y, 0.4) + neck.w * 23.0;
	float n = sin(p.z + 1.3 * sin(p.y * 0.8)) * sin(p.y * 1.3 + 1.1 * sin(p.x * 1.4 + p.z * 0.7)) + 0.35 * sin(p.x * 2.3 + p.z * 1.7) + 0.16 * (texture(detail, obj.zy * 2.0).r - 0.5);
	float patches = smoothstep(-0.05, 0.05, n - mix(1.0, -0.6, coat.a)) * step(0.001, coat.a);
	vec3 c = mix(coat.rgb, coat2.rgb, patches) * COLOR.rgb;
	float hair = texture(detail, obj.zy * vec2(9.0, 3.0)).r;
	ALBEDO = c * (0.80 + 0.34 * hair);
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
}
