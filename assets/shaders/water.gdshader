shader_type canvas_item;
// Living water (atmosphere pass): slow swells shift the tone, and crests of
// light drift across. Driven by world position (seamless across tiles) and
// snapped to the 2x texel grid so it stays pixel art.

uniform float swell_strength = 0.07;
uniform vec3 glint_color : source_color = vec3(0.55, 0.78, 0.82);
uniform float glint_strength = 0.45;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 p = floor(world_pos * 2.0) * 0.5;
	float swell = sin(p.x * 0.045 + TIME * 0.9) * sin(p.y * 0.09 - TIME * 0.7);
	c.rgb *= 1.0 + swell * swell_strength;
	float wave = sin(p.x * 0.11 + p.y * 0.21 + TIME * 1.6) * 0.5 + 0.5;
	float ripple = sin(p.x * 0.37 - p.y * 0.12 - TIME * 2.3) * 0.5 + 0.5;
	float crest = step(0.93, wave * ripple + 0.08 * swell);
	c.rgb = mix(c.rgb, glint_color, crest * glint_strength);
	COLOR = c * COLOR;
}
