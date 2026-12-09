class_name Item_draw
extends Node2D

func redraw(textc: String, text_colorc: Color, rect_opacityc: float, sub_viewport: SubViewport=null):
	text = textc
	text_color = text_colorc
	rect_opacity = rect_opacityc
	if sub_viewport:
		sub_viewport.size = _content_size()
	queue_redraw()


var ban_list: Array[Vector2i] = []

@export
var text = ''

@export
var text_color = GameData.default_text_color

@export
var rect_opacity = 1.0

var start_pos: Vector2i = Vector2i.ZERO

const block_w = 60

func _ready() -> void:
	# 加入渲染口组：GameData.zh_cn 切换时全局 queue_redraw（转换在 _draw 内做，无需改数据）
	add_to_group("text_draw")

# 用于调整字符偏移的字符集
const ALNUM := "023456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+-*/\\%$@.~?<>#"

const SYMBOL := "(){}[]\"!！:;^"

## 绘制函数，负责绘制物件字面
func _draw() -> void:
	# 渲染口转换：text 永存繁体，zh_cn 开启时逐字替换后绘制（等长替换，尺寸计算不受影响）
	var disp: String = GameData.t_to_s(text)
	var index: int = 0
	var rect_color: Color = GameData.background_color
	rect_color.a *= rect_opacity
	var offset: int = 0
	var vertical_offset: int = 0
	var draw_ptr: Vector2i = start_pos

	while index < len(disp):
		vertical_offset = 0
		var ch:String = disp[index]

		if draw_ptr in ban_list:
			draw_rect(Rect2i(draw_ptr, Vector2i(block_w, block_w)), rect_color)
			draw_ptr.x += block_w
			index += 1
			continue

		if ch == '\n' or ch == '&':
			draw_ptr.y += block_w
			draw_ptr.x = start_pos.x
			index += 1
			continue

		if ch == '`':
			draw_rect(Rect2i(draw_ptr, Vector2i(block_w, block_w)), text_color)
			draw_ptr.x += block_w
			index += 1
			continue

		if ch in ALNUM:
			offset = 15

		elif ch == '_':
			offset = 10
			vertical_offset = -5

		elif ch in SYMBOL:
			offset = 20

		elif ch in "'|,":
			offset = 25
			vertical_offset = -3

		elif ch == '1':
			offset = 25

		elif ch == '…':
			offset = 5

		else:
			offset = 0

		if ch == '＿':
			draw_ptr.x += block_w
			index += 1
			continue

		draw_rect(Rect2i(draw_ptr, Vector2i(block_w, block_w)), rect_color)
		draw_char(GameData.fonts, draw_ptr+Vector2i(5+offset, 48-2+vertical_offset), ch, 55, text_color)
		draw_ptr.x += block_w
		index += 1

func _content_size() -> Vector2i:
	if text.is_empty():
		return Vector2i.ZERO
	var w := 0
	var h := 0
	var cx := 0
	for ch in text:
		if ch == '\n' or ch == '&':
			w = maxi(w, cx)
			cx = 0
			h += block_w
		else:
			cx += block_w
	w = maxi(w, cx)
	h += block_w
	return Vector2i(w + block_w*2, h + block_w*2)
