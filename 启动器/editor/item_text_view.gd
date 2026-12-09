class_name ItemTextView
extends Control
## 与内核 draw.gd / Item.rebuild_collider() 共用的字面布局与预览。

var text := '':
	set(value):
		text = value
		_refresh_size()
		queue_redraw()
var text_color := Color.WHITE:
	set(value):
		text_color = value
		queue_redraw()
var opacity := 1.0:
	set(value):
		opacity = clampf(value, 0.0, 1.0)
		queue_redraw()
var backrect_opacity := 0.0:
	set(value):
		backrect_opacity = clampf(value, 0.0, 1.0)
		queue_redraw()
var cell_size := 25.0:
	set(value):
		cell_size = maxf(value, 8.0)
		_refresh_size()
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_size()

static func layout(source: String) -> Dictionary:
	var cells: Array = []
	var x := 0
	var y := 0
	var width := 0
	var max_y := 0
	var last := ''
	for ch in source:
		last = ch
		if ch == '&' or ch == '\n':
			width = maxi(width, x)
			y += 1
			max_y = maxi(max_y, y)
			x = 0
			continue
		var kind := 'blank' if ch == '＿' else ('block' if ch == '`' else 'text')
		cells.append({'ch': ch, 'pos': Vector2i(x, y), 'kind': kind, 'solid': kind != 'blank'})
		x += 1
	width = maxi(width, x)
	max_y = maxi(max_y, y)
	if last == '&' or last == '\n':
		max_y -= 1
	return {'cells': cells, 'size': Vector2i(width, max_y + 1)}

static func contains_cell(source: String, origin: Vector2i, cell: Vector2i) -> bool:
	var local := cell - origin
	for entry in layout(source)['cells']:
		if bool(entry['solid']) and entry['pos'] == local:
			return true
	return false

func _refresh_size() -> void:
	var bounds: Vector2i = layout(text)['size']
	custom_minimum_size = Vector2(maxi(bounds.x, 1), maxi(bounds.y, 1)) * cell_size

func _draw() -> void:
	var data := layout(text)
	var font := EditorTheme.zpix_font()
	var color := Color(text_color.r, text_color.g, text_color.b, text_color.a * opacity)
	var back := Color(0, 0, 0, backrect_opacity)
	for entry in data['cells']:
		if not bool(entry['solid']):
			continue
		var origin := Vector2(entry['pos']) * cell_size
		var rect := Rect2(origin, Vector2.ONE * cell_size)
		if backrect_opacity > 0.0:
			draw_rect(rect, back)
		if str(entry['kind']) == 'block':
			draw_rect(rect, color)
		else:
			draw_string(font, origin + Vector2(0, cell_size * 0.74), str(entry['ch']), HORIZONTAL_ALIGNMENT_CENTER, cell_size, int(cell_size * 0.68), color)
