shader_type canvas_item;
// The logo: a card with the game's initial on it and a star in the letter, cut across by one
// stroke, in the colours and the light of the game. The half of the card above the stroke is
// Jekyll's, its stock, its lamp and its side of the letter; the half below it is Hyde's, with
// his ink in the stock.
//
// Coloured from a sheet baked from the drawing (studio/logo_bake.gd):
//
//   R = the drawing's lines, the star among them
//   G = the card: everything inside its outline
//   B = the body of the letter
//
// Mipmaps of the sheet double as a free blur, for the shadow and the glows. Round the card is
// the night the streets have (shaders/background.gdshader): a lamp out of sight beyond each
// corner, halos painted in rings, drifting mist, pen hatching, an uneven wash and grain.
//
// Drawn by scripts/logo_card.gd, which sets the colours and everything under `set_by_script`:
// the lamps and the letter are in the colours of the title street's lamps, the card's stock
// and its ink in Palette's.

group_uniforms look;
/** How large the drawing's sheet is, next to the shorter side of the picture. */
uniform float size : hint_range(0.2, 2.0) = 0.525;
/** Unsteady hand: how far drawn lines wander. */
uniform float wobble : hint_range(0.0, 0.01) = 0.002;
/** How far the lamps' light reaches, and how bright it is. */
uniform float lamp_reach : hint_range(0.2, 3.0) = 0.9;
uniform float lamp_power : hint_range(0.0, 3.0) = 1.0;
/** How much the flames waver. */
uniform float flicker : hint_range(0.0, 1.0) = 0.25;
/** Soft halo round the lamps, and the brush rings in it. */
uniform float glow : hint_range(0.0, 3.0) = 0.9;
uniform float swirl : hint_range(0.0, 1.0) = 0.75;
uniform float swirl_rings : hint_range(1.0, 20.0) = 9.0;
/** Drifting fog that takes the colour of the nearest lamp. */
uniform float mist : hint_range(0.0, 1.0) = 0.3;
/** How much cloud there is in the sky. */
uniform float sky_clouds : hint_range(0.0, 2.0) = 1.1;
/** Pen hatching in the shadows. */
uniform float hatch : hint_range(0.0, 1.0) = 0.35;
uniform float hatch_density : hint_range(40.0, 400.0) = 150.0;
uniform float hatch_reach : hint_range(0.05, 1.0) = 0.42;
/** Uneven watercolour wash over everything. */
uniform float wash : hint_range(0.0, 1.0) = 0.4;
uniform float grain : hint_range(0.0, 1.0) = 0.2;
uniform float vignette : hint_range(0.0, 2.0) = 0.9;

group_uniforms card;
/** How far the card's hard shadow falls, in the sheet's own measure, and how dark it is. */
uniform vec2 shadow_fall = vec2(0.012, 0.016);
uniform float shadow_dark : hint_range(0.0, 1.0) = 0.75;
/** Even pencil strokes across the stock. */
uniform float stock_hatch : hint_range(0.0, 1.0) = 0.14;
/** How much of Hyde's half his ink covers, and how dark it is there: 1 = the ink's own colour. */
uniform float stain : hint_range(0.0, 1.0) = 0.72;
uniform float stain_depth : hint_range(0.0, 1.0) = 0.45;
/** How strongly each lamp lights its half of the card. */
uniform float card_light : hint_range(0.0, 2.0) = 0.5;
/** How brightly the letter glows on the card round it. */
uniform float letter_glow : hint_range(0.0, 2.0) = 0.55;
/** How brightly the star burns. */
uniform float star_glow : hint_range(0.0, 3.0) = 0.9;
/** How far the star's light comes and goes. */
uniform float twinkle : hint_range(0.0, 1.0) = 0.35;

group_uniforms colours;
uniform vec3 ink : source_color = vec3(0.055, 0.02, 0.13);
uniform vec3 line_colour : source_color = vec3(0.051, 0.012, 0.125);
uniform vec3 ambient : source_color = vec3(0.15, 0.18, 0.55);
uniform vec3 hot : source_color = vec3(1.0, 0.957, 0.984);
uniform vec3 jekyll : source_color = vec3(0.290, 0.914, 0.976);
uniform vec3 jekyll_deep : source_color = vec3(0.0, 0.439, 0.514);
uniform vec3 hyde : source_color = vec3(1.0, 0.310, 0.698);
uniform vec3 hyde_deep : source_color = vec3(0.573, 0.122, 0.369);
uniform vec3 jekyll_stock_light : source_color = vec3(0.1647, 0.2745, 0.4471);
uniform vec3 jekyll_stock : source_color = vec3(0.1059, 0.1843, 0.3216);
uniform vec3 hyde_stock_light : source_color = vec3(0.3725, 0.1804, 0.3333);
uniform vec3 hyde_stock : source_color = vec3(0.2706, 0.1098, 0.2392);
uniform vec3 stain_body : source_color = vec3(0.2471, 0.0118, 0.1725);
uniform vec3 stain_bloom : source_color = vec3(0.3686, 0.0627, 0.2510);

group_uniforms textures;
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

