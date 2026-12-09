shader_type canvas_item;

uniform sampler2D word_texture;
uniform int texture_cols : hint_range(1, 100) = 3;
//uniform vec4 replace_color : hint_color = vec4(1.0);
//
//uniform float min_brightness : hint_range(0, 1) = 0.0;
//uniform float max_brightness : hint_range(0, 1) = 1.0;

//uniform int width : hint_range(0, 100) = 10;
//uniform int height : hint_range(0, 100) = 10;

uniform int pixel_size : hint_range(1, 100) = 60;

uniform sampler2D NOISE_PATTERN;

vec2 CRTCurveUV(vec2 uv) {
	float size = 0.8;
	float curve = 2.5;
	uv = uv * 1.0/size*2.0 - 1.0/size;
	vec2 offset = abs(uv.yx) / vec2(curve*1.5, curve);
	uv = uv + uv * offset * offset;
	uv = uv * 0.5 + 0.5;
	return uv;
}

vec2 rotate2D (vec2 _st, float _angle) {
    _st -= 0.5;
    _st = mat2(vec2(cos(_angle), -sin(_angle)), vec2(sin(_angle),cos(_angle))) * _st;
    _st += 0.5;
    return _st;
}

float saw(float v) {
	if (mod(floor(v),2.0) == 0.0) {
		v = fract(v);
	} else {
		v = 1.0 - fract(v);
	}
	return v;
}

//
void fragment() {
	COLOR = texture(TEXTURE, UV);
	vec2 uv = UV;
	
	vec2 crtUV = CRTCurveUV(UV);
//	uv = crtUV;
	
	
	
	float width = 1.0/TEXTURE_PIXEL_SIZE.x / float(pixel_size);
	float height = 1.0/TEXTURE_PIXEL_SIZE.y / float(pixel_size);
	float ratio = width/height;
	
	vec2 pixel_uv = uv;
	pixel_uv -= mod(uv, vec2(1.0/width, 1.0/height)) - 0.5/height;
	
	float t_col = float(texture_cols);
	vec2 t_uv;
	
	float speed = 50.0;
	float segment = 4.0;
	float moving = (mod(floor(uv.y*height), segment)*segment - segment/2.0) * TIME*1.0/t_col;

	vec2 noise_uv = vec2(pixel_uv.y, 0);
	float noiseValue = texture(NOISE_PATTERN, noise_uv).x;
	moving = ((speed*noiseValue)-speed/2.0) * TIME*1.0/t_col;

	moving = 0.0;
	
	t_uv = vec2(fract(fract(uv.x*width/t_col) + moving + fract(floor(uv.y*height)/t_col)), fract(uv.y*height));
	
//	vec2 crtUV = CRTCurveUV(t_uv);
//	if (crtUV.x < 0.0 || crtUV.x > 1.0 || crtUV.y < 0.0 || crtUV.y > 1.0) {
//		color = vec3(0.0, 0.0, 0.0);
//	}
//	vec4 replace_color = texture(word_texture,crtUV);
	
	vec4 replace_color = texture(word_texture,t_uv);
	COLOR = replace_color;
	
//	if (crtUV.x < 0.0 || crtUV.x > 1.0 || crtUV.y < 0.0 || crtUV.y > 1.0) {
//		COLOR.rgb = vec3(0.0, 0.0, 0.0);
//	}
	
//	vec2 st = fract(crtUV*height/3.0 - TIME/5.0);
//	COLOR.a = pixel_uv.x;
//	COLOR.rgb = vec3(1);
	

	float x_color = 1.0 - (width/2.0 - abs(floor(pixel_uv.x*width)-width/2.0+0.5))/10.0;
	x_color = clamp(x_color, 0.0, 1.0);
	float y_color = 1.0 - (height/2.0 - abs(floor(pixel_uv.y*height)-height/2.0+0.5))/10.0;
	y_color = clamp(y_color, 0.0, 1.0);
//	float y_color = 1.0 - floor(pixel_uv.y*height)/10.0;

	COLOR.a = y_color;
//	COLOR.a = 0.0;
	if (pixel_uv.x-pixel_uv.y/ratio < 0.0 && pixel_uv.y < 0.5) {
		COLOR.a = x_color;
	} 
	if (pixel_uv.x - (1.0-pixel_uv.y)/ratio < 0.0 && pixel_uv.y > 0.5) {
		COLOR.a = x_color;
	}
	if ((1.0-pixel_uv.x) - pixel_uv.y/ratio < 0.0 && pixel_uv.y < 0.5) {
		COLOR.a = x_color;
	}
	if ((1.0-pixel_uv.x) - (1.0-pixel_uv.y)/ratio < 0.0 && pixel_uv.y > 0.5) {
		COLOR.a = x_color;
	}
	
	COLOR.a = clamp(COLOR.a * (saw(COLOR.a*2.0+TIME)), 0.0, 1.0);


	if (pixel_uv.x < 1.0/width || pixel_uv.x > (width-1.0)/width) {
		COLOR.a = 1.0;
	}
	if (pixel_uv.y < 1.0/height || pixel_uv.y > (height-1.0)/height) {
		COLOR.a = 1.0;
	}
	
//	COLOR.a = y_color;
	
	
//	COLOR.a = 1.0 - abs(st.y*2.0-1.0);

//	COLOR.a = (1.0 - abs(crtUV.y*2.0-1.0)) * (1.0 - abs(crtUV.x*2.0-1.0));
	
//	float ratio = width/height;
//	COLOR.a = max(abs(pixel_uv.y*2.0-1.0),abs(pixel_uv.x*2.0-1.0));
//	float ya = sin(abs(abs(uv.y*2.0-1.0)*2.0-1.0)*3.14);
//	float xa = sin(abs(abs(uv.x*2.0-1.0)*2.0-1.0)*3.14);
//	COLOR.a = min(ya,xa);
	
//	if (COLOR.a > 0.5) {
//		COLOR.a -= fract(TIME/10.0)*2.0;
//	} else {
//		COLOR.a += fract(TIME/10.0)*2.0;
//	}
//	sin(TIME) -1~1
	
//	COLOR.a = COLOR.a * fract(TIME/10.0)*2.0;
//	COLOR.a = 1.0 - abs(UV.y*2.0-1.0);

//	COLOR.a = 1.0 - abs(UV.x*2.0-1.0) - 0.0;
	
//	COLOR = vec4(noiseValue);
	
//	COLOR.a = 1.0 - abs(pixel_uv.y-0.5);
	
//	float asd = 0.8 - distance(crtUV, vec2(0.5));
//	vec3 c = vec3(asd);
//	COLOR.a = c.x;

}