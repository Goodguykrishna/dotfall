shader_type canvas_item;
// Floating light shard: bobs up and down and pulses.

varying vec2 origin;

void vertex() {
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	VERTEX.y += round(sin(TIME * 2.2 + origin.x * 0.1) * 1.5);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float pulse = 0.85 + 0.15 * sin(TIME * 3.0 + origin.y * 0.1);
	COLOR = vec4(min(c.rgb * (0.9 + 0.2 * pulse), vec3(1.0)), c.a);
}
