shader_type canvas_item;
// Chimney smoke: round puffs rise from the bottom (at the chimney mouth), grow, drift
// right with the wind and fade. Drawn on a blank texture, one fragment per dot.

global uniform float wind;

uniform float rate = 0.2;

varying vec2 origin;

void vertex() {
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 sz = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 p = floor(UV * sz) + 0.5;
	float ph = fract(origin.x * 0.137 + origin.y * 0.071);
	float a = 0.0;
	float lit = 0.0;
	for (int i = 0; i < 5; i++) {
		float t = fract(TIME * rate + float(i) / 5.0 + ph);
		float r = 1.2 + 3.2 * t;
		vec2 c = vec2(6.0 + (0.3 + wind * 0.7) * t * t * (sz.x - 12.0) + sin(TIME * 1.3 + float(i) * 2.1) * t * 1.5,
			sz.y - 1.5 - t * (sz.y - 7.0));
		vec2 d = p - c;
		float q = length(d) / r;
		float aa = (1.0 - t) * smoothstep(0.0, 0.08, t);
		if (q < 1.0 && aa > a) {
			a = aa;
			lit = clamp(0.55 - 0.45 * (d.x + d.y) / r, 0.0, 1.0);
		}
	}
	if (a < 0.1) {
		discard;
	}
	COLOR = vec4(mix(vec3(0.36, 0.36, 0.40), vec3(0.80, 0.80, 0.82), lit), a * 0.75);
}
