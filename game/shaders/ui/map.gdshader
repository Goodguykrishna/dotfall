shader_type canvas_item;
// World map drawn as glowing dots, with fog of war. Drawn via draw_texture_rect(map_tex, rect):
// UV spans the whole world. Optional circular mask (minimap) in local px.
uniform sampler2D map_tex : filter_linear;
uniform sampler2D fog_tex : filter_linear;
uniform float pitch = 6.0;
uniform vec2 rect_pos = vec2(0.0);
uniform vec2 rect_size = vec2(500.0);
uniform vec3 mask = vec3(0.0);  // xy center, z radius (0 = off)
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 cell = floor(lp / pitch);
	vec2 c = fract(lp / pitch) - 0.5;
	vec2 uv = ((cell + 0.5) * pitch - rect_pos) / rect_size;
	vec3 col = texture(map_tex, uv).rgb;
	float fog = smoothstep(0.25, 0.75, texture(fog_tex, uv).r);
	float d = 1.0 - smoothstep(0.30, 0.42, length(c));
	vec3 seen = col * (0.35 + 0.85 * d) + col * 0.08;
	float shimmer = 0.5 + 0.5 * sin(TIME * 1.3 + hash(cell) * 6.28);
	float fd = 1.0 - smoothstep(0.08, 0.16, length(c));
	vec3 dark = vec3(0.02, 0.035, 0.045) + vec3(0.18, 0.4, 0.42) * fd * (0.12 + 0.1 * shimmer);
	vec3 outc = mix(mix(dark, seen, 0.3), seen, fog);  // unexplored stays faintly visible
	float a = 1.0;
	if (mask.z > 0.0) {
		a = 1.0 - smoothstep(mask.z - 1.5, mask.z, length(lp - mask.xy));
	}
	COLOR = vec4(outc, a * COLOR.a);
}
