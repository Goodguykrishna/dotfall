shader_type canvas_item;
// Ground, seen from above: grass / dirt path / sand / shallows / deep water, with ice and
// snow in winter, leaf litter in autumn, flowers in spring. One full-screen pass in dots.
// terrain_tex: R water depth, G path, B sand; 1 px = 1 m. It is sampled with a B-spline
// bicubic plus a noise warp so no 1 m grid (diamonds, stairs) shows in any edge.
// Cloud shadows live in the overlay (they must also darken trees and the player).

global uniform float season;
global uniform float wind;
global uniform vec2 cam_origin;
global uniform vec2 screen_dots;
global uniform vec2 player_world;
uniform sampler2D terrain_tex : filter_linear, repeat_disable;
uniform vec2 world_size = vec2(4000.0);
uniform float m_per_px = 1.0;     // terrain/biome texel size in metres
uniform sampler2D biome_tex : filter_nearest, repeat_disable;  // R biome id, G trees, B cliff
uniform bool has_biome = false;

const float DPM = 8.0; // dots per metre

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.07 + 3.1) * 0.3 + noise(p * 4.13 + 7.7) * 0.15;
}

// x summer, y autumn, z winter, w spring; adjacent seasons blend linearly
vec4 seasons(float s) {
	vec4 d = abs(vec4(s) - vec4(0.0, 1.0, 2.0, 3.0));
	d = min(d, 4.0 - d);
	return max(vec4(0.0), 1.0 - d);
}

vec3 pick(vec4 w, vec3 su, vec3 au, vec3 wi, vec3 sp) {
	return su * w.x + au * w.y + wi * w.z + sp * w.w;
}

// cubic B-spline from 4 bilinear taps; m in metres
vec4 terrain(vec2 m) {
	vec2 sz = world_size / DPM / m_per_px;
	vec2 p = m / m_per_px - 0.5;
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 w0 = (-f3 + 3.0 * f2 - 3.0 * f + 1.0) / 6.0;
	vec2 w1 = (3.0 * f3 - 6.0 * f2 + 4.0) / 6.0;
	vec2 w2 = (-3.0 * f3 + 3.0 * f2 + 3.0 * f + 1.0) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 s0 = (i - 1.0 + w1 / g0 + 0.5) / sz;
	vec2 s1 = (i + 1.0 + w3 / g1 + 0.5) / sz;
	return g0.y * (g0.x * texture(terrain_tex, s0) + g1.x * texture(terrain_tex, vec2(s1.x, s0.y)))
		+ g1.y * (g0.x * texture(terrain_tex, vec2(s0.x, s1.y)) + g1.x * texture(terrain_tex, s1));
}

