shader_type canvas_item;
// Unshaded: frozen is a state you must spot at a glance, so the ice holds its own pale light
// instead of sinking into the dark like cloth and iron.
render_mode unshaded;
// Frozen solid in Frostglass (CharacterSprite.set_frozen): the figure turns to pale blue-white ice
// (lighter tones lighter), a bright crust of hoarfrost lines the silhouette inside and out, and a
// few pixels glint. frost 0..1 fades it in and out. Pale blue-white, never the Rift's teal.

uniform float frost : hint_range(0.0, 1.0) = 0.0;

const vec3 ICE_DARK = vec3(0.26, 0.35, 0.47);
const vec3 ICE_LIGHT = vec3(0.66, 0.77, 0.88);
const vec3 RIME = vec3(0.86, 0.92, 0.98);

// The sprite's modulate (tint, fades), kept apart: in fragment(), COLOR already holds the texture.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (frost > 0.0) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float n = texture(TEXTURE, UV + vec2(px.x, 0.0)).a + texture(TEXTURE, UV - vec2(px.x, 0.0)).a
			+ texture(TEXTURE, UV + vec2(0.0, px.y)).a + texture(TEXTURE, UV - vec2(0.0, px.y)).a;
		if (c.a > 0.0) {
			float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
			vec3 ice = mix(ICE_DARK, ICE_LIGHT, clamp(lum * 1.6, 0.0, 1.0));
			// Inner crust: pixels on the edge of the figure frost over.
			float edge = clamp(4.0 - n, 0.0, 1.0);
			ice = mix(ice, RIME, edge * 0.75);
			// A few glints, fixed to the pixel.
			vec2 cell = floor(UV / px);
			float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
			ice += step(0.975, h) * 0.25;
			c.rgb = mix(c.rgb, ice, frost * 0.88);
		} else if (n > 0.0) {
			// Outer shell: a pale rind of ice one pixel beyond the outline.
			c = vec4(RIME, 0.7 * frost);
		}
	}
	COLOR = c * tint;
}