group_uniforms set_by_script;
/** The picture's size in pixels. */
uniform vec2 rect_size = vec2(1920.0, 1080.0);
/** The stroke's two ends and the middle of the star, on the sheet (0..1), and how far the
 * star reaches from its middle. */
uniform vec2 stroke_top = vec2(0.6771, 0.0833);
uniform vec2 stroke_bottom = vec2(0.3333, 0.8932);
uniform vec2 star_at = vec2(0.4993, 0.4993);
uniform float star_reach = 0.075;
/** How far the picture's edges fade into one flat colour, and that colour: for the picture
 * shown while the game starts, which sits on a page of that colour. */
uniform float edge_fade : hint_range(0.0, 1.0) = 0.0;
uniform vec3 edge_colour : source_color = vec3(0.078, 0.063, 0.141);
/** The place on the sheet that is in the middle of the picture. */
uniform vec2 centre = vec2(0.5);
/** 1 = the game's icon: the card's stock fills the whole picture, and of the drawing only the
 * letter, its star and the stroke are there, not the card's outline. */
uniform float icon : hint_range(0.0, 1.0) = 0.0;

// Flame flicker, worked out once per vertex instead of per pixel.
varying vec2 waver;

void vertex() {
	waver = vec2(texture(noise_tex, vec2(TIME * 0.11, 0.37)).r, texture(noise_tex, vec2(TIME * 0.17, 0.71)).g);
}

