shader_type canvas_item;
// Baked nature object (scripts/world/objects/art.gd): wood/stone in TEXTURE, leaves in
// leaf_tex. Wind bends it more the higher it is (base fixed); hanging strands swing
// extra; season recolours and thins the leaves; winter puts snow on top edges.

global uniform float season;
global uniform float wind;

uniform sampler2D leaf_tex : filter_nearest;
uniform sampler2D wood_tex : filter_nearest;
uniform vec2 base_px = vec2(0.0);
uniform float sway_amp = 0.0;
uniform float sway_h = 64.0;
uniform float strand_top = -1.0;  // texture row where hanging strands start (<0: none)
uniform float leaf_mode = 0.0;    // 0 deciduous, 1 evergreen, 2 dry (stays, browns)
uniform vec3 leaf_tint = vec3(1.0);
uniform vec3 whip_color = vec3(0.55, 0.5, 0.25);
uniform vec3 special_a = vec3(0.6, 0.05, 0.08);
uniform vec3 special_b = vec3(1.0, 0.3, 0.25);
uniform vec4 special_vis = vec4(1.0, 1.0, 0.0, 0.0);
uniform float blossom = 0.0;
uniform float snow_depth = 2.0;

varying vec2 origin;

void vertex() {
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
}

vec4 season_w() {
	float s = mod(season, 4.0);
	return vec4(max(0.0, 1.0 - min(s, 4.0 - s)), max(0.0, 1.0 - abs(s - 1.0)),
		max(0.0, 1.0 - abs(s - 2.0)), max(0.0, 1.0 - abs(s - 3.0)));
}

vec4 texel(sampler2D t, vec2 p, vec2 tsz) {
	vec2 uv = p * tsz;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return vec4(0.0);
	}
	return texture(t, uv);
}

float bend_off(float h, float g) {
	float b = clamp(h / sway_h, 0.0, 1.0);
	return sway_amp * g * b * b;
}

vec3 leaf_col(float lt, float g, vec4 w, float mode, float ph) {
	lt = clamp(lt + 0.07 * sin(TIME * 4.0 + g * 53.0 + ph) * wind, 0.0, 1.0);
	lt = floor(lt * 4.99) / 4.0;
	vec3 su = mix(vec3(0.07, 0.22, 0.08), vec3(0.60, 0.88, 0.30), lt);
	vec3 au = mix(mix(vec3(0.38, 0.07, 0.04), vec3(0.42, 0.20, 0.03), g),
		mix(vec3(1.0, 0.42, 0.14), vec3(1.0, 0.80, 0.26), g), lt);
	vec3 wi = mix(vec3(0.04, 0.14, 0.12), vec3(0.30, 0.48, 0.40), lt);
	vec3 sp = mix(vec3(0.12, 0.34, 0.10), vec3(0.72, 1.0, 0.45), lt);
	if (mode > 1.5) {
		au = mix(vec3(0.34, 0.24, 0.10), vec3(0.95, 0.78, 0.40), lt);
		wi = mix(vec3(0.26, 0.20, 0.14), vec3(0.74, 0.64, 0.46), lt);
	} else if (mode > 0.5) {
		au = mix(su, au, 0.2);
	}
	vec3 c = su * w.x + au * w.y + wi * w.z + sp * w.w;
	return c * leaf_tint;
}

// Object colour at texel p (pixel-centre coords), with wind applied.
vec4 obj(sampler2D main, vec2 p, vec2 tsz, float g, float ph, vec4 w, float dens) {
	if (strand_top >= 0.0 && p.y > strand_top) {
		float d = p.y - strand_top;
		float so = bend_off(base_px.y - strand_top, g)
			+ g * d * 0.09 * (0.7 + 0.3 * sin(TIME * 2.3 + p.x * 0.37 + ph));
		vec4 s = texel(leaf_tex, vec2(floor(p.x - so) + 0.5, p.y), tsz);
		if (s.a > 0.5 && s.b > 0.9) {
			if (s.g < dens) {
				return vec4(leaf_col(s.r, s.g, w, leaf_mode, ph), 1.0);
			}
			return vec4(whip_color * (0.75 + 0.5 * s.r), 1.0);
		}
	}
	vec2 q = vec2(floor(p.x - bend_off(base_px.y - p.y, g)) + 0.5, p.y);
	vec4 l = texel(leaf_tex, q, tsz);
	if (l.a > 0.5 && l.b < 0.9) {
		if (l.b > 0.5) {
			return vec4(leaf_col(l.r, 0.5, w, 2.0, ph), 1.0);
		}
		if (l.b > 0.2 && dot(w, special_vis) > 0.5) {
			return vec4(mix(special_a, special_b, l.r), 1.0);
		}
		if (l.g < dens) {
			vec3 c = leaf_col(l.r, l.g, w, leaf_mode, ph);
			if (fract(l.g * 137.0) < blossom) {
				c = mix(c, vec3(1.0, 0.80, 0.88) * (0.75 + 0.3 * l.r), w.w);
			}
			return vec4(c, 1.0);
		}
	}
	vec4 wd = texel(main, q, tsz);
	if (wd.a > 0.5) {
		return vec4(wd.rgb * mix(vec3(1.0), vec3(0.84, 0.88, 0.97), w.z), 1.0);
	}
	return vec4(0.0);
}

void fragment() {
	vec2 tsz = TEXTURE_PIXEL_SIZE;
	vec2 p = floor(UV / tsz) + 0.5;
	vec4 w = season_w();
	float dens = leaf_mode > 0.5 ? 1.0 : dot(w, vec4(1.0, 0.6, 0.0, 0.85));
	float ph = origin.x * 0.031 + origin.y * 0.017;
	float g = wind * (0.65 + 0.35 * sin(TIME * 1.3 + ph)) + 0.15 * wind * sin(TIME * 3.1 + ph * 1.7);
	vec4 c = obj(wood_tex, p, tsz, g, ph, w, dens);
	if (c.a < 0.5) {
		discard;
	}
	float snow = clamp(w.z * 1.6 - 0.4, 0.0, 1.0);
	if (snow > 0.0) {
		float open = 0.0;
		for (int k = 1; k <= 3; k++) {
			if (float(k) > snow_depth) {
				break;
			}
			if (obj(wood_tex, p - vec2(0.0, float(k)), tsz, g, ph, w, dens).a < 0.5) {
				open = 1.0 - float(k - 1) * 0.15;
				break;
			}
		}
		c.rgb = mix(c.rgb, vec3(0.90, 0.94, 1.0), open * snow);
	}
	COLOR = c;
}