void fragment() {
	vec2 sp = floor(UV * screen_dots);
	vec2 wp = cam_origin + sp + 0.5;
	vec2 m = wp / DPM;
	float t = TIME;
	float s = mod(season, 4.0);
	vec4 w = seasons(s);
	float d1 = hash(floor(wp));             // per-dot random
	float d2 = hash(floor(wp) + 71.3);

	// --- terrain sample: big organic warp for land edges, small one for water depth
	vec2 warp = vec2(noise(m * 0.33), noise(m * 0.33 + vec2(5.2, 1.3))) - 0.5;
	vec2 warp_hi = vec2(noise(m * 1.4 + 9.0), noise(m * 1.4 + vec2(2.0, 13.0))) - 0.5;
	vec4 T = terrain(m + warp * 1.8 + warp_hi * 0.5);
	float depth = terrain(m + warp * 0.6 + warp_hi * 0.25).r; // close to collision (is_blocked)
	float jit = noise(m * 2.6) - 0.5;

	// --- grass
	float tone = fbm(m * 0.09);
	vec3 g_dark = pick(w, vec3(0.12, 0.34, 0.08), vec3(0.27, 0.21, 0.07), vec3(0.20, 0.25, 0.18), vec3(0.13, 0.34, 0.10));
	vec3 g_mid = pick(w, vec3(0.27, 0.58, 0.12), vec3(0.50, 0.40, 0.13), vec3(0.34, 0.38, 0.27), vec3(0.28, 0.56, 0.17));
	vec3 g_hi = pick(w, vec3(0.60, 0.84, 0.22), vec3(0.80, 0.62, 0.24), vec3(0.52, 0.56, 0.44), vec3(0.62, 0.84, 0.32));
	vec3 grass = mix(g_dark, g_mid, smoothstep(0.25, 0.75, tone));
	// blades: 3-dot vertical strokes, tips bend with the wind
	float sway = sin(t * 1.6 + m.x * 0.35 + m.y * 0.22) * (0.4 + wind);
	float col_x = floor(wp.x);
	float off = hash(vec2(col_x, 3.0)) * 3.0;
	float row = floor((wp.y + off) / 3.0);
	float in_blade = fract((wp.y + off) / 3.0);
	float bx = in_blade < 0.34 ? floor(wp.x - sway * 0.8) : col_x;
	float blade = hash(vec2(bx, row));
	// tufts: embossed noise lit from the top-left, nudged by the wind so they ripple
	vec2 tq = m * 0.75 + vec2(sway * 0.04, 0.0);
	float tuft_h = fbm(tq);
	float rel = clamp((tuft_h - fbm(tq - vec2(0.09, 0.11))) * 7.0, -1.0, 1.0);
	grass = mix(grass, g_hi, max(rel, 0.0) * 0.55);
	grass *= 1.0 + min(rel, 0.0) * 0.35;
	grass *= 0.9 + 0.2 * blade;
	grass = mix(grass, g_hi, step(0.9, blade) * step(in_blade, 0.34) * 0.4);
	// soft canopy dappling, drifting slowly; wind only shakes it
	vec2 dap_p = m * 0.3 + vec2(t * 0.03, t * 0.017) + vec2(sin(t * 1.1), cos(t * 0.8)) * 0.06 * wind;
	float dapple = smoothstep(0.48, 0.72, fbm(dap_p));
	grass *= 0.86 + 0.3 * dapple * (1.0 - 0.6 * w.z);
	// tiny summer flowers
	grass = mix(grass, vec3(1.0, 0.92, 0.45), step(0.998, d2) * w.x);

	// --- spring flowers: a + of petals in meadow patches
	vec2 fc = floor(wp / 5.0);
	float fh = hash(fc + 19.7);
	vec2 fl = wp - fc * 5.0 - 1.5 - floor(vec2(hash(fc + 3.3), hash(fc + 8.1)) * 2.0);
	float meadow = smoothstep(0.45, 0.65, fbm(m * 0.12 + 40.0));
	float petal = step(abs(fl.x) + abs(fl.y), 1.1) * step(1.0 - meadow * 0.25, fh);
	vec3 pcol = fh > 0.985 ? vec3(1.0, 0.95, 0.55) : (fh > 0.975 ? vec3(1.0, 0.70, 0.86) : vec3(0.98, 0.98, 1.0));
	pcol = (abs(fl.x) + abs(fl.y) < 0.5) ? vec3(1.0, 0.85, 0.25) : pcol;
	grass = mix(grass, pcol, petal * w.w);

	// --- dirt path: grass thins into it with scattered tufts
	float pa = smoothstep(0.32, 0.62, T.g + jit * 0.35);
	vec3 dirt = mix(vec3(0.40, 0.28, 0.15), vec3(0.60, 0.46, 0.27), smoothstep(0.5, 1.0, pa) * 0.5 + d1 * 0.2 + noise(m * 1.3) * 0.3);
	dirt *= 1.0 - 0.2 * smoothstep(0.75, 0.35, pa);                    // packed darker border
	dirt = mix(dirt, vec3(0.70, 0.66, 0.58), step(0.965, d2) * 0.7);   // pebbles
	dirt = mix(dirt, dirt * vec3(0.78, 0.72, 0.68), w.y * 0.5);        // damp in autumn
	dirt = mix(dirt, vec3(0.60, 0.60, 0.64) + d1 * 0.08, w.z * 0.55);  // trodden snow
	float tuft = step(pa, d1 * 0.85 + 0.1);
	vec3 land = mix(grass, dirt, pa * (1.0 - tuft * 0.85) * step(0.08, pa));

	// --- sand, darkening to wet sand towards the water
	float sa = smoothstep(0.3, 0.6, T.b + jit * 0.3);
	vec3 sand = mix(vec3(0.78, 0.66, 0.44), vec3(0.90, 0.81, 0.58), d1 * 0.6 + noise(m * 1.7) * 0.4);
	sand *= 0.94 + 0.08 * sin(m.y * 2.6 + m.x * 0.4 + noise(m * 0.45) * 7.0);  // wind ripples
	sand = mix(sand, sand * vec3(0.9, 0.86, 0.8), smoothstep(0.4, 0.8, fbm(m * 0.2 + 5.0)) * 0.6);
	sand = mix(sand, vec3(0.62, 0.56, 0.48), step(0.975, d2) * 0.6);   // shell/pebble dots
	land = mix(land, sand, sa * step(d1 * 0.5, sa));

	// shoreline: wet band, then water over the bottom (sand/mud seen through)
	float wr = T.r + jit * 0.05;
	float wet = smoothstep(0.015, 0.075, wr);
	vec3 wet_col = mix(vec3(0.55, 0.45, 0.29), land * 0.7, 0.35);
	land = mix(land, wet_col, wet * (1.0 - w.z * 0.6));

	// --- autumn leaf litter (on land), clustered under where trees would drop them
	float litter = (smoothstep(0.45, 0.8, fbm(m * 0.25 + 11.0)) * 0.22 + 0.02) * (1.0 - sa);
	float leaf = step(1.0 - litter * w.y, hash(floor(wp / vec2(2.0, 1.0)) + 5.0));
	vec3 lcol = mix(vec3(0.85, 0.35, 0.08), vec3(0.95, 0.70, 0.18), d1);
	lcol = d2 > 0.7 ? vec3(0.62, 0.16, 0.08) : (d2 < 0.15 ? vec3(0.42, 0.26, 0.12) : lcol);
	land = mix(land, lcol, leaf * (1.0 - pa * 0.6) * (1.0 - wet));

	// --- snow on land: patchy at first, full in deep winter, path stays trodden
	float drift = fbm(m * 0.15 + 3.0);
	float cover = smoothstep(0.3, 0.5, w.z * 0.9 + (drift - 0.5) * 0.6 + (blade - 0.5) * 0.15);
	cover *= 1.0 - 0.45 * pa;
	vec3 snow = mix(vec3(0.62, 0.70, 0.84), vec3(0.88, 0.91, 0.96), smoothstep(0.3, 0.7, drift + jit * 0.3));
	snow += vec3(0.2) * step(0.996, d2) * (0.5 + 0.5 * sin(t * 3.0 + d1 * 30.0)); // glints
	land = mix(land, snow, cover);

	// --- water
	vec3 col = land;
	if (has_biome) {
		// biome tint, sampled with a noise-jittered coordinate so borders dither organically
		vec2 bj = vec2(noise(m * 0.09), noise(m * 0.09 + 17.0)) - 0.5;
		vec4 bt = texture(biome_tex, (m + bj * 10.0) / (world_size / DPM));
		int bid = int(round(bt.r * 255.0));
		float trees = bt.g;
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 tinted = col;
		if (bid == 1) tinted = col * vec3(0.82, 0.9, 0.78);                       // oak forest floor
		else if (bid == 2) tinted = col * vec3(0.72, 0.86, 0.8);                  // pine needles, darker
		else if (bid == 3) tinted = mix(col, vec3(0.32, 0.38, 0.2), 0.35);        // marsh, olive
		else if (bid == 5) tinted = mix(col, vec3(0.62, 0.36, 0.14), 0.35 + 0.25 * w.x); // ember woods
		else if (bid == 6) tinted = mix(col, vec3(0.86, 0.9, 0.96), 0.75);       // alpine snow
		else if (bid == 7) tinted = mix(vec3(lum), col, 0.22) * vec3(0.95, 0.95, 1.0); // the Fade drained it
		else if (bid == 8) tinted = mix(col, vec3(0.45, 0.45, 0.4), 0.25);       // ruins: stony
		else if (bid == 9) tinted = mix(vec3(lum * 0.5), vec3(0.16, 0.12, 0.2), 0.6); // fade crater
		else if (bid == 10) tinted = mix(col, vec3(0.5, 0.42, 0.24), 0.25);      // farmland
		if (bt.b >= 0.5) tinted = mix(vec3(0.38, 0.36, 0.34), vec3(0.6, 0.58, 0.55), noise(m * 0.6)) * (0.8 + 0.3 * hash(floor(wp / 2.0))); // cliff rock
		col = mix(col, tinted, 1.0 - smoothstep(0.3, 0.7, T.g) * 0.7) * (1.0 - trees * 0.12);
	}
	float water = smoothstep(0.06, 0.12, wr);
	if (water > 0.0) {
		float dd = clamp(depth, 0.0, 1.0);
		vec3 shallow = pick(w, vec3(0.20, 0.62, 0.58), vec3(0.24, 0.52, 0.48), vec3(0.40, 0.60, 0.70), vec3(0.22, 0.62, 0.58));
		vec3 deep = pick(w, vec3(0.04, 0.28, 0.38), vec3(0.06, 0.24, 0.30), vec3(0.06, 0.20, 0.32), vec3(0.04, 0.29, 0.38));
		vec3 abyss = deep * 0.68;
		vec3 wc = mix(shallow, deep, smoothstep(0.15, 0.45, dd));
		wc = mix(wc, abyss, smoothstep(0.5, 1.0, dd));
		// bottom shows through the shallows
		vec3 bottom = mix(vec3(0.62, 0.55, 0.38), land, 0.3);
		float clear = 1.0 - smoothstep(0.04, 0.4, dd);
		wc = mix(wc, bottom * vec3(0.55, 0.85, 0.85), clear * 0.55);
		// drop-off: a soft darker band where shallow turns deep (reads as "can't wade")
		wc *= 1.0 - 0.18 * exp(-pow((dd - 0.36) / 0.05, 2.0));
		// ripples: drifting crests
		vec2 q = m + vec2(noise(m * 0.4 + t * 0.1), noise(m * 0.4 - t * 0.12)) * 2.5;
		float crest = sin(q.y * 2.4 + q.x * 0.45 + t * 1.6) * 0.7 + sin(q.y * 1.3 - q.x * 0.9 - t * 1.1) * 0.3;
		float rip = smoothstep(0.82, 0.97, crest) * smoothstep(0.3, 0.6, noise(m * 0.35 + vec2(t * 0.05, 0.0)));
		wc += vec3(0.10, 0.16, 0.16) * rip * (0.5 + 0.5 * wind);
		// caustics: bright network, strongest in the shallows
		float c1 = 1.0 - abs(noise(m * 1.1 + vec2(t * 0.25, t * 0.1)) * 2.0 - 1.0);
		float c2 = 1.0 - abs(noise(m * 1.4 - vec2(t * 0.12, t * 0.22) + 5.0) * 2.0 - 1.0);
		float caus = pow(c1 * c2, 5.0);
		wc += vec3(0.30, 0.45, 0.38) * caus * (0.25 + 0.75 * clear);
		// sun glitter: a diagonal sun path on screen, sparkles twinkle on crests
		float path = exp(-abs(sp.x - sp.y * 0.55 - screen_dots.x * 0.62) / (screen_dots.x * 0.12));
		float tw = fract(t * 1.3 + d1 * 17.0);
		float spark = step(0.996 - path * 0.05, d2) * step(tw, 0.18) * smoothstep(0.1, 0.6, crest + 0.4);
		wc += vec3(1.0, 0.96, 0.80) * spark * (0.4 + 0.9 * path) * (1.0 - w.z);
		wc += vec3(0.05, 0.06, 0.04) * path * (1.0 - w.z); // warm sheen along the sun path
		// autumn: a few leaves floating
		wc = mix(wc, lcol, step(0.993, hash(floor((wp + vec2(t * 0.6, sin(t * 0.3) * 2.0)) / vec2(2.0, 1.0)))) * w.y);
		// foam line that laps in and out at the edge
		float lap = sin(t * 1.3 + m.x * 0.25 + m.y * 0.31) * 0.03;
		float foam = exp(-pow((wr - 0.13 - lap) / 0.025, 2.0)) * step(0.35, noise(m * 2.2 + t * 0.2));
		foam += exp(-pow((wr - 0.2 + lap * 1.5) / 0.02, 2.0)) * 0.5 * step(0.55, noise(m * 3.0 - t * 0.3));
		wc = mix(wc, vec3(0.85, 0.95, 0.95), clamp(foam, 0.0, 1.0) * 0.75 * (1.0 - w.z * 0.7));
		// player wading: rings around the feet in the shallows
		float pdepth = terrain(player_world / DPM).r;
		vec2 pd = (wp - player_world) * vec2(1.0, 1.6);
		float pr = length(pd);
		float rings = smoothstep(0.6, 0.95, sin(pr * 0.9 - t * 7.0)) * exp(-pr / 7.0) * step(pr, 20.0);
		wc += vec3(0.35, 0.45, 0.45) * rings * step(0.03, pdepth) * step(pdepth, 0.36);
		col = mix(land, wc, water);

		// --- ice: forms from the shore inward before 1.6, thins and melts after 2.25
		float front = -0.1 + 1.3 * smoothstep(1.2, 1.58, s);
		float limit = 1.2 - 0.9 * smoothstep(2.25, 2.4, s) - 0.4 * smoothstep(2.4, 2.6, s);
		float iz = dd + (noise(m * 0.8) - 0.5) * 0.12;
		float ice = step(iz, min(front, limit)) * water;
		if (ice > 0.0) {
			vec3 ic = mix(vec3(0.58, 0.78, 0.86), vec3(0.24, 0.46, 0.62), smoothstep(0.15, 0.75, dd));
			ic *= 0.92 + 0.12 * noise(m * 1.5);
			// cracks: thin lines where two noise fields cross mid-value
			float cr = abs(noise(m * 0.7 + 2.0) - 0.5) + abs(noise(m * 1.6 + 8.0) - 0.5) * 0.4;
			ic = mix(ic, vec3(0.92, 0.97, 1.0), smoothstep(0.03, 0.0, cr) * 0.9);
			ic = mix(ic, ic * 0.7, smoothstep(0.02, 0.0, abs(noise(m * 1.1 + 4.0) - 0.5)) * 0.6);
			// wind-blown snow dusting in streaks
			float dust = smoothstep(0.5, 0.75, fbm(vec2(m.x * 0.25 + m.y * 0.1, m.y * 0.6)));
			ic = mix(ic, vec3(0.86, 0.91, 0.97), dust * 0.55);
			ic += vec3(0.10, 0.12, 0.12) * path;
			ic += vec3(0.3) * step(0.995, d2) * step(fract(t * 0.7 + d1 * 9.0), 0.2); // glints
			// bright rim where the ice meets land, darker near the melt edge
			ic = mix(ic, vec3(0.96, 0.98, 1.0), smoothstep(0.17, 0.08, wr) * 0.7);
			float edge = smoothstep(0.0, 0.06, min(front, limit) - iz);
			ic = mix(wc, ic, 0.55 + 0.45 * edge);
			col = mix(col, ic, ice);
		}
	}

	COLOR = vec4(col, 1.0);
}
