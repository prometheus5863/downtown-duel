shader_type canvas_item;
render_mode blend_add, unshaded;
// How full it is at this moment, for the ground colours of the browser version (crowd_gl.gd): one pixel is one square metre, everybody adds a tent four
// metres wide, the same as seen.txt. Twelve people per m2 are full red; a little noise in the last digit, so that nothing is lost in rounding.
#include "res://shaders/plan/film.gdshaderinc"
varying vec2 q;
void vertex() {
	Now a = now(INSTANCE_ID, made(INSTANCE_ID, 1).z); q = VERTEX * 2.0; VERTEX = a.here ? a.p - plan_crowd.xy + q : vec2(-50.0);
}
void fragment() {
	vec2 t = max(2.0 - abs(q), vec2(0.0)); float n = fract(sin(dot(FRAGCOORD.xy + q, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	COLOR = vec4(t.x * t.y / 192.0 + n / 255.0, 0.0, 0.0, 1.0);
}