void fragment() {
	float shorter = min(rect_size.x, rect_size.y);
	vec2 reach = rect_size / shorter; // the picture, with its shorter side 1
	vec2 p = (UV - 0.5) * reach;
	float t = TIME;
	vec3 n = texture(noise_tex, p * vec2(0.9, 0.9) + vec2(t * 0.012, t * 0.004)).rgb;
	vec3 n2 = texture(noise_tex, p * vec2(1.7, 1.7) - vec2(t * 0.02, 0.0)).rgb;

	// The drawing, with an unsteady hand.
	vec2 uv = p / size + centre + (texture(noise_tex, p * 3.3).rg - 0.5) * wobble;
	float on_sheet = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	vec3 s = texture(sheet, uv).rgb * on_sheet;
	vec3 soft = textureLod(sheet, uv, 3.0).rgb * on_sheet;
	vec3 wide = textureLod(sheet, uv, 5.0).rgb * on_sheet;

	// Which side of the stroke: 0 = above it, Jekyll's; 1 = below it, Hyde's.
	vec2 along = normalize(stroke_bottom - stroke_top);
	float across = dot(uv - stroke_top, vec2(along.y, -along.x));
	float side = smoothstep(-0.003, 0.003, across);
	vec3 lamp = mix(jekyll, hyde, side);

	// A lamp out of sight beyond the top left corner, and one beyond the bottom right.
	vec2 power = lamp_power * (1.0 + (waver - 0.5) * flicker);
	vec2 light = power * vec2(exp(-length(p + reach * 0.47) / lamp_reach * 2.4),
			exp(-length(p - reach * 0.47) / lamp_reach * 2.4));

	// The sky the title's street has: an ink wash of clouds in the colour of the unlit air.
	vec3 col = mix(ink, ambient, 0.3) * (0.55 + n.r * sky_clouds) + ambient * 0.3 * n2.g * n.g * sky_clouds;
	// Halos are painted in rings round each lamp; the drifting noise bends them into strokes.
	float turn = (n.r - 0.5) * 2.2 + n2.g * 1.4 - t * 0.12;
	vec2 brush = smoothstep(-0.35, 0.35, sin(log(light + 0.02) * swirl_rings + turn));
	vec2 ring = mix(vec2(1.0), 0.5 + 1.1 * brush, swirl);
	col += (jekyll * light.x * light.x * ring.x + hyde * light.y * light.y * ring.y) * glow;
	// Mist takes the colour of whatever lamp is near it, and drifts.
	float fog = 0.35 + 2.6 * n.g * n2.b;
	vec3 fog_col = ink * 1.5 + ambient * 0.5 + (jekyll * light.x + hyde * light.y) * 0.8;
	col = mix(col, fog_col, clamp(fog * mist, 0.0, 1.0));

	// The card's hard shadow, then its stock: a slant from its light tone to its own, each
	// half lit by its lamp, crossed by even pencil strokes; Hyde's half has his ink in it.
	col = mix(col, line_colour, smoothstep(0.3, 0.7, textureLod(sheet, uv - shadow_fall, 1.5).g)
			* on_sheet * shadow_dark * (1.0 - icon));
	float card = mix(smoothstep(0.4, 0.6, s.g), 1.0, icon);
	float slant = clamp((uv.y - 0.22) / 0.4 + (uv.x - 0.5) * 0.5, 0.0, 1.0);
	vec3 stock = mix(mix(jekyll_stock_light, jekyll_stock, slant), mix(hyde_stock, hyde_stock_light, slant), side);
	// The ink lies in wide soft pools, thin enough for the stock to show through.
	float blot = texture(noise_tex, uv * 1.1 + 0.31).r * 0.7 + texture(noise_tex, uv * 2.6).g * 0.3 + (n.b - 0.5) * 0.08;
	float edge = 1.0 - stain * 0.75;
	stock = mix(stock, stain_bloom, smoothstep(edge - 0.2, edge, blot) * side * stain_depth);
	stock = mix(stock, stain_body, smoothstep(edge - 0.04, edge + 0.18, blot) * side * stain_depth);
	stock *= 1.0 - stock_hatch * step(0.5, fract((uv.x * 1.3 + uv.y) * 85.0));
	stock += lamp * mix(light.x, light.y, side) * card_light;
	col = mix(col, stock, card);

	// The letter, in each half's own colour, lit from that half's lamp; it glows on the card.
	float body = smoothstep(0.4, 0.6, s.b);
	float lit = clamp(0.5 - dot(uv - 0.5, vec2(1.6, 1.6)) * (1.0 - 2.0 * side), 0.0, 1.0);
	vec3 letter = mix(mix(jekyll_deep, jekyll, lit), mix(hyde_deep, hyde, lit), side);
	col += lamp * soft.b * (1.0 - body) * card * letter_glow;
	col = mix(col, letter, body);

	// The drawing's lines, in ink, the stroke among them; but the star burns.
	float line = smoothstep(0.25, 0.6, s.r);
	// The star's own shape, four points and hollow sides, a little large: the stroke's ends
	// come close to it between its points, and stay ink.
	vec2 in_star = abs(uv - star_at) / (star_reach * 0.8);
	float star = step(pow(in_star.x, 0.6) + pow(in_star.y, 0.6), 1.0);
	// In the icon, only the lines of the letter and the stroke: the card's outline is left out.
	float kept = max(1.0 - smoothstep(0.012, 0.016, abs(across)), smoothstep(0.03, 0.1, soft.b));
	line *= mix(1.0, max(kept, star), icon);
	col = mix(col, line_colour, line * (1.0 - star));
	float shine = star_glow * (1.0 - twinkle * (0.5 + 0.5 * sin(t * 1.7 + n.r * 4.0)));
	vec2 from_star = (uv - star_at) / star_reach;
	float rays = exp(-abs(from_star.x) * 9.0 - abs(from_star.y) * 1.3) + exp(-abs(from_star.y) * 9.0 - abs(from_star.x) * 1.3);
	col += hot * (exp(-dot(from_star, from_star) * 1.2) * 0.45 + rays * 0.5) * shine * card;
	col = mix(col, hot, line * star);

	// Pen hatching: slanted strokes that thicken as the picture darkens, crossed in the
	// deepest shadow. Each stroke breaks up along its length so it reads as drawn.
	vec2 q = p;
	float lum = dot(col, vec3(0.35, 0.45, 0.2));
	vec2 r1 = vec2(q.x * 0.64 + q.y * 0.77, q.x * 0.77 - q.y * 0.64);
	vec2 r2 = vec2(q.x * 0.94 - q.y * 0.34, q.x * 0.34 + q.y * 0.94);
	float b1 = texture(noise_tex, r1 * vec2(1.3, 37.0)).g;
	float b2 = texture(noise_tex, r2 * vec2(1.7, 29.0) + 0.5).r;
	float l1 = abs(fract(r1.y * hatch_density + b1 * 1.5) - 0.5) * 2.0;
	float l2 = abs(fract(r2.y * hatch_density * 0.8 + b2 * 1.5) - 0.5) * 2.0;
	float tone1 = (1.0 - smoothstep(0.0, hatch_reach, lum)) * (0.25 + 1.1 * b1);
	float tone2 = (1.0 - smoothstep(0.0, hatch_reach * 0.45, lum)) * (0.25 + 1.1 * b2);
	float strokes = max(smoothstep(1.0 - tone1 * 0.8, 1.15 - tone1 * 0.8, 1.0 - l1),
			smoothstep(1.0 - tone2 * 0.7, 1.15 - tone2 * 0.7, 1.0 - l2));
	// The card has its own pencil strokes, and is left out of these.
	col = mix(col, col * 0.3 + ink * 0.25, strokes * hatch * (1.0 - card));

	// Watercolour: the wash pools unevenly on the paper. Then grain and vignette.
	col *= mix(1.0, 0.62 + 0.8 * texture(noise_tex, p * 1.3 + 0.21).r, wash * (1.0 - body));
	float g = texture(noise_tex, FRAGCOORD.xy / 512.0 * 3.7 + fract(floor(TIME * 12.0) * vec2(0.37, 0.61))).b;
	col *= 1.0 - grain * 0.5 + g * grain;
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * vignette;
	// Where the lights pile up, keep the hue instead of clipping to white.
	float peak = max(col.r, max(col.g, col.b));
	col = mix(col / max(1.0, peak), vec3(1.0), smoothstep(1.6, 3.2, peak) * 0.7);
	vec2 out_to = smoothstep(vec2(0.78), vec2(1.0), abs(v) * 2.0);
	col = mix(col, edge_colour, (1.0 - (1.0 - out_to.x) * (1.0 - out_to.y)) * edge_fade);
	COLOR = vec4(col, 1.0);
}
