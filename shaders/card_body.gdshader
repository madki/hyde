shader_type canvas_item;
// A card's body: cut card stock with a dark outline, hatched in pencil, and the hard shadow it
// throws.
//
// Drawn on a rectangle larger than the card by scripts/arena_card.gd, so that the shadow and
// the rim light have room. Everything is worked out in the card's own pixels. The stock is a
// smooth slant from its light tone at the top to its own tone further down, crossed by even
// slanted strokes; over it lie the ink in a Root that is Hyde's, and the rim light of a
// chosen card.
//
// A Root's stock moves, slowly, where a Factor's lies still (`flow`): on Jekyll's, one thin
// ring at a time spreads outward as on still water; in Hyde's the ink is alive, as it is on the arena's page. The
// strokes do not move.

/** The card's size in pixels, and a number that changes where its ink lies and its rings start. */
uniform vec2 card_size = vec2(96.0, 140.0);
uniform float seed = 0.0;

group_uniforms outline;
/** Radius of the card's corners, and the outline's colour (Palette.OUTLINE) and width. */
uniform float corner : hint_range(0.0, 24.0) = 3.0;
uniform vec3 line_colour : source_color = vec3(0.051, 0.012, 0.125);
uniform float line_width : hint_range(0.0, 4.0) = 1.5;

group_uniforms stock;
/** The stock's light tone, at the top, and its own tone, reached `shade_at` of the way down
 * the slant, and the slant's direction (radians from straight down, toward the left). */
uniform vec3 stock_light : source_color = vec3(0.1647, 0.2745, 0.4471);
uniform vec3 stock : source_color = vec3(0.1059, 0.1843, 0.3216);
uniform float shade_at : hint_range(0.05, 1.0) = 0.7;
uniform float slant : hint_range(-1.6, 1.6) = 0.26;
/** How light the stock is beside a plain card's, 1 for the same: a Root's is lighter if it is
 * Jekyll's and darker if it is Hyde's (set by arena_card.gd), to tell it from a Factor. */
uniform float stock_tone : hint_range(0.3, 2.0) = 1.0;

group_uniforms hatch;
/** Pencil hatching on the stock: its colour (Palette.OUTLINE), strength, the distance between
 * strokes and their width in pixels, and the direction they are spaced along (radians from
 * level, downward). */
uniform vec3 hatch_colour : source_color = vec3(0.051, 0.012, 0.125);
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.34;
uniform float hatch_spacing : hint_range(2.0, 16.0) = 5.0;
uniform float hatch_width : hint_range(0.5, 4.0) = 1.0;
uniform float hatch_angle : hint_range(-1.6, 1.6) = 0.436;

group_uniforms stain;
/** The ink in a Root that is Hyde's, one layer of what lies on the arena's page: how far it
 * has come in (0 to 1, set by arena_card.gd: 0 for none) and how strongly it shows (for ink
 * that fades in instead of coming in). */
uniform float stain : hint_range(0.0, 1.0) = 0.0;
uniform float stain_shown : hint_range(0.0, 1.0) = 1.0;
/** The level the layer is cut at, of a paint that runs from 0 to 1 (higher: less ink), the
 * size of the ink's shapes in pixels, and how far the card turns to the ink's colour. */
uniform float stain_level : hint_range(0.0, 1.0) = 0.5;
uniform float stain_size : hint_range(10.0, 120.0) = 50.0;
uniform float stain_strength : hint_range(0.0, 1.0) = 0.7;
/** The ink's colours, darkest to palest (Palette.INK_DEEP, INK_BODY, INK_BLOOM): thin ink is
 * the palest, thick the darkest, and a dark line (`stain_rim`) lies where it dried at its
 * edge. `stain_front` (Palette.HYDE) lights the edge while the ink comes in. */
uniform vec3 stain_deep : source_color = vec3(0.1216, 0.0118, 0.0902);
uniform vec3 stain_body : source_color = vec3(0.2471, 0.0118, 0.1725);
uniform vec3 stain_bloom : source_color = vec3(0.3686, 0.0627, 0.2510);
uniform vec3 stain_front : source_color = vec3(1.0, 0.3098, 0.6980);
uniform float stain_rim : hint_range(0.0, 1.0) = 0.6;
/** A paler wash that lies wider than the layer, under it: its colour (toned as the stock is), how far below the
 * layer's level it is cut, and how strongly it tints the card. */
