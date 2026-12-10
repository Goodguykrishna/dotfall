shader_type canvas_item;
render_mode blend_add;
// Overlay (additive, above entities): soft diagonal sun rays from the top-left with dust
// motes drifting inside them, plus summer fireflies. Kept faint so nothing washes out.

global uniform float season;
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

void fragment() {
	vec2 sp = floor(UV * screen_dots) + 0.5;
	vec2 wp = cam_origin + sp;
	float t = TIME;
	vec4 w = seasons(mod(season, 4.0));

	// rays: bands along (0.55, 1) anchored loosely to the world (parallax 0.5)
	vec2 rp = sp + cam_origin * 0.5;
	float u = rp.x - rp.y * 0.55;
	float bands = noise(vec2(u * 0.035 + t * 0.05, t * 0.03)) * 0.65 + noise(vec2(u * 0.09 - t * 0.04, 1.0)) * 0.35;
	float ray = smoothstep(0.55, 0.85, bands);
	ray *= smoothstep(0.15, 0.6, noise(vec2(u * 0.01, rp.y * 0.012 + t * 0.02) + 7.0)); // rays fade along their length
	ray *= 1.0 - 0.45 * UV.y;                                                           // brighter towards the sun
	vec3 sun = w.x * vec3(1.0, 0.95, 0.70) * 0.14 + w.y * vec3(1.0, 0.72, 0.38) * 0.13
		+ w.z * vec3(0.75, 0.85, 1.0) * 0.05 + w.w * vec3(0.95, 1.0, 0.78) * 0.12;
	vec3 col = sun * ray;

	// dust motes: sparse twinkling specks that only show inside rays
	vec2 mq = floor(wp + vec2(t * 2.0, -t * 0.7) + vec2(sin(t * 0.5 + wp.y * 0.05), 0.0) * 2.0);
	float mote = step(0.993, hash(mq)) * (0.5 + 0.5 * sin(t * 2.5 + hash(mq + 3.0) * 30.0));
	col += sun * 6.0 * mote * ray;

	// fireflies (summer, a touch in spring): slow wander, pulse on and off
	vec2 fq = wp / 40.0;
	vec2 fc = floor(fq);
	float fh = hash(fc + 9.0);
	if (fh < 0.5 * w.x + 0.15 * w.w) {
		vec2 ctr = fc * 40.0 + 20.0 + vec2(sin(t * 0.7 + fh * 40.0), cos(t * 0.53 + fh * 70.0)) * 14.0;
		float dd = length(floor(wp) + 0.5 - floor(ctr) - 0.5);
		float pulse = max(0.0, sin(t * 1.6 + fh * 60.0));
		col += vec3(0.75, 1.0, 0.35) * (step(dd, 0.5) * 0.9 + exp(-dd * dd * 0.6) * 0.25) * pulse;
	}
	COLOR = vec4(col, 1.0);
}
