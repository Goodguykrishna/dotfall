shader_type canvas_item;
// Animated dot-matrix field for the main menu: drifting waves of light over a dark grid.
uniform float pitch = 16.0;
uniform vec2 size = vec2(1920.0, 1080.0);
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 cell = floor(lp / pitch);
	vec2 c = fract(lp / pitch) - 0.5;
	float t = TIME * 0.06;
	float n = noise(cell * 0.06 + vec2(t, t * 0.7)) * 0.65 + noise(cell * 0.15 - vec2(t * 1.6, 0.0)) * 0.35;
	float wave = 0.5 + 0.5 * sin(cell.x * 0.08 + cell.y * 0.05 - TIME * 0.5);
	float lum = smoothstep(0.45, 0.95, n) * (0.55 + 0.45 * wave);
	float twinkle = step(0.985, hash(cell + floor(TIME * 0.7))) * 0.5;
	lum = max(lum, twinkle * hash(cell));
	vec2 uv = lp / size;
	float vig = smoothstep(1.05, 0.25, length((uv - 0.5) * vec2(1.3, 1.0)));
	float r = mix(0.1, 0.22, lum);
	float d = 1.0 - smoothstep(r - 0.05, r + 0.03, length(c));
	vec3 col = mix(vec3(0.25, 0.85, 0.8), vec3(1.0, 0.78, 0.45), smoothstep(0.5, 1.0, noise(cell * 0.03 - t)));
	vec3 bg = vec3(0.012, 0.02, 0.028);
	COLOR = vec4(bg + col * d * (0.08 + lum * 0.55) * vig, 1.0);
}