uniform vec3 stain_wash : source_color = vec3(0.361, 0.184, 0.349);
uniform float wash_below : hint_range(0.0, 0.5) = 0.13;
uniform float wash_strength : hint_range(0.0, 1.0) = 0.5;

group_uniforms flow;
/** How much the stock moves (0 for a still card, 1 for a Root: set by arena_card.gd), and the
 * seconds it takes: for a ring to cross the card and leave it, and for the ink to
 * move about the length of one of its shapes. The seed shifts the start, so that cards do not
 * move in step. */
uniform float flow : hint_range(0.0, 1.0) = 0.0;
uniform float ripple_time : hint_range(1.0, 30.0) = 7.0;
uniform float ink_time : hint_range(2.0, 60.0) = 6.0;
/** The ring on a Root without ink, one at a time: how far it lifts the stock's tone where it
 * starts (a part of the tone; it falls away to nothing at the card's edges), its width in
 * pixels, and how far it travels in `ripple_time` before the next one starts, which must be
 * past the card's furthest corner. */
uniform float ripple_depth : hint_range(0.0, 1.0) = 0.5;
uniform float ripple_width : hint_range(0.5, 12.0) = 1.4;
uniform float ripple_reach : hint_range(60.0, 300.0) = 150.0;

group_uniforms shadow;
/** The hard shadow the card throws: its colour (Palette.OUTLINE) and how far it falls, in
 * pixels. */
uniform vec3 shadow_colour : source_color = vec3(0.051, 0.012, 0.125);
uniform vec2 shadow_offset = vec2(3.0, 4.0);

group_uniforms rim;
/** Light along the card's outline: a solid line just outside it and a falloff outward over
 * `rim_reach` pixels, which must stay under the margin the card is drawn with (24 pixels). */
