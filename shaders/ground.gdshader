shader_type spatial;
// World ground: one plane, painted by the generated splat map (tools/gen_world.py -> assets/generated/splat.png):
//   R = dirt / road, G = cobblestone, B = paved (asphalt), A = lush (grove, moss). Nothing = meadow grass.
// Colour, roughness, normals and ambient occlusion all come from baked tileable noise (tools/make_noise_tex.py).
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat : filter_linear_mipmap, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D land : filter_linear, repeat_disable;   // R = wet climate, G = river gravel, B = height, A = forest
uniform float splat_size = 1200.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.65;   // how much paving is covered by puddles
varying vec3 wp;
varying vec3 wn;                                       // slope of the hills (terrain.gd); up on the plain

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = MODEL_NORMAL_MATRIX * NORMAL;
}

vec3 unpack(vec2 rg, float strength) {
	vec2 n = (rg * 2.0 - 1.0) * strength;
	return normalize(vec3(n.x, 1.0, n.y));      // world space, up = +Y
}

void fragment() {
	vec4 s = texture(splat, wp.xz / splat_size + 0.5);
	vec4 l = texture(land, wp.xz / splat_size + 0.5);
	vec4 fine = texture(detail, wp.xz * 0.23);
	vec4 mid = texture(detail, wp.xz * 0.061 + 0.37);
	float patches = texture(detail, wp.xz * 0.011).a;
	float broad = texture(detail, wp.zx * 0.0037 + 0.2).a;

	// noisy, natural borders between the painted areas
	float edge = (mid.b - 0.5) * 0.75 + (fine.b - 0.5) * 0.35;
	float dirt = smoothstep(0.36, 0.64, s.r + edge * s.r * (1.0 - s.r) * 4.0);
	float stone = smoothstep(0.4, 0.6, s.g + edge * 0.5 * s.g * (1.0 - s.g) * 4.0);
	float paved = smoothstep(0.42, 0.58, s.b);

	// meadow
	vec3 grass = mix(vec3(0.115, 0.17, 0.045), vec3(0.23, 0.26, 0.085), patches);
	grass = mix(grass, vec3(0.30, 0.26, 0.12), smoothstep(0.58, 0.8, broad) * 0.6);
	grass = mix(grass, vec3(0.055, 0.115, 0.035), s.a * 0.75);
	grass = mix(grass * vec3(1.45, 1.12, 0.95), grass, smoothstep(0.2, 0.62, l.r + (broad - 0.5) * 0.25));   // dry Bhabar, green Terai
	grass = mix(grass, vec3(0.095, 0.10, 0.04), smoothstep(0.35, 0.85, l.a + (mid.b - 0.5) * 0.4) * 0.6);    // leaf litter under trees
	grass *= 0.55 + fine.b * 0.9;
	vec3 col = grass;
	float rough = 0.95;
	float ao = mix(0.55, 1.0, fine.b);
	vec3 n = unpack(fine.rg, 0.9);

	// trodden earth, with damp low spots
	vec3 earth = mix(vec3(0.19, 0.125, 0.075), vec3(0.36, 0.27, 0.175), fine.b * 0.6 + mid.b * 0.4);
	earth *= 0.8 + patches * 0.35;
	col = mix(col, earth, dirt);
	rough = mix(rough, 0.86 - smoothstep(0.62, 0.8, 1.0 - mid.b) * 0.3, dirt);
	n = normalize(mix(n, unpack(mid.rg + (fine.rg - 0.5) * 0.7, 0.8), dirt));

	// river bed: pale sand and rounded boulders
	vec4 pb = texture(cobble, wp.xz * 0.83 + 0.13);
	float bed = smoothstep(0.35, 0.65, l.g + (mid.b - 0.5) * 0.5);
	vec3 gravel = mix(vec3(0.36, 0.33, 0.27), vec3(0.56, 0.54, 0.49), pb.a) * (0.65 + 0.45 * smoothstep(0.05, 0.6, pb.b));
	gravel = mix(gravel, vec3(0.45, 0.40, 0.30), smoothstep(0.45, 0.6, patches));
	col = mix(col, gravel, bed * (1.0 - dirt * 0.7));
	rough = mix(rough, 0.8, bed);
	n = normalize(mix(n, unpack(pb.rg, 0.9), bed * (1.0 - smoothstep(0.45, 0.6, patches) * 0.7)));

	// bare rock where the hills are steep
	float steep = smoothstep(0.80, 0.62, normalize(wn).y + (mid.b - 0.5) * 0.22);
	vec3 cliff = mix(vec3(0.20, 0.185, 0.165), vec3(0.42, 0.39, 0.35), texture(detail, vec2(wp.x + wp.z, wp.y * 2.2) * 0.07).b) * (0.7 + fine.b * 0.5);
	col = mix(col, cliff, steep * (1.0 - dirt));
	rough = mix(rough, 0.88, steep);

	// cobbles: rounded stones, dark mossy joints
	vec4 cb = texture(cobble, wp.xz * 0.2);
	vec3 rock = mix(vec3(0.17, 0.16, 0.15), vec3(0.36, 0.33, 0.29), cb.a) * (0.7 + fine.b * 0.6);
	rock = mix(vec3(0.07, 0.075, 0.045), rock, smoothstep(0.12, 0.5, cb.b));
	col = mix(col, rock, stone);
	rough = mix(rough, mix(0.95, 0.5 + cb.a * 0.25, cb.b), stone);
	ao = mix(ao, smoothstep(0.0, 0.7, cb.b) * 0.7 + 0.3, stone);
	n = normalize(mix(n, unpack(cb.rg, 1.1), stone));

	// asphalt: speckled, worn, cracked, with puddles that mirror the street
	float speck = texture(detail, wp.xz * 0.9).b;
	float crack = 1.0 - smoothstep(0.0, 0.012, abs(mid.a - 0.5)) * 1.0;
	vec3 tar = mix(vec3(0.052, 0.053, 0.057), vec3(0.135, 0.13, 0.125), speck * 0.7 + patches * 0.4);
	tar *= 1.0 - crack * 0.65 * smoothstep(0.45, 0.6, mid.b);
	float puddle = smoothstep(0.60, 0.68, texture(detail, wp.xz * 0.027 + 0.71).a + (fine.b - 0.5) * 0.05) * wetness;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	tar *= 1.7;                                  // no bounce light there: keep shaded streets readable
#endif
	tar *= mix(1.0, 0.45, puddle);
	col = mix(col, tar, paved);
	rough = mix(rough, mix(0.7 + speck * 0.22, 0.03, smoothstep(0.2, 0.6, puddle)), paved);
	ao = mix(ao, 0.75 + speck * 0.25, paved);
	n = normalize(mix(n, mix(unpack(texture(detail, wp.xz * 0.9).rg, 0.5), vec3(0.0, 1.0, 0.0), clamp(puddle * 1.6, 0.0, 1.0)), paved));

	float far = smoothstep(25.0, 90.0, length(VERTEX));      // noise turns to shimmer far away: flatten it
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), far * 0.8));
	n = normalize(n + normalize(wn) - vec3(0.0, 1.0, 0.0));
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.5, paved);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
