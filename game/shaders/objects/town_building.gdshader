shader_type canvas_item;
// Baked town building / prop (scripts/world/objects/town_art.gd). aux_tex: r window glass
// (glows with light_level = lantern_level 0..2), g snow order (snows when g < winter
// amount), b fire (flickers, scaled by fire_level), a snow shade. Silhouette top edges
// also catch snow; winter cools the colours like the nature shader.

global uniform float season;

uniform sampler2D aux_tex : filter_nearest;
uniform float light_level = 1.0;
uniform float fire_level = 1.0;

varying vec2 origin;

void vertex() {
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.5) {
		discard;
	}
	vec4 a = texture(aux_tex, UV);
	float s = mod(season, 4.0);
	float wz = max(0.0, 1.0 - abs(s - 2.0));
	vec3 col = c.rgb * mix(vec3(1.0), vec3(0.84, 0.88, 0.97), wz);
	float snow = clamp(wz * 1.6 - 0.4, 0.0, 1.0);
	float ph = origin.x * 0.031 + origin.y * 0.017;
	if (a.r > 0.0) {
		float lv = clamp(light_level, 0.0, 2.0);
		float fl = 0.95 + 0.05 * sin(TIME * 4.0 + ph * 7.0 + UV.x * 9.0);
		vec3 dim = vec3(0.30, 0.15, 0.07);
		vec3 warm = vec3(1.0, 0.66, 0.30);
		vec3 hot = vec3(1.3, 1.02, 0.62);
		vec3 g = lv < 1.0 ? mix(dim, warm, lv) : mix(warm, hot, lv - 1.0);
		col = g * (0.55 + 0.45 * a.r) * fl;
	} else if (a.b > 0.0) {
		float t = TIME * 6.0 + ph * 5.0;
		float fl = 0.82 + 0.12 * sin(t + UV.y * 31.0) + 0.08 * sin(t * 2.3 + UV.x * 43.0);
		float h = clamp(a.b * fl, 0.0, 1.0);
		vec3 f = mix(vec3(0.55, 0.10, 0.03), mix(vec3(1.0, 0.45, 0.10), vec3(1.25, 1.0, 0.6),
			smoothstep(0.6, 1.0, h)), smoothstep(0.0, 0.6, h));
		col = f * (0.3 + 0.7 * clamp(fire_level, 0.0, 1.5));
	} else if (snow > 0.0) {
		float sh = -1.0;
		if (a.g > 0.0 && a.g < snow * 1.05) {
			sh = a.a;
		} else if (a.g == 0.0 && snow > 0.5 && texture(TEXTURE, UV - vec2(0.0, TEXTURE_PIXEL_SIZE.y)).a < 0.5) {
			sh = 0.85;
		}
		if (sh >= 0.0) {
			col = mix(vec3(0.58, 0.64, 0.80), vec3(0.94, 0.96, 1.0), sh);
		}
	}
	COLOR = vec4(col, 1.0);
}
