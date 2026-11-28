shader_type canvas_item;
render_mode blend_premul_alpha;
// The game's name on the title street, lit as the man in the street is (shaders/background.gdshader).
//
//   sheet   RGB = drawing data: form shading, light from the key lamp's side, light from the
//           wall lanterns' side, all scaled by A;  A = how much of the pixel the letters cover
//           (art/bg/title_wordmark.png, from studio/wordmark_bake.gd)
//
// The lamps' colours, powers and flicker have the street's names and are copied from its
// material by scripts/wordmark.gd; the flicker below is the street's own sum on the same clock,
// so the letters and the street waver at the same moment. Only the `look` group is set here.

/** 0 = Jekyll, 1 = Hyde. */
uniform float shift : hint_range(0.0, 1.0) = 0.0;
/** How brightly the lamps burn: 0 = all of them out. */
uniform float lamps : hint_range(0.0, 1.0) = 1.0;
/** 1 = black. */
uniform float blackout : hint_range(0.0, 1.0) = 0.0;

group_uniforms look;
/** How bright the letters are for the light that falls on them. */
uniform float light : hint_range(0.0, 3.0) = 1.0;
/** How much of the street's ambient colour the letters' faces hold. */
uniform float ambient_strength : hint_range(0.0, 2.0) = 0.5;
/** Soft light round the letters, in the colours they are lit in. */
uniform float glow : hint_range(0.0, 3.0) = 0.6;
/** How wide that light is: each step doubles it. */
uniform float glow_width : hint_range(0.0, 7.0) = 3.5;

group_uniforms from_the_street;
uniform vec3 jekyll_key : source_color = vec3(0.03, 0.95, 0.92);
uniform vec3 jekyll_wall : source_color = vec3(1.0, 0.12, 0.72);
uniform vec3 jekyll_ambient : source_color = vec3(0.2, 0.16, 0.5);
uniform float jekyll_key_power = 1.1;
uniform float jekyll_wall_power = 0.8;
uniform float jekyll_flicker = 0.08;
uniform float jekyll_gutter = 0.0;
uniform vec3 hyde_key : source_color = vec3(0.55, 0.2, 1.0);
uniform vec3 hyde_wall : source_color = vec3(1.0, 0.06, 0.5);
uniform vec3 hyde_ambient : source_color = vec3(0.34, 0.07, 0.36);
uniform float hyde_key_power = 1.1;
uniform float hyde_wall_power = 1.0;
uniform float hyde_flicker = 0.5;
uniform float hyde_gutter = 0.45;
uniform vec3 ink : source_color = vec3(0.055, 0.02, 0.13);
uniform float flicker_speed = 1.0;
uniform float exposure = 1.0;
uniform float wash = 0.5;
uniform float grain = 0.2;
uniform float vignette = 0.9;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

group_uniforms set_by_script;
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
/** The part of the street's picture the sheet lies on: x, y, width, height in 0..1. */
uniform vec4 bake_rect = vec4(0.0, 0.0, 1.0, 1.0);
/** How far the letters have slid with the lean of the view, in pixels. */
uniform vec2 slide = vec2(0.0);

varying vec3 flicker;

void vertex() {
	VERTEX += slide;
	float t = TIME * flicker_speed;
	flicker = vec3(texture(noise_tex, vec2(t * 0.11, 0.37)).r,
			texture(noise_tex, vec2(t * 0.17, 0.71)).g,
			texture(noise_tex, vec2(t * 0.05, 0.13)).b);
}

// Light amount -> colour: the pure hue, then blown out to white at the core.
vec3 ramp(float l, vec3 hue) {
	return hue * l * (1.0 - 0.3 * l) + vec3(1.0) * smoothstep(0.75, 1.15, l) * 0.9;
}

void fragment() {
	float waver = mix(jekyll_flicker, hyde_flicker, shift);
	float gutter = smoothstep(0.62, 0.72, flicker.b) * mix(jekyll_gutter, hyde_gutter, shift);
	float key_power = mix(jekyll_key_power, hyde_key_power, shift)
			* (1.0 + (flicker.r - 0.5) * waver - gutter) * lamps;
	float wall_power = mix(jekyll_wall_power, hyde_wall_power, shift)
			* (1.0 + (flicker.g - 0.5) * waver * 0.7) * lamps;
	vec3 key_hue = mix(jekyll_key, hyde_key, shift);
	vec3 wall_hue = mix(jekyll_wall, hyde_wall, shift);
	vec3 ambient_hue = mix(jekyll_ambient, hyde_ambient, shift);

	vec4 c = texture(sheet, UV);
	vec3 d = c.rgb / max(c.a, 0.001);
	// With the lamps out the letters are left with little more than their shape.
	vec3 body = ink * 0.45 + ambient_hue * d.r * ambient_strength * (0.3 + 0.7 * lamps);
	body += ramp(d.g * light * key_power, key_hue) + ramp(d.b * light * wall_power, wall_hue);
	// The sheet's small copies are a free blur of the light the letters hold.
	vec2 soft = textureLod(sheet, UV, glow_width).gb;
	vec3 halo = (key_hue * soft.x * key_power + wall_hue * soft.y * wall_power) * glow;
	vec3 col = body * c.a + halo * (1.0 - c.a);

	// The street's wash, grain and vignette, from the same places on the picture.
	vec2 uv = bake_rect.xy + UV * bake_rect.zw;
	col *= mix(1.0, 0.62 + 0.8 * texture(noise_tex, uv * vec2(2.3, 1.3) + 0.21).r, wash);
	col *= exposure;
	float peak = max(col.r, max(col.g, col.b));
	col = mix(col / max(1.0, peak), vec3(c.a), smoothstep(1.6, 3.2, peak) * 0.7);
	float g = texture(noise_tex, FRAGCOORD.xy / 512.0 * 3.7
			+ fract(floor(TIME * 12.0) * vec2(0.37, 0.61))).b;
	col *= 1.0 - grain * 0.5 + g * grain;
	vec2 v = SCREEN_UV - 0.5;
	col *= 1.0 - dot(v, v) * vignette;
	col *= 1.0 - blackout;
	COLOR = vec4(col, c.a);
}
