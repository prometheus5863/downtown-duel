// The recorded crowd in the browser version (scripts/plan/crowd_gl.gd): the same as film.txt and draw.txt, but every point of every figure looks its
// person up by itself. The film is a picture of 2048 points a row: 32 people with 64 moments each; upper half = x, z (1/16 m, low bytes), direction,
// place in the step; lower half = x, z (high bytes), what they are doing, how full it is around them.
global uniform vec4 plan_film;                                           // moment, how far to the next one (0..1), seconds between two, clock
global uniform vec4 plan_crowd;                                          // corner x, z; how much larger things far away look (field of view); mode
uniform sampler2D film : filter_nearest, repeat_disable;
uniform sampler2D folk : filter_nearest, repeat_disable;                 // two points a person: size, liking, speed on the spot, beginning; clothes, sort, step, outfit
uniform sampler2D turn : filter_nearest, repeat_disable;                 // whose turn it is: the numbers of the people, list after list
uniform int first = 0;                                                   // where the list of this mesh begins
struct Now { vec2 p; float speed; float face; float phase; float full; int state; bool here; };
int person(int i) { i += first; return int(texelFetch(turn, ivec2(i & 255, i >> 8), 0).r + 0.5); }
vec4 made(int i, int k) { return texelFetch(folk, ivec2((i & 255) * 2 + k, i >> 8), 0); }
bool walks(int s) { return s == 1 || s == 2 || s == 3 || s == 5; }
Now now(int i, float stride) {
	int half_ = textureSize(film, 0).y >> 1; ivec2 c = ivec2((i & 31) * 64 + int(plan_film.x), i >> 5), n = c + ivec2(1, 0), h = ivec2(0, half_);
	ivec4 la = ivec4(texelFetch(film, c, 0) * 255.0 + 0.5), ha = ivec4(texelFetch(film, c + h, 0) * 255.0 + 0.5);
	ivec4 lb = ivec4(texelFetch(film, n, 0) * 255.0 + 0.5), hb = ivec4(texelFetch(film, n + h, 0) * 255.0 + 0.5);
	bool a = walks(ha.z & 7), b = walks(hb.z & 7); float k = plan_film.y; Now o; o.here = a && b ? true : (a ? k < 0.5 : (b ? k >= 0.5 : false));
	if (!a) { la = lb; ha = hb; } if (!b) { lb = la; hb = ha; }
	vec2 p = vec2(ivec2(la.x | (ha.x << 8), la.y | (ha.y << 8))) * 0.0625, q = vec2(ivec2(lb.x | (hb.x << 8), lb.y | (hb.y << 8))) * 0.0625;
	float l = distance(p, q), f0 = float(la.z) / 256.0, f1 = float(lb.z) / 256.0, p0 = float(la.w) / 256.0, d = float(lb.w) / 256.0 - p0;
	o.p = mix(p, q, k) + plan_crowd.xy; o.speed = l / plan_film.z; f1 -= round(f1 - f0); o.face = mix(f0, f1, k) * 6.283185;
	o.phase = p0 + k * (d + round(l / stride - d)); o.state = (k < 0.5 ? ha.z : hb.z) & 7; o.full = mix(float(ha.w), float(hb.w), k) / 32.0;
	return o;
}
