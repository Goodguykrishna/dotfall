shader_type canvas_item;
// Crop field (scripts/world/objects/town_art.gd _field). TEXTURE = tilled soil (lit,
// alpha = field); crop_tex: r = light, g = height along the plant 0..1 (0 = base),
// b = crop (0 wheat, 1 cabbage), a = plant mask. Season: spring sprouts, summer green,
// autumn golden / ripe, winter bare stubble under snow.

global uniform float season;
global uniform float wind;

uniform sampler2D crop_tex : filter_nearest;

void fragment() {
	vec4 soil = texture(TEXTURE, UV);
	float s = mod(season, 4.0);
	vec4 w = vec4(max(0.0, 1.0 - min(s, 4.0 - s)), max(0.0, 1.0 - abs(s - 1.0)),
		max(0.0, 1.0 - abs(s - 2.0)), max(0.0, 1.0 - abs(s - 3.0)));
	vec3 col = soil.rgb;
	vec4 cr = texture(crop_tex, UV);
	float grow = dot(w, vec4(1.0, 1.0, 0.0, 0.4));
	bool stub = cr.a > 0.5 && cr.g < 0.25 && w.z > 0.3;
	if (soil.a < 0.5 && !(cr.a > 0.5 && (cr.g < grow || stub))) {
		discard;
	}
	if (cr.a > 0.5 && cr.g < grow) {
		vec3 su;
		vec3 au;
		vec3 sp = mix(vec3(0.20, 0.45, 0.12), vec3(0.55, 0.85, 0.35), cr.r);
		if (cr.b < 0.5) {
			su = mix(vec3(0.16, 0.40, 0.10), vec3(0.55, 0.80, 0.25), cr.r);
			au = mix(vec3(0.62, 0.42, 0.12), vec3(1.0, 0.84, 0.38), cr.r);
		} else {
			su = mix(vec3(0.12, 0.36, 0.14), vec3(0.50, 0.82, 0.42), cr.r);
			au = mix(vec3(0.28, 0.30, 0.16), vec3(0.62, 0.78, 0.40), cr.r);
		}
		col = (su * w.x + au * w.y + sp * w.w) / max(0.001, w.x + w.y + w.w);
	} else if (stub) {
		col = vec3(0.55, 0.45, 0.28) * (0.6 + 0.4 * cr.r);  // stubble
	}
	float snow = clamp(w.z * 1.6 - 0.4, 0.0, 1.0);
	if (snow > 0.0 && soil.a > 0.5 && !stub) {
		col = mix(col, mix(vec3(0.62, 0.68, 0.82), vec3(0.92, 0.95, 1.0), soil.r * 1.4), snow * 0.9);
	}
	COLOR = vec4(col * mix(vec3(1.0), vec3(0.86, 0.9, 0.97), w.z * 0.5), 1.0);
}
