// The light of the browser version (Godot's Compatibility renderer). Godot's own light takes a browser one to two seconds to prepare for every
// single material, this one a tenth: one sun, the sky, light thrown back by the ground, haze, and shadows from a picture of the town as the sun
// sees it (scripts/twin/shade.gd). Every material of the town ends its fragment() with WEB_LIGHT(ao, back); on Windows that is nothing.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define WEB
#define LIN(c) web_lin(c)
#include "res://shaders/twin/web_tone.gdshaderinc"
render_mode unshaded, fog_disabled;
global uniform vec4 web_sun;                                             // towards the sun; how strong its shadows are
global uniform vec4 web_warm;                                            // its colour and strength
global uniform vec4 web_sky;                                             // light from above
global uniform vec4 web_low;                                             // light from below
global uniform vec4 web_haze;                                            // colour of the distance; how much of it per metre
global uniform vec4 web_box;                                             // the shadow picture: its corner x, z, metres along a side, texels along a side
global uniform vec4 web_cast;                                            // metres a shadow moves per metre of height x, z; lowest height; range of heights
global uniform sampler2D web_shade : filter_nearest, repeat_disable;     // height of the highest thing on the way to the sun, r = coarse (64 steps), g = fine
float web_high(ivec2 c) { vec2 t = max(texelFetch(web_shade, c, 0).rg - 0.3, 0.0) / 0.7; return (floor(t.r * 64.0) + t.g) / 64.0; }
float web_lit(vec3 w) {                                                  // 1 = the sun gets there, 0 = in the shade
	if (web_box.z <= 0.0) return 1.0;
	vec2 u = (w.xz + web_cast.xy * (w.y - web_cast.z) - web_box.xy) / web_box.z, e = abs(u - 0.5) * 2.0;
	float rim = max(e.x, e.y); if (rim > 0.995) return 1.0;
	vec2 p = u * web_box.w - 0.5, i = floor(p), f = p - i; ivec2 c = ivec2(i); float h = (w.y - web_cast.z) / web_cast.w;
	vec4 q = step(vec4(web_high(c), web_high(c + ivec2(1, 0)), web_high(c + ivec2(0, 1)), web_high(c + ivec2(1, 1))), vec4(h));
	return mix(1.0, mix(mix(q.x, q.y, f.x), mix(q.z, q.w, f.x), f.y), web_sun.w * (1.0 - smoothstep(0.85, 0.99, rim)));
}
vec3 web_light(vec3 c, vec3 n, vec3 v, vec3 w, float dist, float ao, vec3 back, vec3 shine, float rough, float metal, float spec) {
	float d = dot(n, web_sun.xyz), l = web_lit(w + (back.g > 0.0 ? web_sun.xyz * 1.2 : n * 0.12)); if (back.g > 0.0) l = 0.4 + 0.6 * l;     // the sun gets some way through leaves
	vec3 r = c * (web_warm.rgb * max(d, 0.0) * l + mix(web_low.rgb, web_sky.rgb, n.y * 0.5 + 0.5) * ao) + back * web_warm.rgb * max(-d, 0.0) * l;
	float f = 0.16 * spec * spec, g = 1.0 - max(dot(n, v), 0.0); f += (1.0 - rough) * (1.0 - f) * g * g * g * g * g;       // the sky in panes and paint
	r = mix(r, vec3(0.0), metal) + mix(vec3(f), c, metal) * mix(web_low.rgb, web_haze.rgb, smoothstep(-0.2, 0.3, reflect(-v, n).y)) * ao;
	return web_tone(mix(web_haze.rgb, r + shine, exp(-dist * web_haze.w)));
}
#define WEB_LIGHT(ao, back) ALBEDO = web_light(ALBEDO, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), mat3(INV_VIEW_MATRIX) * VIEW, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, length(VERTEX), ao, back, EMISSION, ROUGHNESS, METALLIC, SPECULAR)
#else
#define LIN(c) (c)
#define WEB_LIGHT(ao, back)
#endif
