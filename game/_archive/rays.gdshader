shader_type canvas_item;
render_mode blend_add;
// Additive light: slow diagonal sun rays from the top-left, with dust motes drifting in them.
#include "res://shaders/common.gdshaderinc"

void fragment() {
	vec2 s = floor(UV * RES) + 0.5;
	vec4 w = seasons();
	float t = TIME;
	float r = fbm(vec2((s.x + s.y * 0.55 + cam_x * 0.2) * 0.035 + t * 0.03, t * 0.05));
	float ray = smoothstep(0.52, 0.8, r) * smoothstep(140.0, 0.0, s.y);
	float strength = w.x * 0.28 + w.w * 0.24 + w.y * 0.2 + w.z * 0.08;
	float mote = step(0.993, hash(floor(s + vec2(t * 3.0, t * 1.2)))) * ray;
	COLOR = vec4(vec3(1.0, 0.95, 0.75) * (ray * strength + mote * 0.8), 1.0);
}
