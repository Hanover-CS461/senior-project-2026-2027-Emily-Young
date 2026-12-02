shader_type spatial;
// Re-skins the free-asset meshes we keep (stairs + scripted gates) into the Virelune palette.
// It reads the ORIGINAL texture so details are kept, then maps it onto dark blue-charcoal
// stone / aged bronze / dark iron, with procedural flagstones, brickwork and rune slits.

uniform sampler2D orig_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = true;
uniform vec4 orig_color : source_color = vec4(1.0);
uniform bool iron_mode = false;            // true for gates: dark iron, no brick pattern
uniform float rune_glow = 0.9;
uniform float bronze_sat_lo = 0.22;        // lower these if too much turns bronze, raise if too little
uniform float bronze_sat_hi = 0.5;

const vec3 CHARCOAL = vec3(0.0242, 0.0262, 0.0331);
const vec3 BLUEGRAY = vec3(0.0595, 0.0723, 0.0976);
const vec3 STONE_LIGHT = vec3(0.1144, 0.1384, 0.1845);
const vec3 BRONZE = vec3(0.4342, 0.1946, 0.0423);
const vec3 IRON = vec3(0.0116, 0.0123, 0.016);
const vec3 FLOOR_A = vec3(0.0423, 0.0467, 0.0595);
const vec3 FLOOR_B = vec3(0.0319, 0.0369, 0.0482);
const vec3 FLOOR_C = vec3(0.0578, 0.0666, 0.0931);
const vec3 RUNE = vec3(0.0908, 0.4793, 0.7454);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec3 src = orig_color.rgb;
	if (use_tex) {
		src *= texture(orig_tex, UV).rgb;
	}
	float lum = dot(src, vec3(0.2126, 0.7152, 0.0722));
	float mx = max(src.r, max(src.g, src.b));
	float mn = min(src.r, min(src.g, src.b));
	float sat = (mx - mn) / max(mx, 0.0001);
	float warm = clamp((src.r - src.b) / max(mx, 0.0001), -1.0, 1.0);
	float bronze_m = smoothstep(bronze_sat_lo, bronze_sat_hi, sat) * smoothstep(0.1, 0.3, warm);
	vec3 bronze = BRONZE * clamp(lum * 3.0 + 0.4, 0.35, 1.7);

	if (iron_mode) {
		vec3 iron = mix(IRON, BLUEGRAY, smoothstep(0.02, 0.3, lum));
		ALBEDO = mix(iron, bronze, bronze_m);
		METALLIC = mix(0.8, 0.7, bronze_m);
		ROUGHNESS = 0.45;
	} else {
		vec3 stone = mix(CHARCOAL, BLUEGRAY, smoothstep(0.02, 0.25, lum));
		stone = mix(stone, STONE_LIGHT, smoothstep(0.35, 0.75, lum));

		vec3 n = normalize(wnrm);
		float up = smoothstep(0.55, 0.85, n.y);
		float side = 1.0 - smoothstep(0.2, 0.5, abs(n.y));

		// ashlar courses on vertical faces (axis-aligned walls)
		vec2 wuv = vec2(wpos.x + wpos.z, wpos.y);
		vec2 g = wuv / vec2(0.9, 0.36);
		float row = floor(g.y);
		g.x += mod(row, 2.0) * 0.5;
		vec2 cell = floor(g);
		vec2 fr = fract(g);
		float sx = 1.0 - smoothstep(0.0, 0.05, min(fr.x, 1.0 - fr.x));
		float sy = 1.0 - smoothstep(0.0, 0.08, min(fr.y, 1.0 - fr.y));
		float seam = max(sx, sy);
		vec3 wall = stone * (0.8 + 0.4 * hash21(cell)) * (1.0 - 0.5 * seam);

		// flagstones on horizontal faces
		vec2 fg = wpos.xz / 1.3;
		float frow = floor(fg.y);
		fg.x += mod(frow, 2.0) * 0.5;
		vec2 fc = floor(fg);
		vec2 ff = fract(fg);
		float fseam = 1.0 - smoothstep(0.0, 0.035, min(min(ff.x, 1.0 - ff.x), min(ff.y, 1.0 - ff.y)));
		float ft = hash21(fc + 17.0);
		vec3 slab = mix(FLOOR_A, FLOOR_B, smoothstep(0.3, 0.7, ft));
		slab = mix(slab, FLOOR_C, step(0.82, ft));
		vec3 flo = mix(stone, slab, 0.6) * (1.0 - 0.6 * fseam);

		vec3 stone_col = mix(wall, flo, up);

		// sparse glowing rune slits on wall faces
		vec2 pg = wuv / vec2(2.7, 1.8);
		vec2 pc = floor(pg);
		vec2 pf = fract(pg);
		float has = step(0.86, hash21(pc + 3.7));
		float slit = 0.0;
		for (int i = 0; i < 3; i++) {
			float cx = 0.3 + 0.2 * float(i);
			slit = max(slit, 1.0 - step(0.018, abs(pf.x - cx)));
		}
		slit *= step(0.22, pf.y) * (1.0 - step(0.8, pf.y));
		float rune = has * slit * side * (1.0 - bronze_m);

		ALBEDO = mix(stone_col, bronze, bronze_m);
		ROUGHNESS = mix(0.85, 0.42, bronze_m);
		METALLIC = bronze_m * 0.7;
		EMISSION = RUNE * rune * rune_glow;
	}
}