uniform vec3 rim_colour : source_color = vec3(1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;
uniform float rim_reach : hint_range(1.0, 20.0) = 14.0;
/** The solid line's width in pixels, and how bright the glow beyond it is (1 as on the table). */
uniform float rim_width : hint_range(0.5, 4.0) = 1.5;
uniform float rim_glow : hint_range(0.0, 1.0) = 1.0;

varying vec2 at;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Distance in pixels to a rounded rectangle the size of the card, negative inside.
float box(vec2 p, float radius) {
	vec2 q = abs(p - card_size * 0.5) - card_size * 0.5 + radius;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 p = at;
	vec2 s = p + seed * vec2(37.0, 91.0);
	// One screen pixel, in the card's pixels: the card may be scaled.
	float pixel = max(length(vec2(fwidth(at.x), fwidth(at.y))) * 0.5, 0.001);

	float edge = box(p, corner);
	float inside = 1.0 - smoothstep(-pixel, pixel, edge);
	float depth = -edge; // pixels in from the edge

	// The stock: a smooth slant from its light tone to its own.
	vec2 down = vec2(sin(slant), cos(slant));
	float across = abs(card_size.x * down.x) + abs(card_size.y * down.y);
	float t = clamp(dot(p - card_size * 0.5, down) / across + 0.5, 0.0, 1.0);
	vec3 col = mix(stock_light, stock, smoothstep(0.0, 1.0, t / shade_at)) * stock_tone;

	float start = hash(vec2(seed * 2.11, 9.0));

	if (stain > 0.0) {
		// The ink: a paint that is thick in some places and thin in others, bent by a second
		// noise so that it throws out arms, and both carried slowly by the clock. The layer is
		// cut where the paint is above a level, which falls as the ink comes in.
		float clock = flow * TIME / ink_time + start * 40.0;
		vec2 q = s / stain_size;
		vec2 bend = vec2(value_noise(q * 1.7 + vec2(13.0 + clock * 0.6, clock * 0.4)),
				value_noise(q * 1.7 + vec2(31.0 - clock * 0.5, 7.0 + clock * 0.7))) - 0.5;
		float paint = 0.65 * value_noise(q + bend * 1.4 + vec2(clock * 0.5, -clock * 0.35))
				+ 0.35 * value_noise(q * 2.3 - bend * 1.1 + vec2(57.0 - clock * 0.45, clock * 0.6));
		float level = mix(1.02, stain_level, stain);
		// The wash first: wider than the layer, pale, with a faint line where it dried.
		float wash_at = level - wash_below;
		float washed = smoothstep(wash_at - 0.02, wash_at + 0.02, paint) * stain_shown;
		col = mix(col, stain_wash * stock_tone, washed * wash_strength);
		col = mix(col, stain_body, washed * (1.0 - smoothstep(wash_at, wash_at + 0.04, paint)) * stain_rim * 0.5);
		float inked = smoothstep(level - 0.02, level + 0.02, paint) * stain_shown;
		float tone = clamp((paint - level) / 0.3, 0.0, 1.0);
		vec3 ink = mix(stain_bloom, stain_body, smoothstep(0.0, 0.35, tone));
		ink = mix(ink, stain_deep, smoothstep(0.3, 0.9, tone) * 0.8);
		col = mix(col, ink, inked * stain_strength);
		// Pigment collects where the ink dried at its edge; while it still comes in, the edge
		// is lit instead.
		float rim = inked * (1.0 - smoothstep(level, level + 0.05, paint));
		float coming = 1.0 - smoothstep(0.8, 1.0, stain);
		col = mix(col, mix(stain_deep, stain_front, coming), rim * mix(stain_rim, 1.0, coming));
	} else if (flow > 0.0) {
		// The ring: a thin line of light that spreads outward from a place on the card that
		// the seed picks. It is brightest where it starts and has faded into the stock by the
		// time it meets the card's edge, whichever way it goes. The next starts when it has
		// left the card.
		vec2 from = card_size * (0.3 + 0.4 * vec2(hash(vec2(seed * 0.73, 5.0)), hash(vec2(seed * 1.91, 3.0))));
		float gone = fract(TIME / ripple_time + start);
		float out_by = length(p - from);
		float off_ring = (out_by - gone * ripple_reach) / ripple_width;
		float left = clamp(depth / max(out_by + depth, 0.001), 0.0, 1.0); // 1 at the start, 0 at the edge
		float ring = exp(-off_ring * off_ring) * left;
		col *= 1.0 + flow * ripple_depth * ring;
	}

	// Pencil hatching: even slanted strokes over the whole card.
	vec2 hatch_dir = vec2(cos(hatch_angle), sin(hatch_angle));
	float hatch_at = mod(dot(p, hatch_dir), hatch_spacing);
	float hatch = 1.0 - smoothstep(hatch_width - pixel, hatch_width + pixel, hatch_at);
	col = mix(col, hatch_colour, hatch * hatch_strength);

	// The outline.
	float line = 1.0 - smoothstep(line_width - pixel, line_width + pixel, depth);
	col = mix(col, line_colour, line);

	// The hard shadow, under the card and offset from it.
	float shade = (1.0 - smoothstep(-pixel, pixel, box(at - shadow_offset, corner))) * (1.0 - inside);

	float alpha = inside + shade;
	vec3 lit = mix(shadow_colour, col, inside / max(alpha, 0.0001));

	// The rim light, added on top: a `rim_width` pixel line just outside the outline and a
	// glow beyond it.
	float outside = max(edge, 0.0);
	float rim_line = 1.0 - smoothstep(rim_width - pixel, rim_width + pixel, outside);
	float out_from = outside / rim_reach;
	float rim_fall = 0.55 * rim_glow * (1.0 - smoothstep(0.0, 1.0, out_from)) * (1.0 - smoothstep(0.0, 1.0, out_from));
	float rim = rim_strength * max(rim_line, rim_fall) * (1.0 - inside);
	float total = clamp(alpha + rim, 0.0, 1.0);
	COLOR = vec4((lit * alpha + rim_colour * rim) / max(total, 0.0001), total);
}
