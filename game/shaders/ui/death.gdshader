shader_type canvas_item;
// Darkness that eats the screen dot by dot. progress 0 = clear, 1 = fully dark.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float pitch = 18.0;
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 15731.743);
}

void fragment() {
	vec2 cell = floor(lp / pitch);
	vec2 c = fract(lp / pitch) - 0.5;
	float start = hash(cell) * 0.6;
	float k = clamp((progress - start) / 0.4, 0.0, 1.0);
	// each cell's dark dot grows until it covers the cell (radius 0.71 = corner)
	float r = k * 0.75;
	float cover = 1.0 - smoothstep(r - 0.04, r + 0.02, length(c));
	float a = max(cover, progress * 0.35) * step(0.001, progress);
	// faint embers left on the dark grid
	float ember = (1.0 - smoothstep(0.05, 0.12, length(c))) * step(0.93, hash(cell + 3.1)) * smoothstep(0.6, 1.0, progress);
	vec3 col = mix(vec3(0.0, 0.01, 0.015), vec3(1.0, 0.75, 0.45), ember * 0.6);
	COLOR = vec4(col, a);
}
