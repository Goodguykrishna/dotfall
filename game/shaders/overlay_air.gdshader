shader_type canvas_item;
// Overlay (normal blend, above entities): drifting cloud shadows and seasonal particles
// (summer pollen, autumn tumbling leaves, winter snow, spring petals). World-anchored,
// drift with TIME*constant; wind only scales the sway (it changes over time).

global uniform float season;
global uniform float wind;
global uniform vec2 cam_origin;
global uniform vec2 screen_dots;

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

vec4 seasons(float s) {
	vec4 d = abs(vec4(s) - vec4(0.0, 1.0, 2.0, 3.0));
	d = min(d, 4.0 - d);
	return max(vec4(0.0), 1.0 - d);
}

// One particle per cell of size C drifting at vel. Returns (shape hit, cell hash, shadow hit).
// shape: 0 dot, 1 tumbling 2x1 leaf, 2 plus-shaped flake
vec3 layer(vec2 wp, float C, vec2 vel, float sway, float density, float shape, float t, float salt) {
	vec2 q = wp - vel * t;
	vec2 cell = floor(q / C);
	float h = hash(cell + salt);
	if (h > density) return vec3(0.0);
	float h2 = hash(cell + salt + 17.0);
	vec2 ctr = cell * C + C * (0.3 + 0.4 * vec2(h2, hash(cell + salt + 31.0)));
	ctr += vec2(sin(t * 1.4 + h2 * 40.0), cos(t * 0.9 + h * 50.0) * 0.4) * sway * (0.5 + wind * 0.6);
	vec2 l = floor(q) - floor(ctr);
	vec2 ls = l - vec2(2.0, 4.0); // shadow, cast down-right onto the ground
	float hit;
	float sh;
	if (shape < 0.5) {
		hit = float(l == vec2(0.0));
		sh = float(ls == vec2(0.0));
	} else if (shape < 1.5) {
		bool flat_l = sin(t * 3.0 + h2 * 30.0) > 0.0; // tumble: lying or edge-on
		vec2 e = flat_l ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
		hit = float(l == vec2(0.0) || l == e);
		sh = float(ls == vec2(0.0) || ls == e);
	} else {
		hit = float(abs(l.x) + abs(l.y) < 1.5 && h2 > 0.5 || l == vec2(0.0));
		sh = 0.0;
	}
	return vec3(hit, h2, sh);
}

void fragment() {
	vec2 wp = cam_origin + floor(UV * screen_dots) + 0.5;
	float t = TIME;
	vec4 w = seasons(mod(season, 4.0));

	// (cloud shadows removed: they read as random dark patches)
	vec4 o = vec4(0.0);

	// particles (front to back: first hit wins)
	vec3 p;
	float sh_a = 0.0;
	// autumn leaves
	p = layer(wp, 26.0, vec2(11.0, 6.0), 4.0, 0.45 * w.y, 1.0, t, 1.0);
	if (p.x > 0.0) {
		vec3 lc = p.y > 0.66 ? vec3(0.95, 0.42, 0.10) : (p.y > 0.33 ? vec3(0.98, 0.72, 0.20) : vec3(0.70, 0.18, 0.08));
		o = vec4(lc, 0.95);
	}
	sh_a = max(sh_a, p.z * 0.22);
	// spring petals
	if (o.a < 0.9) {
		p = layer(wp, 28.0, vec2(8.0, 4.0), 4.0, 0.35 * w.w, 1.0, t, 2.0);
		if (p.x > 0.0) o = vec4(p.y > 0.5 ? vec3(1.0, 0.78, 0.9) : vec3(1.0, 0.96, 0.98), 0.9);
		sh_a = max(sh_a, p.z * 0.16);
	}
	// winter snow: near (bigger, faster) and far layers
	if (o.a < 0.9) {
		p = layer(wp, 16.0, vec2(4.0, 14.0), 3.0, 0.55 * w.z, 2.0, t, 3.0);
		if (p.x > 0.0) o = vec4(0.96, 0.98, 1.0, 0.9);
	}
	if (o.a < 0.9) {
		p = layer(wp, 9.0, vec2(3.0, 8.0), 2.0, 0.45 * w.z, 0.0, t, 4.0);
		if (p.x > 0.0) o = vec4(0.9, 0.94, 1.0, 0.55);
	}
	// summer pollen: sparse, slow, faint
	if (o.a < 0.9) {
		p = layer(wp, 30.0, vec2(3.0, -1.5), 5.0, 0.35 * w.x + 0.1 * w.w, 0.0, t, 5.0);
		if (p.x > 0.0) o = vec4(1.0, 0.97, 0.7, 0.45 + 0.3 * sin(t * 2.0 + p.y * 30.0));
	}
	// particle shadows only darken where nothing brighter was drawn
	if (o.a < 0.5) o = vec4(0.02, 0.04, 0.06, max(o.a, sh_a));
	COLOR = o;
}
