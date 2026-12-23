shader_type canvas_item;
// Screen grade (atmosphere pass): a soft vignette and a faint region tint
// over the world, under the HUD. Nothing is sampled from the screen.

uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float vignette = 0.38;

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, 0.8);
	float v = smoothstep(0.32, 0.78, length(d));
	vec3 col = mix(tint.rgb, vec3(0.02, 0.012, 0.03), v);
	COLOR = vec4(col, clamp(tint.a * (1.0 - v) + v * vignette, 0.0, 1.0));
}
