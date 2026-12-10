shader_type canvas_item;
// Fast-travel veil: the screen dissolves into growing dark dots (random per-dot delay).
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float pitch = 14.0;  // physical px

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 g = FRAGCOORD.xy / pitch;
	vec2 cell = floor(g);
	float d = length(fract(g) - 0.5);
	float t = clamp((progress - hash(cell) * 0.45) / 0.55, 0.0, 1.0);
	float r = t * 0.75;  // 0.71 covers the whole cell
	float a = 1.0 - smoothstep(r - 0.08, r, d);
	float rim = (1.0 - smoothstep(0.0, 0.06, abs(d - r))) * step(0.01, t) * (1.0 - t);
	COLOR = vec4(mix(vec3(0.0, 0.012, 0.02), vec3(0.42, 0.93, 0.87), rim * 0.6), max(a, rim * 0.8));
}
