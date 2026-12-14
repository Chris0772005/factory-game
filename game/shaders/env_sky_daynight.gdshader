shader_type sky;
// The sky of the quarter round the clock (stage U17): three photographed skies, cross-faded by the
// time of day (TownSky sets the weights). Day: Poly Haven "Kloofendal 48d Partly Cloudy (Pure Sky)",
// the same pictures as env_sky_photo.gdshader. Evening and morning: "Qwantani Dusk 2 (Pure Sky)",
// the glow after sunset; turned half round it is the glow before sunrise. Night: "Qwantani Moon Noon
// (Pure Sky)", stars and a high moon. All CC0, see CREDITS.md.
// As in env_sky_photo: what the eye sees is the tone-mapped panorama (its upper part down to a
// little below the horizon), what lights the scene and mirrors in paint and glass is the small HDR
// original, read in the radiance pass.

uniform sampler2D day_view : source_color, filter_linear, repeat_enable;
uniform sampler2D day_light : filter_linear, repeat_enable;
uniform sampler2D dusk_view : source_color, filter_linear, repeat_enable;
uniform sampler2D dusk_light : filter_linear, repeat_enable;
uniform sampler2D night_view : source_color, filter_linear, repeat_enable;
uniform sampler2D night_light : filter_linear, repeat_enable;
// How much of each sky shows (they add up to 1).
uniform float day_weight = 1.0;
uniform float dusk_weight = 0.0;
uniform float night_weight = 0.0;
// Each panorama turned round the vertical, in full turns (0.5 = half round).
uniform float day_turn = 0.0;
uniform float dusk_turn = 0.0;
uniform float night_turn = 0.0;
// Share of the full panorama's height that the view pictures hold, from the zenith down.
uniform float view_rows = 0.5625;
uniform float day_view_energy = 1.2;
uniform float dusk_view_energy = 1.0;
uniform float night_view_energy = 0.3;
// The night picture is a long exposure: this power pulls its sky down to dark and leaves the stars.
uniform float night_view_power = 1.5;
uniform float day_light_energy = 1.0;
uniform float dusk_light_energy = 1.0;
uniform float night_light_energy = 1.0;
// Sun and moon discs are cut down to this in the radiance pass: their light is a DirectionalLight3D.
uniform float light_clamp = 8.0;
uniform vec3 day_haze : source_color = vec3(0.62, 0.68, 0.75);
uniform vec3 dusk_haze : source_color = vec3(0.52, 0.47, 0.56);
uniform vec3 night_haze : source_color = vec3(0.035, 0.05, 0.08);
// What the ground sends back up, seen by undersides and in low reflections.
uniform vec3 day_bounce : source_color = vec3(0.3, 0.28, 0.26);
uniform vec3 dusk_bounce : source_color = vec3(0.1, 0.09, 0.11);
uniform vec3 night_bounce : source_color = vec3(0.012, 0.014, 0.02);

vec3 lit(sampler2D pano, vec2 uv, float turn) {
	return min(textureLod(pano, vec2(uv.x + turn, clamp(uv.y, 0.001, 0.999)), 0.0).rgb, vec3(light_clamp));
}

vec3 seen(sampler2D pano, vec2 uv, float turn) {
	return textureLod(pano, vec2(uv.x + turn, clamp(uv.y / view_rows, 0.001, 0.999)), 0.0).rgb;
}

void sky() {
	vec2 uv = SKY_COORDS;
	float below = smoothstep(0.5, 0.535, uv.y);
	vec3 col = vec3(0.0);
	if (AT_CUBEMAP_PASS) {
		if (day_weight > 0.001) {
			col += mix(lit(day_light, uv, day_turn), day_bounce, below) * day_light_energy * day_weight;
		}
		if (dusk_weight > 0.001) {
			col += mix(lit(dusk_light, uv, dusk_turn), dusk_bounce, below) * dusk_light_energy * dusk_weight;
		}
		if (night_weight > 0.001) {
			col += mix(lit(night_light, uv, night_turn), night_bounce, below) * night_light_energy * night_weight;
		}
	} else {
		if (day_weight > 0.001) {
			col += mix(seen(day_view, uv, day_turn), day_haze, below) * day_view_energy * day_weight;
		}
		if (dusk_weight > 0.001) {
			col += mix(seen(dusk_view, uv, dusk_turn), dusk_haze, below) * dusk_view_energy * dusk_weight;
		}
		if (night_weight > 0.001) {
			vec3 stars = pow(seen(night_view, uv, night_turn), vec3(night_view_power));
			col += mix(stars * night_view_energy, night_haze, below) * night_weight;
		}
	}
	COLOR = col;
}
