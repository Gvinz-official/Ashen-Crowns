shader_type canvas_item;
// Wind (atmosphere pass): the top of a tree or bush leans with gusts while
// the base stays planted. Each plant gets its own phase from its position.

uniform float strength = 3.0;   // texels at the very top of the sprite
uniform float speed = 1.3;

void vertex() {
	vec2 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	float phase = origin.x * 0.043 + origin.y * 0.031;
	float gust = sin(TIME * speed + phase) * 0.7 + sin(TIME * speed * 2.3 + phase * 1.7) * 0.3;
	float top = 1.0 - UV.y;
	VERTEX.x += gust * strength * top * top;
}
