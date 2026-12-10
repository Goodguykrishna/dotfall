shader_type canvas_item;
render_mode blend_add;
// Additive light (lantern halo, light pool, forge glow): the texture times the node's
// modulate (strength set from lantern_level in GDScript), with a gentle pulse.

uniform float pulse = 0.08;

varying vec2 origin;

void vertex() {
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
}

void fragment() {
	float ph = origin.x * 0.13 + origin.y * 0.07;
	float p = 1.0 + pulse * sin(TIME * 2.1 + ph) + pulse * 0.5 * sin(TIME * 5.3 + ph * 1.7);
	vec4 t = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(t.rgb * t.a * p, 1.0);
}
