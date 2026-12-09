shader_type canvas_item;

// 灰边效果（原版 play view 收缩）：把下层画面整体居中缩小，
// 四周各留 border_px 像素的灰边。挂在全屏 ColorRect 上，
// 用屏幕纹理采样重画——内部区域 = 整幅画面压缩后铺满，边缘 = 灰色。

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
// 四周灰边宽度（像素）
uniform float border_px : hint_range(0.0, 500.0) = 60.0;
// 灰边颜色
uniform vec4 border_color : source_color = vec4(0.2, 0.2, 0.2, 1.0);

void fragment() {
	// 全屏像素尺寸（SCREEN_PIXEL_SIZE = 1/屏幕大小）
	vec2 screen = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 px = UV * screen;

	// 等比缩放：x/y 各自最多能缩 (screen-2*border)/screen，取较小者——
	// 若各用各的比例（1920x1080 下 x 缩 0.9375、y 缩 0.889）画面会横向拉伸。
	// 等比后一个方向的灰边正好 60px，另一个方向因居中留白会更宽（填灰）
	vec2 room = (screen - vec2(border_px) * 2.0) / screen;
	float s = min(room.x, room.y);
	vec2 size = screen * s;              // 缩放后的画面尺寸
	vec2 lo = (screen - size) * 0.5;     // 居中放置
	vec2 hi = lo + size;

	if (px.x < lo.x || px.y < lo.y || px.x > hi.x || px.y > hi.y) {
		// 边框带：灰
		COLOR = border_color;
	} else {
		// 内部区域：整幅下层画面等比居中缩小铺进来
		vec2 uv = (px - lo) / size;
		COLOR = texture(screen_tex, uv);
	}
}
