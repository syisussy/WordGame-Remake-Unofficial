extends Control
## 手动行着色的日志渲染节点。TextEdit 的 set_line_background_color 在
## "追加 + remove_line_at 掉头"的动态行场景下不可靠，干脆自己画：
## 每行 = 背景色块（draw_rect）+ 文字（draw_string），想什么色就什么色。
## 使用姿势：放在 ScrollContainer 里，行数多时靠 custom_minimum_size
## 撑出滚动范围；提供 scroll_to_bottom 跟最新行。

const FONT := preload('res://fonts/Zpix-v3.1.6.ttf')
const FONT_SIZE := 20
const LINE_HEIGHT := 26   # 字号 20 + 行距

## 行缓冲：[{text, color}]。满了从头顶 FIFO 掉最旧的（与 LoggerSink
## 的 MAX_LINES 同源即可，由 console 侧设置）
var rows: Array = []
var max_rows := 2000

## 贴底跟随开关：用户滚动离开底部就关，滚回底部自动开。
## 由 _process 每帧钉底——追加时 min size 的布局更新是延迟的，
## set_deferred 设 scroll_vertical 会被夹在旧范围（实测批量追加直接失效），
## 每帧对齐 bar.max_value 才稳。
var _follow := true
## 程序自己改滚动值时置真，避免把 pin 动作误判成用户浏览
var _pinning := false

## 长行裁剪：行内容可能超出节点宽度，超出部分直接裁掉（不开横向滚动条，
## 日志一行看不全比左右拖动更难受）
func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # 不挡 ScrollContainer 滚轮
	var box := get_parent() as ScrollContainer
	if box != null:
		box.get_v_scroll_bar().value_changed.connect(_on_scroll_changed)

func _process(_delta: float) -> void:
	if _follow:
		_pin_bottom()

## 追加一行。跟随状态由 _process 统一钉底；浏览中 FIFO 掉行时反向补偿，
## 保证视野钉在同一批行上不漂移
func append_line(text: String, color: Color) -> void:
	rows.append({'text': text, 'color': color})
	if rows.size() > max_rows:
		rows.pop_front()
		if not _follow:
			# 掉头后所有行整体上移一行，同一个 scroll_vertical 看到的内容
			# 会往下漂一行——滚回一行抵消
			_shift_scroll(-LINE_HEIGHT)
	custom_minimum_size.y = rows.size() * LINE_HEIGHT
	queue_redraw()

## 当前是否贴底（容差一行，规避亚像素误差）
func _is_at_bottom() -> bool:
	var box := get_parent() as ScrollContainer
	if box == null:
		return true
	var bar := box.get_v_scroll_bar()
	if bar.max_value <= bar.page:
		return true
	return bar.value + bar.page >= bar.max_value - LINE_HEIGHT

## 滚到可滚范围的最底（超出部分 ScrollContainer 自己会夹住）
func _pin_bottom() -> void:
	var box := get_parent() as ScrollContainer
	if box == null:
		return
	var bar := box.get_v_scroll_bar()
	var target := int(bar.max_value - bar.page)
	if target <= 0 or box.scroll_vertical == target:
		return
	_pinning = true
	box.scroll_vertical = target
	_pinning = false

func _on_scroll_changed(_value: float) -> void:
	if _pinning:
		return
	_follow = _is_at_bottom()

## 延迟微调滚动值（min size 的生效是延迟的，直接改会被布局吃掉）
func _shift_scroll(dy: int) -> void:
	var box := get_parent() as ScrollContainer
	if box != null:
		box.set_deferred('scroll_vertical', box.scroll_vertical + dy)

func scroll_to_bottom() -> void:
	_follow = true
	_pin_bottom()

func clear() -> void:
	rows.clear()
	custom_minimum_size.y = 0
	_follow = true
	queue_redraw()

func _draw() -> void:
	var width := size.x
	for i in rows.size():
		var y := i * LINE_HEIGHT
		var bg: Color = rows[i]['color']
		draw_rect(Rect2(0, y, width, LINE_HEIGHT), bg)
		# 字色 = 自己背景色的实色版（alpha 钉成 1）——背景是 0.5 淡色时，
		# 文字用同色实色打在暗底上，正好是终端那种"彩色字"效果
		var font_color := Color(bg.r, bg.g, bg.b, 1.0)
		FONT.draw_string(get_canvas_item(),
			Vector2(4, y + LINE_HEIGHT - 5),   # 基线下移：字号 20 行高 26，底部留 5px
			rows[i]['text'],
			HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, font_color)
