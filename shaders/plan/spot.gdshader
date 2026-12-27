shader_type spatial;
render_mode cull_disabled, depth_draw_never, skip_vertex_transform;
// The soft shadow under everybody in the browser version (crowd_gl.gd): one sheet a person, stretched away from the sun as far as a shadow is long
#include "res://shaders/twin/web.gdshaderinc"
#ifndef WEB
global uniform vec4 web_cast; global uniform vec4 web_sun;
#endif
#include "res://shaders/plan/film.gdshaderinc"
#include "res://shaders/plan/height.gdshaderinc"
varying vec2 q; varying float weak;
void vertex() {
	vec4 m0 = made(INSTANCE_ID, 0), m1 = made(INSTANCE_ID, 1); Now a = now(INSTANCE_ID, m1.z);
	if (a.here) {
		float d = distance(CAMERA_POSITION_WORLD, vec3(a.p.x, height(a.p), a.p.y)), size = m0.x * clamp(d * plan_crowd.z / 420.0, 1.0, 2.4), l = min(length(web_cast.xy), 3.0) * 1.65 * size + 0.3;
		vec2 along = normalize(web_cast.xy + vec2(0.0001, 0.0)), w = a.p + along * ((VERTEX.y * 0.5 + 0.5) * l - 0.15) + vec2(-along.y, along.x) * VERTEX.x * 0.27 * size;
		q = VERTEX.xy; weak = clamp(1.6 / max(l, 1.6), 0.4, 1.0) * web_sun.w; VERTEX = (VIEW_MATRIX * vec4(w.x, height(w) + 0.12 + clamp(d * 0.0018, 0.0, 2.6), w.y, 1.0)).xyz; NORMAL = vec3(0.0, 0.0, 1.0);
	} else { VERTEX = vec3(0.0); NORMAL = vec3(0.0, 0.0, 1.0); }
}
void fragment() {
	float y = q.y * 0.5 + 0.5, r = 1.0 - smoothstep(0.35, 1.0, length(vec2(q.x * mix(1.0, 1.25, y), max(abs(q.y) - 0.55, 0.0) / 0.45)));
	ALBEDO = vec3(0.02, 0.022, 0.03); ALPHA = r * weak * mix(0.62, 0.30, y);
}
