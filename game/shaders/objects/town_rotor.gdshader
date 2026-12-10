shader_type canvas_item;
// Turning wheel drawn per dot on a blank texture: mode 0 = water-mill wheel (rim, spokes,
// paddles, white water at the bottom), mode 1 = windmill sails (four lattice blades).
// Lit from the top-left; speed in radians per second.

global uniform float season;

uniform float mode = 0.0;
uniform float speed = 0.6;
uniform float radius = 12.0;

void fragment() {
	vec2 sz = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 p = floor(UV * sz) + 0.5 - sz * 0.5;
	float r = length(p);
	float ang = atan(p.y, p.x) - TIME * speed;
	float lt = clamp(0.75 - 0.25 * (p.x + p.y) / radius, 0.45, 1.1);
	float s = mod(season, 4.0);
	float wz = max(0.0, 1.0 - abs(s - 2.0));
	vec3 col = vec3(0.0);
	bool hit = false;
	if (mode < 0.5) {
		vec3 wood = vec3(0.50, 0.34, 0.20);
		float seg = mod(ang, 6.2831853 / 8.0) * radius;
		if (r < 2.0) {
			col = vec3(0.22, 0.21, 0.24) * 1.3; hit = true;
		} else if (r > radius - 2.5 && r < radius) {
			col = wood * (r > radius - 1.0 ? 0.75 : 1.05); hit = true;
		} else if (r <= radius - 2.5 && abs(sin((ang) * 4.0)) * r < 0.9) {
			col = wood * 0.9; hit = true;
		} else if (r >= radius && r < radius + 3.0 && seg < 2.2) {
			col = wood * 1.15; hit = true;
		}
		col *= lt;
		if (p.y > radius - 4.0 && abs(p.x) < radius + 2.0) {
			float fo = sin(p.x * 1.7 + TIME * 9.0) + sin(p.x * 0.9 - TIME * 6.0);
			if (fo > 0.6 - (p.y - radius + 4.0) * 0.6) {
				col = vec3(0.85, 0.95, 1.0); hit = true;
			}
		}
	} else {
		float k = mod(ang, 6.2831853 / 4.0) - 0.785398;
		float w = abs(sin(k)) * r;  // distance from the blade axis
		if (r < 2.5) {
			col = vec3(0.30, 0.22, 0.15) * 1.2; hit = true;
		} else if (r < radius) {
			if (w < 0.9) {
				col = vec3(0.48, 0.33, 0.20); hit = true;
			} else if (w < 5.0 && r > 5.0 && sin(k) > 0.0) {
				bool lat = mod(r, 4.0) < 1.0 || w > 4.0;
				col = lat ? vec3(0.45, 0.31, 0.19) : mix(vec3(0.90, 0.86, 0.76), vec3(0.97, 0.98, 1.0), wz);
				hit = true;
			}
		}
		col *= lt;
	}
	if (!hit) {
		discard;
	}
	COLOR = vec4(col * mix(vec3(1.0), vec3(0.84, 0.88, 0.97), wz), 1.0);
}
