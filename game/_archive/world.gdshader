shader_type canvas_item;
// Back layers, far to near: sky, misty hills, far treeline, distant lake (with reflection,
// glitter and a leaping fish), mid shore, playable ground / inlet water, then the trees.
#include "res://shaders/common.gdshaderinc"

vec3 far_color(vec2 s, vec4 w) {
	vec3 top = pick(w, vec3(0.78, 0.93, 0.93), vec3(0.98, 0.86, 0.68), vec3(0.82, 0.86, 0.92), vec3(0.88, 0.95, 0.90));
	vec3 bot = pick(w, vec3(0.52, 0.74, 0.74), vec3(0.85, 0.66, 0.48), vec3(0.66, 0.71, 0.80), vec3(0.66, 0.82, 0.76));
	vec3 col = mix(top, bot, clamp(s.y / 85.0, 0.0, 1.0));
	col += vec3(1.0, 0.95, 0.8) * 0.35 * exp(-length(s - vec2(50.0, -15.0)) / 45.0); // sun glow
	float hx = s.x + cam_x * 0.1;
	float hill_top = 52.0 + (fbm(vec2(hx * 0.012, 1.0)) - 0.5) * 26.0;
	if (s.y > hill_top) {
		vec3 hc = pick(w, vec3(0.35, 0.55, 0.60), vec3(0.60, 0.45, 0.40), vec3(0.75, 0.80, 0.88), vec3(0.45, 0.62, 0.62));
		col = mix(hc, bot, 0.55);
	}
	float tx = s.x + cam_x * 0.22;
	float tree_top = 72.0 - fbm(vec2(tx * 0.06, 3.0)) * 18.0;
	if (s.y > tree_top) {
		vec3 tc = pick(w, vec3(0.12, 0.32, 0.22), vec3(0.55, 0.28, 0.12), vec3(0.55, 0.58, 0.65), vec3(0.25, 0.45, 0.28));
		tc *= 0.75 + 0.5 * fbm(vec2(tx, s.y) * 0.15);
		col = mix(tc, bot, 0.35);
	}
	return col;
}

vec3 bark(vec2 p, float rim, vec4 w) {
	vec3 b = vec3(0.20, 0.13, 0.08) * (0.55 + 0.6 * noise(vec2(p.x * 0.7, p.y * 0.08)));
	b += vec3(0.30, 0.22, 0.10) * rim * (1.0 - 0.5 * w.z);
	return b;
}

