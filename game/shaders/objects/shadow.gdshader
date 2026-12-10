shader_type canvas_item;
// Ground shadow under an object: r = contact shadow, g = canopy shadow that thins
// with the leaves (deciduous trees cast little canopy shadow in winter).

global uniform float season;
uniform float leaf_mode = 0.0;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float s = mod(season, 4.0);
	vec4 w = vec4(max(0.0, 1.0 - min(s, 4.0 - s)), max(0.0, 1.0 - abs(s - 1.0)),
		max(0.0, 1.0 - abs(s - 2.0)), max(0.0, 1.0 - abs(s - 3.0)));
	float dens = leaf_mode > 0.5 ? 1.0 : dot(w, vec4(1.0, 0.6, 0.15, 0.85));
	float a = max(t.r, t.g * dens);
	COLOR = vec4(0.01, 0.04, 0.03, a * 0.62);
}
