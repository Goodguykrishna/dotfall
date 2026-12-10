shader_type canvas_item;
// Front layers (over the player): hanging willow strands swaying in the wind,
// out-of-focus foreground grass and leaves, butterflies, and seasonal particles.
#include "res://shaders/common.gdshaderinc"

void fragment() {
	vec2 s = floor(UV * RES) + 0.5;
	vec4 w = seasons();
	float t = TIME;
	float wd = wind(t);
	float lush = leafiness(w);
	float wx = s.x + cam_x;
	vec4 outc = vec4(0.0);
	float near = smoothstep(6.0, 16.0, length((s - player_pos) * vec2(1.0, 0.7)));

	// willow strands
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float tx = TREES[i];
		float yy = s.y - 30.0;
		if (yy > 0.0) {
			float off = sin(t * 1.1 + fi * 2.0) * wd * yy * 0.06 + sin(t * 2.3 + s.y * 0.08 + fi) * yy * 0.012;
			float cx = floor(wx - off);
			float dx = cx - tx;
			float hs = hash(vec2(cx, fi));
			if (abs(dx) > 8.0 && abs(dx) < 80.0 && hs > 0.42) {
				float len = (20.0 + hash(vec2(cx, 9.0)) * 50.0 - abs(dx) * 0.2) * (0.35 + 0.65 * lush);
				if (yy < len) {
					float bead = step(0.28 + w.z * 0.5, hash(vec2(cx, s.y) + 3.0));
					vec3 dark = pick(w, vec3(0.30, 0.55, 0.08), vec3(0.80, 0.35, 0.05), vec3(0.25, 0.20, 0.17), vec3(0.45, 0.70, 0.30));
					vec3 hi = pick(w, vec3(0.80, 0.98, 0.35), vec3(1.0, 0.72, 0.25), vec3(0.95, 0.97, 1.0), vec3(0.95, 0.85, 0.90));
					float lt = clamp(0.3 + hash(vec2(cx, 4.0)) * 0.5 - dx * 0.004 + yy / len * 0.3, 0.0, 1.0);
					vec3 c = mix(dark, hi, lt);
					outc = vec4(c, bead * mix(0.3, 1.0, near));
				}
			}
		}
	}

	// foreground grass (closer than the player, out of focus)
	float gx = s.x + cam_x * 1.35;
	float gtop = 140.0 - fbm(vec2(gx * 0.08, 5.0)) * 12.0;
	if (s.y > gtop) {
		vec3 fg = pick(w, vec3(0.10, 0.22, 0.05), vec3(0.30, 0.18, 0.05), vec3(0.55, 0.58, 0.64), vec3(0.14, 0.28, 0.10));
		outc = vec4(fg * (0.8 + 0.4 * fbm(vec2(gx, s.y) * 0.1)), 1.0);
	}
	// foreground leaves hanging into the top of the frame
	float lx = s.x + cam_x * 1.5;
	float ltop = fbm(vec2(lx * 0.025, 2.0)) * 26.0 - 8.0;
	if (s.y < ltop) {
		vec3 fl = pick(w, vec3(0.08, 0.20, 0.05), vec3(0.35, 0.12, 0.03), vec3(0.12, 0.10, 0.09), vec3(0.15, 0.30, 0.12));
		float holes = step(1.0 - lush * 0.9 - 0.1, fbm(vec2(lx, s.y) * 0.12));
		outc = mix(outc, vec4(fl * (0.8 + 0.5 * fbm(vec2(lx, s.y) * 0.08)), 1.0), holes);
	}

	// butterflies (summer and spring)
	for (int b = 0; b < 2; b++) {
		float fb = float(b);
		vec2 c = vec2(mod(60.0 + t * 9.0 + fb * 300.0, WORLD_W) - cam_x,
				96.0 + sin(t * 0.7 + fb) * 14.0 + sin(t * 2.1 + fb) * 3.0);
		float flap = abs(sin(t * 14.0 + fb));
		vec2 d = abs(s - c);
		if (d.y < 1.0 && d.x < 0.5 + flap * 1.5) {
			vec3 bc = b == 0 ? vec3(1.0, 0.95, 0.6) : vec3(0.9, 0.95, 1.0);
			outc = mix(outc, vec4(bc, 1.0), w.x + w.w);
		}
	}

	// seasonal particles: fireflies / leaves / snow / petals
	vec3 pcol = pick(w, vec3(1.0, 0.95, 0.55), vec3(1.0, 0.50, 0.10), vec3(1.0), vec3(1.0, 0.72, 0.85));
	float fall = 4.0 * w.x + 18.0 * w.y + 14.0 * w.z + 10.0 * w.w;
	for (int l = 0; l < 2; l++) {
		float fl2 = float(l);
		float cs = 13.0 + fl2 * 7.0;
		vec2 q = s + vec2(cam_x * (0.8 + fl2 * 0.4), 0.0) - vec2(wd * 10.0, fall) * t * (0.7 + fl2 * 0.5) - fl2 * 37.0;
		vec2 cell = floor(q / cs);
		float h = hash(cell + fl2 * 11.0);
		vec2 pc = vec2(hash(cell + 1.3), hash(cell + 2.7)) * cs + vec2(sin(t * 2.0 + h * 6.28) * 2.0, 0.0);
		float on = step(length(mod(q, cs) - pc), 0.8) * step(0.5, h);
		float amt = w.x * step(0.2, sin(t * 3.0 + h * 20.0)) + w.y + w.z + w.w * 0.8;
		if (on * amt > 0.3) outc = vec4(pcol, 1.0);
	}
	COLOR = outc;
}
