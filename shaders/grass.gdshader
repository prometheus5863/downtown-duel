shader_type spatial;
// Grass tufts in one MultiMesh that follows the camera: every tuft wraps around it on a fixed world grid, so
// the field looks endless and stays put. The splat map decides where grass grows (not on roads, floors, water).
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D land : filter_linear, repeat_disable;
uniform float splat_size = 1200.0;
uniform float field = 60.0;              // side of the square that follows the camera (m)
uniform vec3 player_pos = vec3(0.0);
varying float tip;
varying float tone;
varying float lush;

void vertex() {
	vec2 home = MODEL_MATRIX[3].xz;
	vec2 at = home + floor((CAMERA_POSITION_WORLD.xz - home) / field + 0.5) * field;
	vec4 s = textureLod(splat, at / splat_size + 0.5, 0.0);
	vec4 l = textureLod(land, at / splat_size + 0.5, 0.0);
	float patches = textureLod(detail, at * 0.011, 0.0).a;
	float clump = textureLod(detail, at * 0.06, 0.0).b;
	float grow = 1.0 - smoothstep(0.02, 0.3, max(max(s.r, l.g * 0.6), max(s.g, s.b)));
	grow *= smoothstep(0.22, 0.5, clump + s.a * 0.3);
	grow *= 1.0 - smoothstep(field * 0.34, field * 0.49, distance(at, CAMERA_POSITION_WORLD.xz));
	tip = UV.y;
	tone = patches + (0.55 - l.r) * 1.1;
	lush = max(s.a, l.a * 0.6);
	vec3 v = mat3(MODEL_MATRIX) * VERTEX * grow * (0.75 + clump * 0.6 + s.a * 0.4);
	float gust = textureLod(detail, at * 0.02 + TIME * vec2(0.035, 0.02), 0.0).a - 0.4;
	v.xz += vec2(0.8, 0.5) * (gust * 0.55 + sin(TIME * 2.6 + at.x * 1.7 + at.y) * 0.04) * tip * tip * grow;
	vec2 away = at - player_pos.xz;
	float push = (1.0 - smoothstep(0.2, 1.1, length(away))) * tip;
	v.xz += normalize(away + 0.001) * push * 0.45;
	v.y *= 1.0 - push * 0.5;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at.x + v.x, v.y + l.b * 63.75 - 0.05 * step(0.001, l.b), at.y + v.z, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));   // lit like the ground: no dark blades
}

void fragment() {
	vec3 c = mix(vec3(0.13, 0.19, 0.05), vec3(0.28, 0.30, 0.10), tone);
	c = mix(c, vec3(0.065, 0.14, 0.04), lush * 0.75);
	ALBEDO = c * mix(0.45, 1.55, tip);
	ROUGHNESS = 0.9;
	AO = mix(0.4, 1.0, tip);
	BACKLIGHT = c * tip * 0.8;            // light shining through the blades
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
