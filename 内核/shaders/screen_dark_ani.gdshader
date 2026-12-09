shader_type canvas_item;

void fragment()
{
	COLOR = texture(TEXTURE, UV) * COLOR;
	float time = TIME/1.0;
	COLOR.a = COLOR.a * (60.0 + 10.0 / 1.75 * (sin(time * 2.0)+ sin(time * 4.6 + 1.0) / 2.0+ sin(time * 6.2 + 2.0) / 4.0)) / 100.0;
}
