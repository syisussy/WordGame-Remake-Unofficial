shader_type canvas_item;

uniform sampler2D word_texture;
uniform int texture_cols : hint_range(1, 100) = 3;
//uniform vec4 replace_color : hint_color = vec4(1.0);
//
//uniform float min_brightness : hint_range(0, 1) = 0.0;
//uniform float max_brightness : hint_range(0, 1) = 1.0;

//uniform int width : hint_range(0, 100) = 10;
//uniform int height : hint_range(0, 100) = 10;

uniform int pixel_size : hint_range(1, 100) = 30;

uniform bool use_org_color = true;

//
void fragment() {
	COLOR = texture(TEXTURE, UV);
	vec2 uv = UV;
	
	float width = 1.0/TEXTURE_PIXEL_SIZE.x / float(pixel_size);
	float height = 1.0/TEXTURE_PIXEL_SIZE.y / float(pixel_size);
	
	uv -= mod(uv, vec2(1.0/float(width), 1.0/float(height)));
	
	COLOR.rgb = texture(TEXTURE, uv, 0.0).rgb;
	float grayscale = (COLOR.r+COLOR.g+COLOR.b)/3.0;
	
//	texture_cols = 4
	float t_col = float(texture_cols);
	
	vec2 t_uv;
	
//	floor(grayscale*t_col);
	
	t_uv = vec2(fract(fract(UV.x*width/t_col)*t_col)/t_col + floor((1.001-grayscale)*t_col)/t_col,fract(UV.y*height));
	
	
//
//	if (grayscale >= 3.0/4.0) {
//		t_uv = vec2(fract(fract(UV.x*width/3.0)*3.0)/3.0 + 0.0/3.0,fract(UV.y*height));
//	}
//	else if (grayscale >= 2.0/4.0) {
//		t_uv = vec2(fract(fract(UV.x*width/3.0)*3.0)/3.0 + 1.0/3.0,fract(UV.y*height));
//	}
//	else if (grayscale >= 1.0/4.0) {
//		t_uv = vec2(fract(fract(UV.x*width/3.0)*3.0)/3.0 + 2.0/3.0,fract(UV.y*height));
//	}
//	else if (grayscale >= 0.0/4.0) {
//		t_uv = vec2(0.0);
//	}
	
	vec4 replace_color = texture(word_texture, t_uv);
	
	if (use_org_color){
		COLOR = vec4(0.0,0.0,0.0,1.0) + min(replace_color * COLOR, 1.0);
	} else {
		COLOR = replace_color;
	}
	
	
	
//	COLOR = replace_color;
	
	
//	COLOR = vec4(0.0,0.0,0.0,1.0) + emission_color * ((COLOR.r+COLOR.g+COLOR.b)/3.0);
//	COLOR = vec4(0.0,0.0,0.0,1.0) + min(replace_color * COLOR, 1.0);
	
	
	
	
	
	
//	if (t_uv.x <= 1.0/3.0) {
//		t_uv = vec2(fract(UV.x*width/3.0),fract(UV.y*height));
//	}
//	else if (t_uv.x <= 2.0/3.0) {
//		t_uv = vec2(fract((UV.x-1.0/3.0)*width/3.0),fract(UV.y*height));
//	}
//	else if (t_uv.x <= 3.0/3.0) {
//		t_uv = vec2(fract((UV.x-2.0/3.0)*width/3.0),fract(UV.y*height));
//	}
//	t_uv = vec2(fract(UV.x*width/3.0),fract(UV.y*height));
//	if (grayscale < 0.0) {
//
//	}
	
//	vec4 replace_color = texture(word_texture, t_uv);

	
	
//	COLOR = vec4(0.0,0.0,0.0,1.0) + emission_color * ((COLOR.r+COLOR.g+COLOR.b)/3.0);
//	COLOR = vec4(0.0,0.0,0.0,1.0) + min(replace_color * COLOR, 1.0)/1.5;
	
//	if(distance(COLOR, replace_color) <= 0.1) {
//		COLOR = emission_color;
//	}
	
	
}