shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE: hint_screen_texture, filter_linear_mipmap;

varying flat vec4 modulate;
void vertex() {
	VERTEX *= 2.;
	VERTEX -= 30.;
	modulate = COLOR;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 unit = vec2(1./32., 1./18.);
	float v = 2. / 1920.;
	float s = sin(4. * TIME - uv.y / unit.y / 1.);
	uv.x += s * v;
	COLOR = texture(SCREEN_TEXTURE, uv) * step(.25, UV.x) * step(UV.x, .75) * step(.25, UV.y) * step(UV.y, .75);

	float t = 1.2;

	float x = .5 + .25 * sin(floor(TIME/t) * 16479.);
	float y = (1. - (fract(TIME/t))) / 2.;
	vec2 pt = vec2(x, y);

	float size = .15 * (1. - (fract(TIME/t)));
	size = min(size, .045);

	vec2 b = .8 * (step(pt-size, UV) * step(UV, pt+size));

	vec2 ct = vec2(.5);
	float rad = .3;
	rad += rad / 30. *(1. + sin(TIME * 17.));
	float bright = .75;
	float c = bright * (1. - max(min(distance(UV, ct)/rad, 1.), 0.));

	COLOR.rgb += (.75 * b[0] * b[1] + c) * step(.25, UV.x) * step(UV.x, .75) * step(.25, UV.y) * step(UV.y, .75);
	COLOR += (1. - step(.25, UV.x) * step(UV.x, .75) * step(.25, UV.y) * step(UV.y, .75)) * vec4(1., 1., 1., .75 * b[0] * b[1] + c);
	COLOR *= modulate;
}
