shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// The shadow picture of the browser version (scripts/twin/shade.gd): every point goes where its shadow falls on the lowest level, the highest wins.
global uniform vec4 web_box;
global uniform vec4 web_cast;
varying float high;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; high = clamp((wp.y - web_cast.z) / web_cast.w, 0.0, 0.999);
	vec2 u = (wp.xz + web_cast.xy * (wp.y - web_cast.z) - web_box.xy) / web_box.z;
	POSITION = vec4(u.x * 2.0 - 1.0, 1.0 - u.y * 2.0, high, 1.0);
}
void fragment() {
	float k = high * 64.0;
	ALBEDO = vec3(0.3 + 0.7 * vec2((floor(k) + 0.5) / 64.0, fract(k)), 0.3);      // two digits; the renderer's way of storing colours is only exact above 0.3
}