void fragment() {
	vec2 s = floor(UV * RES) + 0.5;
	vec4 w = seasons();
	float t = TIME;
	float wd = wind(t);
	float lush = leafiness(w);
	vec3 col = far_color(s, w);

	// distant lake: mirrored far shore, ripple bands, glitter on the sun path, ice in winter
	if (s.y > LAKE_Y) {
		float dy = s.y - LAKE_Y;
		float wob = sin(s.y * 0.9 + t * 2.0) * (0.6 + dy * 0.08);
		vec3 refl = far_color(vec2(s.x + wob, LAKE_Y - dy * 1.6 - 1.0), w);
		vec3 tint = pick(w, vec3(0.10, 0.50, 0.55), vec3(0.15, 0.40, 0.45), vec3(0.60, 0.68, 0.78), vec3(0.12, 0.50, 0.52));
		col = mix(refl, tint, 0.45 + dy * 0.01);
		col *= 0.9 + 0.15 * step(0.6, sin(s.y * 1.7 + sin(s.x * 0.05 + t) * 2.0 + t * 1.2));
		float lx = s.x + cam_x * 0.3;
		float path = exp(-abs(s.x - 70.0) / 35.0);
		float spark = step(0.988 - path * 0.04, hash(vec2(floor(lx), s.y) + floor(t * 9.0)));
		col += vec3(1.0, 0.97, 0.85) * spark * (0.5 + 1.0 * path) * (1.0 - w.z);
		col = mix(col, vec3(0.78, 0.84, 0.90) * (0.9 + 0.1 * noise(s * 0.3)), w.z * 0.85);
	}

	// a fish leaps every few seconds (not when frozen)
	float k = floor(t / 5.0);
	float a = mod(t, 5.0);
	float fx = 40.0 + hash(vec2(k, 2.0)) * 600.0 - cam_x * 0.3;
	vec2 land = vec2(fx + 12.0, LAKE_Y + 6.0);
	float alive = 1.0 - w.z;
	if (a < 1.2) {
		float u = a / 1.2;
		vec2 fp = vec2(fx + u * 12.0, LAKE_Y + 6.0 - sin(u * PI) * 12.0);
		if (abs(s.x - fp.x) < 1.6 && abs(s.y - fp.y) < 0.8) col = mix(col, vec3(0.9, 0.95, 1.0), alive);
		if (s.y > LAKE_Y && abs(length((s - vec2(fx, LAKE_Y + 6.0)) * vec2(1.0, 3.0)) - a * 7.0) < 0.7)
			col = mix(col, vec3(0.9, 1.0, 1.0), alive * (1.0 - u) * 0.7);
	} else if (a < 3.2 && s.y > LAKE_Y) {
		float r = (a - 1.2) * 7.0;
		if (abs(length((s - land) * vec2(1.0, 3.0)) - r) < 0.7)
			col = mix(col, vec3(0.9, 1.0, 1.0), alive * (1.0 - (a - 1.2) / 2.0) * 0.8);
	}

	// mid shore (parallax), hazy
	float mx = s.x + cam_x * 0.6;
	float mid_top = 103.0 + (fbm(vec2(mx * 0.05, 7.0)) - 0.5) * 6.0;
	if (s.y > mid_top) {
		vec3 mg = pick(w, vec3(0.35, 0.55, 0.18), vec3(0.65, 0.52, 0.20), vec3(0.85, 0.88, 0.94), vec3(0.42, 0.62, 0.30));
		mg *= 0.75 + 0.35 * hash(floor(vec2(mx, s.y)));
		col = mix(mg, far_color(vec2(s.x, 80.0), w), 0.25);
	}

	// playable ground
	float wx = s.x + cam_x;
	float base = base_ground(wx);
	bool rock = wx > ROCK.x && wx < ROCK.y;
	float top = rock ? ROCK.z : base;
	float blade_x = floor(wx + sin(t * 1.5 + wx * 0.1) * wd * 0.6);
	float tip = top - hash(vec2(blade_x, 3.0)) * 3.0 * (1.0 - w.z);
	if (!in_gap(wx) && s.y > tip) {
		vec3 g = pick(w, vec3(0.32, 0.58, 0.12), vec3(0.75, 0.56, 0.16), vec3(0.88, 0.91, 0.97), vec3(0.40, 0.68, 0.28));
		vec3 g_hi = pick(w, vec3(0.70, 0.92, 0.25), vec3(1.0, 0.78, 0.30), vec3(1.0), vec3(0.80, 0.95, 0.45));
		float depth = s.y - top;
		float dapple = smoothstep(0.45, 0.7, fbm(vec2(wx * 0.06 + t * 0.08 * wd, s.y * 0.12)));
		g = mix(g * mix(0.65, 0.97, w.z), g_hi, dapple * 0.8 * (1.0 - w.z * 0.6));
		g *= (0.8 + 0.35 * hash(floor(vec2(wx, s.y)))) * (1.0 - clamp(depth / 50.0, 0.0, 0.3));
		float sh = 0.0;
		for (int i = 0; i < 3; i++) sh = max(sh, exp(-abs(wx - TREES[i] + 8.0) / 40.0));
		g *= 1.0 - 0.45 * sh * lush;
		g = mix(g, vec3(0.85, 0.30, 0.08), step(0.9, hash(floor(vec2(wx / 2.0, s.y / 2.0)))) * w.y * 0.8);
		g = mix(g, vec3(1.0, 0.65, 0.85), step(0.96, hash(floor(vec2(wx, s.y)) + 3.1)) * w.w);
		if (rock && s.y > ROCK.z + 2.0 && s.y < base + 1.0) {
			vec3 stone = vec3(0.42, 0.42, 0.44) * (0.6 + 0.6 * fbm(vec2(wx, s.y) * 0.3));
			stone = mix(stone, vec3(0.25, 0.45, 0.20), smoothstep(0.6, 0.75, noise(vec2(wx, s.y) * 0.2)) * (1.0 - w.z));
			g = stone * (wx - ROCK.x < 3.0 ? 1.25 : 1.0);
		}
		col = g;
	}
	// inlet water / ice
	if (in_gap(wx) && s.y > WATER_Y) {
		float dy = s.y - WATER_Y;
		vec3 water = mix(vec3(0.20, 0.55, 0.60), vec3(0.03, 0.18, 0.25), clamp(dy / 14.0, 0.0, 1.0));
		water *= 0.85 + 0.25 * step(0.7, sin(s.y * 1.3 + sin(wx * 0.08 + t * 1.3) * 2.0 + t * 2.0));
		water += vec3(0.9, 0.95, 0.85) * step(0.975, hash(floor(vec2(wx, s.y)) + floor(t * 8.0)));
		if (dy < 1.0) water += vec3(0.25);
		vec3 ice = vec3(0.80, 0.88, 0.95) * (0.85 + 0.15 * noise(vec2(wx, s.y) * 0.4));
		ice = mix(ice, vec3(1.0), smoothstep(0.03, 0.0, abs(noise(vec2(wx, s.y) * 0.15) - 0.5)) * 0.6);
		col = mix(water, ice, w.z);
	}

	// trees: trunk, arching branches, layered canopy lit from the top-left
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float tx = TREES[i];
		float dx = wx - tx;
		float gb = base_ground(tx);
		float cx = sin(s.y * 0.035 + fi) * 3.0;
		float hw = 6.0 + max(0.0, s.y - gb + 12.0) * 0.6;
		if (abs(dx - cx) < hw && s.y < gb + 2.0) {
			col = bark(vec2(dx, s.y), step(dx - cx, -hw + 2.5), w);
		}
		for (int b = 0; b < 3; b++) {
			float fb = float(b);
			float side = b == 1 ? -1.0 : 1.0;
			float sdx = dx * side;
			if (sdx > 0.0 && sdx < 60.0 + fb * 12.0) {
				float yb = 24.0 + fb * 9.0 - sdx * 0.25 + sdx * sdx * 0.006 + sin(t * 0.9 + fi) * wd * sdx * 0.01;
				float th = max(1.2, 3.2 - sdx * 0.035);
				if (abs(s.y - yb) < th) {
					col = vec3(0.24, 0.16, 0.10) + vec3(0.30, 0.22, 0.10) * step(s.y, yb - th + 1.0) * (1.0 - 0.5 * w.z);
					if (s.y < yb - th + 1.2) col = mix(col, vec3(0.95, 0.97, 1.0), w.z);
				}
			}
		}
		vec2 cp = vec2(wx, s.y);
		float shape = 1.0 - abs(dx) / 95.0 - max(0.0, s.y - 16.0) / 30.0;
		float sway = sin(t * 0.8 + fi) * wd * 2.0;
		float clump = fbm(cp * 0.045 + vec2(sway * 0.05, 0.0) + fi * 7.0) * 0.8 + fbm(cp * 0.14 + vec2(t * 0.1, 0.0)) * 0.35;
		float m = shape + clump - 1.15 + lush * 0.45;
		// bare twig tangle, shows as leaves thin out (winter), with snow on top
		float twig = smoothstep(0.06, 0.0, abs(noise(cp * vec2(0.05, 0.11) + fi * 4.0) - 0.5));
		if (shape + 0.35 > 0.0 && twig > 0.5 && s.y > 4.0) {
			vec3 tc = mix(vec3(0.22, 0.15, 0.10), vec3(0.95, 0.97, 1.0), w.z * step(0.55, hash(floor(cp))));
			col = mix(col, tc, 1.0 - lush * 0.8);
		}
		if (m > 0.0 && lush > 0.05) {
			vec3 dark = pick(w, vec3(0.08, 0.26, 0.06), vec3(0.55, 0.16, 0.03), vec3(0.3), vec3(0.20, 0.42, 0.16));
			vec3 hi = pick(w, vec3(0.75, 0.95, 0.30), vec3(1.0, 0.65, 0.18), vec3(0.9), vec3(0.95, 0.80, 0.88));
			float light = clamp((clump - 0.45) * 2.2 + (20.0 - s.y) * 0.02 - dx * 0.004, 0.0, 1.0);
			vec3 lc = mix(dark, hi, light);
			if (m < 0.06) lc = mix(lc, hi, 0.5);
			lc += hi * step(0.93, hash(floor(cp) + floor(t * 2.0))) * light * 0.6;
			// sky peeks through holes
			col = mix(col, lc, smoothstep(0.0, 0.04, m) * smoothstep(0.0, 0.3, lush));
		}
	}
	COLOR = vec4(col, 1.0);
}
