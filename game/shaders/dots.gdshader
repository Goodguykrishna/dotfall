shader_type canvas_item;
// Screen pass (native resolution): every low-res pixel becomes a round lit dot.
// Cheap: 2 texture taps per screen pixel. texelFetch = this dot's exact colour;
// one bilinear tap = soft glow from the neighbours (fills the gaps with local colour).
// The TextureRect using this must have texture_filter = LINEAR.
uniform vec2 grid = vec2(384.0, 216.0);
uniform float radius = 0.42;      // dot radius in cells (0.5 = touching)
uniform float bloom = 0.22;
uniform float saturation = 1.12;

vec3 sat(vec3 v) {
	float l = dot(v, vec3(0.299, 0.587, 0.114));
	return max(mix(vec3(l), v, saturation), 0.0);
}

void fragment() {
	vec2 g = UV * grid;
	vec2 cell = floor(g);
	vec2 f = g - cell - 0.5;
	vec3 c = sat(texelFetch(TEXTURE, ivec2(cell), 0).rgb);
	vec3 glow = sat(texture(TEXTURE, UV).rgb);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float d = length(f);
	float aa = max(fwidth(d), 1e-4) * 0.75;
	float r = radius + 0.03 * lum;
	float dotm = 1.0 - smoothstep(r - aa, r + aa, d);
	float core = exp(-d * d * 14.0);
	vec3 lit = c * (0.88 + 0.28 * core) + c * c * core * 0.25;
	vec3 gap = vec3(0.008, 0.01, 0.014) + glow * bloom * 0.45;
	COLOR = vec4(mix(gap, lit, dotm) + glow * bloom * 0.12, 1.0);
}
