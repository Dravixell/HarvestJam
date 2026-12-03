shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

group_uniforms boil;
uniform float boil_strength : hint_range(0.0, 0.01) = 0.0018;  // how far lines wiggle
uniform float boil_scale : hint_range(5.0, 120.0) = 40.0;      // size of the wobble patches
uniform float boil_fps : hint_range(2.0, 24.0) = 8.0;          // how often the wobble changes

group_uniforms vignette;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.3;
uniform float vignette_start : hint_range(0.0, 1.0) = 0.55;

group_uniforms grain;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// the wobble only changes a few times per second, like hand-drawn frames
	float t = floor(TIME * boil_fps);

	vec2 n = vec2(
		noise(SCREEN_UV * boil_scale + t * 1.7),
		noise(SCREEN_UV * boil_scale + 50.0 + t * 2.3)
	) - 0.5;

	vec3 col = texture(screen_tex, SCREEN_UV + n * boil_strength * 2.0).rgb;

	// soft dark corners
	float d = distance(SCREEN_UV, vec2(0.5));
	float v = smoothstep(vignette_start, 1.0, d * 1.4142);
	col *= 1.0 - v * vignette_strength;

	// paper grain, flickering at the same rate as the wobble
	float g = hash(SCREEN_UV * vec2(1485.0, 1080.0) + t) - 0.5;
	col += g * grain_strength;

	COLOR = vec4(col, 1.0);
}