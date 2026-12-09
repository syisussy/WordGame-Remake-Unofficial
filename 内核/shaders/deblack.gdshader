shader_type canvas_item;
render_mode blend_mix;

// 亮度低于 black_point 的像素完全透明
uniform float black_point : hint_range(0.0, 1.0) = 0.0;
// 亮度高于 white_point 的像素完全保留
uniform float white_point : hint_range(0.0, 1.0) = 1.0;
// 亮度计算方式：true = 取 R/G/B 最大值（推荐），false = 用感知亮度 luma
uniform bool use_max_channel = true;
// 是否反预乘（去除黑边/暗边，让边缘颜色更纯正）
uniform bool fix_dark_edges = true;

void fragment() {
	// COLOR 初始值 = texture(TEXTURE, UV) * modulate
	vec4 src = COLOR;

	// 计算亮度
	float lum;
	if (use_max_channel) {
		lum = max(src.r, max(src.g, src.b));
	} else {
		lum = dot(src.rgb, vec3(0.299, 0.587, 0.114));
	}

	// 把 [black_point, white_point] 映射到 [0, 1]
	float range = max(white_point - black_point, 0.0001);
	float a = clamp((lum - black_point) / range, 0.0, 1.0);

	// 输出 alpha
	COLOR.a = src.a * a;

	// 反预乘：抵消 alpha 混合带来的变暗，边缘不会发黑
	if (fix_dark_edges && a > 0.001) {
		COLOR.rgb = src.rgb / a;
	} else {
		COLOR.rgb = src.rgb;
	}
}