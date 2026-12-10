shader_type canvas_item;
// Subtle dot grid over a panel's stylebox (dots in local px, so they scale with the layout).
uniform float pitch = 9.0;
uniform float strength = 0.07;
uniform vec4 dot_color : source_color = vec4(0.45, 1.0, 0.92, 1.0);
varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 c = fract(lp / pitch) - 0.5;
	float d = 1.0 - smoothstep(0.09, 0.17, length(c));
	COLOR.rgb = mix(COLOR.rgb, dot_color.rgb, d * strength * step(0.5, COLOR.a));
}
