// Shared helpers for the side-view world shaders.
// Units = low-res screen pixels (256x144). World is WORLD_W wide; cam_x scrolls it.
const vec2 RES = vec2(256.0, 144.0);
// keep these in sync with main.gd
const float WORLD_W = 768.0;
const vec2 GAP = vec2(330.0, 450.0);     // lake inlet the player must cross
const float WATER_Y = 128.0;             // its surface (walkable when frozen)
const vec3 ROCK = vec3(560.0, 610.0, 98.0); // x0, x1, top
const float TREES[3] = float[3](110.0, 290.0, 690.0);
const float LAKE_Y = 86.0;               // distant lake horizon line

uniform float season = 0.0; // 0 summer, 1 autumn, 2 winter, 3 spring; wraps every 4
uniform float cam_x = 0.0;
uniform vec2 player_pos = vec2(-100.0); // screen space

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

float season_wt(float s, float k) {
	float d = abs(s - k);
	d = min(d, 4.0 - d);
	return max(0.0, 1.0 - d);
}

// x summer, y autumn, z winter, w spring; adjacent seasons blend linearly
vec4 seasons() {
	float s = mod(season, 4.0);
	return vec4(season_wt(s, 0.0), season_wt(s, 1.0), season_wt(s, 2.0), season_wt(s, 3.0));
}

vec3 pick(vec4 w, vec3 su, vec3 au, vec3 wi, vec3 sp) {
	return su * w.x + au * w.y + wi * w.z + sp * w.w;
}

float wind(float t) { return 0.6 + 0.4 * sin(t * 0.3) + 0.2 * sin(t * 1.1); }

float base_ground(float x) { return 118.0 + 3.0 * sin(x * 0.021) + 2.0 * sin(x * 0.053 + 1.0); }

bool in_gap(float x) { return x > GAP.x && x < GAP.y; }

// how leafy the trees are this season
float leafiness(vec4 w) { return w.x + w.y * 0.75 + w.w * 0.85; }
