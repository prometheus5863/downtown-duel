shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
#include "res://shaders/twin/web_tone.gdshaderinc"
// The sky of the browser version: one sheet behind everything, the same sums as sky.gdshader.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 top_c = vec3(0.20, 0.38, 0.66);
uniform vec3 low_c = vec3(0.70, 0.765, 0.82);
uniform float day = 1.0;
uniform float clouds = 0.35;
global uniform vec4 web_sun;
global uniform vec4 web_warm;
void vertex() { POSITION = vec4(VERTEX.xy, -0.999999, 1.0); }          // behind everything: this renderer counts depth from 1 (near) to -1
void fragment() {
	vec4 f = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0); vec3 e = normalize(mat3(INV_VIEW_MATRIX) * (f.xyz / f.w));
	vec3 c = mix(low_c, top_c, 1.0 - exp(-max(e.y, 0.0) * 3.4)); float s = max(dot(e, web_sun.xyz), 0.0); vec3 sun = web_warm.rgb * day * 0.55;
	c += sun * (0.10 * pow(s, 6.0) + 0.18 * pow(s, 60.0));
	if (e.y > 0.01) {
		vec2 p = e.xz / (e.y + 0.12); float a = texture(detail, p * 0.055).g, b = texture(detail, p * 0.21 + 0.3).g, w = texture(detail, p * vec2(0.6, 0.35)).r;
		float n = a * 0.62 + b * 0.28 + w * 0.10, m = smoothstep(1.0 - clouds * 1.15, 1.35 - clouds, n + 0.12) * smoothstep(0.02, 0.22, e.y);
		c = mix(c, mix(low_c * 0.95, vec3(1.0) * max(day, 0.05), 0.55 + 0.4 * pow(s, 3.0)), m * 0.75);
	}
	c += sun * smoothstep(0.99992, 0.99997, s) * 12.0;
	ALBEDO = web_tone(e.y < 0.0 ? mix(low_c, low_c * vec3(0.45, 0.42, 0.36), smoothstep(0.0, -0.3, e.y)) : c);
}
