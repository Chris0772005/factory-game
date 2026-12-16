shader_type spatial;
// A find on the restoration bench (RestoreBench, stage U24): the grime and rust come off where the wire
// brush has been, the bare metal goes from dull to a mirror where the cloth wheel has been, and dents
// show as dark hollows until they are tapped out. Where is worked is painted into `mask` (R: clean,
// G: polished), laid around the piece like a label on a tin: u = angle about its upright axis, v = height.

uniform vec3 metal_color : source_color = vec3(0.85, 0.7, 0.35);
uniform sampler2D mask : filter_linear, repeat_enable;
uniform sampler2D grime_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float half_height = 0.12;
uniform float grime_tile = 5.0;
// Copper and brass go green (verdigris) as well as brown.
uniform float verdigris = 0.4;
// A coin is only cleaned and keeps a satin sheen.
uniform float satin = 0.0;
// A key or a coin lies flat and is mapped from above: u, v = x, z over its size.
uniform float flat_piece = 0.0;
uniform vec2 flat_size = vec2(0.1, 0.1);
// Up to four dents: (u, v, depth 0..1, radius in u).
uniform vec4 dents[4];

varying vec3 obj;
varying vec3 obj_n;

void vertex() {
	obj = VERTEX;
	obj_n = NORMAL;
}

vec3 triplanar(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 1e-5);
	return texture(grime_map, p.zy).rgb * w.x + texture(grime_map, p.xz).rgb * w.y + texture(grime_map, p.xy).rgb * w.z;
}

void fragment() {
	float u = atan(obj.x, obj.z) / TAU + 0.5;
	float v = clamp(obj.y / (2.0 * half_height) + 0.5, 0.0, 1.0);
	if (flat_piece > 0.5) {
		u = clamp(obj.x / flat_size.x + 0.5, 0.0, 1.0);
		v = clamp(obj.z / flat_size.y + 0.5, 0.0, 1.0);
	}
	vec2 m = texture(mask, vec2(u, v)).rg;
	vec3 scan = triplanar(obj * grime_tile, normalize(obj_n));
	float lum = dot(scan, vec3(0.3, 0.55, 0.15));
	float blot = triplanar(obj * grime_tile * 0.31 + 0.37, normalize(obj_n)).g;
	// Grime: the rust scan darkened to old dirt, with green patches on copper and brass.
	vec3 dirt = metal_color * vec3(0.42, 0.36, 0.28) * (0.55 + 0.9 * lum) + scan * 0.08;
	vec3 green = vec3(0.26, 0.42, 0.34) * (0.6 + lum);
	dirt = mix(dirt, green, verdigris * smoothstep(0.42, 0.62, blot));
	// The edge of the cleaned area is ragged, as a brush leaves it: deep pits stay dirty longest.
	float clean = smoothstep(0.25, 0.75, m.r * 1.3 - (0.5 - lum) * 0.6 - 0.15);
	float shine = smoothstep(0.2, 0.9, m.g * 1.2 - (0.5 - lum) * 0.3 - 0.1);
	// Bare but not yet polished metal: dull, a little darker, with fine brush scratches.
	vec3 dull = metal_color * (0.78 + 0.2 * lum);
	vec3 col = mix(dirt, dull, clean);
	col = mix(col, metal_color, shine * clean);
	float rough = mix(0.88, 0.42 + 0.12 * (1.0 - lum), clean);
	rough = mix(rough, mix(0.12, 0.34, satin), shine * clean);
	float metal = mix(0.35, 0.9, clean);
	metal = mix(metal, 1.0, shine * clean);
	// Dents: a hollow that catches dirt and shadow, with a bright rim on its upper edge.
	float hollow = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 d = dents[i];
		if (d.z <= 0.0) continue;
		float du = u - d.x;
		du -= round(du);
		vec2 off = vec2(du, (v - d.y) * 0.55);
		float r = length(off) / max(d.w, 1e-3);
		hollow = max(hollow, d.z * exp(-r * r * 2.2));
	}
	col *= 1.0 - 0.55 * hollow;
	rough = mix(rough, 0.8, hollow * 0.6);
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
}
