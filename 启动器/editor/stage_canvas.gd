class_name StageCanvas
extends Control
## 编辑器舞台画布：相机（pan/zoom）+ 网格/物件渲染 + 输入转发。
## 数据不在这里：set_items() 注入物件数组（引用），set_selection() 注入选中 id。
## 交互定案（12-04）：滚轮=以光标为中心缩放（不上下平移）/ 中键按住=平移（旧逻辑）
## / Alt+左键=平移 / 左键=选中（转发）/ 右键=选中+选项菜单（转发）/ Ctrl 多选在 shell 侧。

signal cell_left(cell: Vector2i, ctrl: bool, shift: bool)
signal cell_right(cell: Vector2i, at: Vector2)
signal place_requested(x: int, y: int, keep_tool: bool, item_type: String)
signal tool_cancelled
signal hover_changed(cell: Vector2i)
signal zoom_changed(z: float)
signal item_drag_started(item_id: int, cell: Vector2i)
signal item_drag_preview_requested(delta: Vector2i)
signal item_drag_commit_requested(delta: Vector2i)
signal item_drag_cancelled
## Ctrl + 空地拖拽框选：松手时发出地图格坐标矩形（含首尾格）
signal frame_select(rect: Rect2i)

## 放置工具外观与物件渲染数据统一取自 ItemTypes 注册表

const ItemTextLayout = preload('res://editor/item_text_view.gd')
const CELL := 48.0
const MARGIN := 6
const ZOOM_MIN := 0.3
const ZOOM_MAX := 2.5
## 地图格数下限与内核一致（BaseMap.size 最小 31×17，即 32×18 格 = 视口大小）
const MIN_COLS := 32
const MIN_ROWS := 18
const MAX_COLS := 256
const MAX_ROWS := 256
const DRAG_THRESHOLD := 5.0

# 配色对齐《文字游戏世界》原版（图2 青色网格 + 深色舞台）
const C_BG := Color(0.031, 0.031, 0.035, 1)
const C_OUT := Color(0.055, 0.055, 0.067, 1)
const C_IN := Color(0.078, 0.078, 0.094, 1)
const C_GRID := Color(0.0, 0.62, 0.66, 0.30)
const C_EDGE := Color(1.0, 0.843, 0.369, 0.45)
const C_HOVER := Color(1, 1, 1, 0.16)
const C_SELECT := Color(1.0, 0.91, 0.23, 1)
const C_GHOST := Color(1.0, 0.91, 0.23, 0.60)

var pan := Vector2(60, 60)
var zoom := 1.0
## 当前关卡的地图格数（编辑器按"格数"存 level['size']，内核存 size-1）
var cols := MIN_COLS
var rows := MIN_ROWS
var _items: Array = []
var _selection: Array = []
var _ghost_text := ''
var _ghost_color := Color(1, 1, 1, 0.5)
## 代码编辑器断点检查投射的打字机虚影：{cells, ref_ids, color, ...}
var _type_preview: Dictionary = {}
var _type_preview_owner := 0
var _tool_type := ''
var _hover := Vector2i(-9999, -9999)
var _panning := false
var _pan_btn := MOUSE_BUTTON_MIDDLE
var _pan_start := Vector2.ZERO
var _pan_origin := Vector2.ZERO
var _press_active := false
var _press_pos := Vector2.ZERO
var _press_cell := Vector2i.ZERO
var _press_ctrl := false
var _press_shift := false
var _press_item_id := -1
var _dragging := false
var _drag_preview_ids: Array = []
var _drag_preview_delta := Vector2i.ZERO
## Ctrl 框选拖拽状态：_framing 时鼠标移动画矩形，松手发 frame_select
var _framing := false
var _frame_start := Vector2i.ZERO
var _frame_end := Vector2i.ZERO
var _zpix: Font

func _ready() -> void:
	add_to_group('stage_canvas')
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_zpix = _load_zpix()
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(_on_resized)
	call_deferred('fit_view')

func _load_zpix() -> Font:
	const P := 'res://resources/fonts/Zpix-v3.1.6.ttf'
	if ResourceLoader.exists(P):
		var f := load(P) as Font
		if f != null:
			return f
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(['Microsoft YaHei', 'Noto Sans SC', 'SimHei', 'sans-serif'])
	return sf

func _on_resized() -> void:
	queue_redraw()

## 设置地图格数（下限与内核一致 32×18）。refit = 重新适配视图。
func set_map_size(c: int, r: int, refit := true) -> void:
	cols = clampi(c, MIN_COLS, MAX_COLS)
	rows = clampi(r, MIN_ROWS, MAX_ROWS)
	if refit:
		fit_view()
	else:
		queue_redraw()

# ---------- 相机 ----------

func cell_to_screen(c: Vector2) -> Vector2:
	return pan + c * CELL * zoom

func screen_to_cell(p: Vector2) -> Vector2:
	return (p - pan) / (CELL * zoom)

func floor_cell(p: Vector2) -> Vector2i:
	var c := screen_to_cell(p)
	return Vector2i(floori(c.x), floori(c.y))

func fit_view() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	# Fit the playable grid itself; off-grid space remains available by panning.
	var w := float(cols) + 2.0
	var h := float(rows) + 2.0
	var z := minf((size.x - 40.0) / (w * CELL), (size.y - 40.0) / (h * CELL))
	zoom = clampf(minf(z, 1.4), ZOOM_MIN, ZOOM_MAX)
	pan = (size - Vector2(cols, rows) * CELL * zoom) / 2.0
	zoom_changed.emit(zoom)
	queue_redraw()

func zoom_at(at: Vector2, factor: float) -> void:
	var before := screen_to_cell(at)
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	pan = at - before * CELL * zoom
	zoom_changed.emit(zoom)
	queue_redraw()

## Center a cell without changing the current zoom level.
func focus_cell(cell: Vector2i) -> void:
	var center := cell_to_screen(Vector2(cell) + Vector2(0.5, 0.5))
	pan += size * 0.5 - center
	queue_redraw()

func cell_global_rect(cell: Vector2i) -> Rect2:
	var o := get_global_rect().position + cell_to_screen(Vector2(cell.x, cell.y))
	return Rect2(o, Vector2(CELL * zoom, CELL * zoom))

# ---------- 数据注入 ----------

func set_items(a: Array) -> void:
	_items = a
	queue_redraw()

func set_selection(a: Array) -> void:
	_selection = a
	queue_redraw()

func set_item_drag_preview(ids: Array, delta: Vector2i) -> void:
	_drag_preview_ids = ids.duplicate()
	_drag_preview_delta = delta
	queue_redraw()

func is_item_dragging() -> bool:
	return _dragging

func cancel_item_drag() -> void:
	if not _dragging:
		_reset_press()
		return
	_dragging = false
	_reset_press()
	_drag_preview_ids.clear()
	_drag_preview_delta = Vector2i.ZERO
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	item_drag_cancelled.emit()
	queue_redraw()

func _reset_press() -> void:
	_press_active = false
	_press_item_id = -1
	_press_ctrl = false
	_press_shift = false
	_framing = false

## 框选矩形（地图格坐标，含首尾格）：把按下格与当前格取 min/max 再 +1
func _frame_rect() -> Rect2i:
	var a := Vector2i(mini(_frame_start.x, _frame_end.x), mini(_frame_start.y, _frame_end.y))
	var b := Vector2i(maxi(_frame_start.x, _frame_end.x), maxi(_frame_start.y, _frame_end.y))
	return Rect2i(a, b - a + Vector2i.ONE)

func set_ghost(text: String, col: Color) -> void:
	_ghost_text = text
	_ghost_color = col
	queue_redraw()

func clear_ghost() -> void:
	_ghost_text = ''
	queue_redraw()

## 断点检查投射的指令结果虚影。owner = 发起检查的代码编辑器实例 id，
## 编辑器销毁时只清掉自己的预览，不会误删别的编辑器的检查结果。
func set_typewriter_preview(preview: Dictionary, owner_id: int) -> void:
	_type_preview = preview
	_type_preview_owner = owner_id
	queue_redraw()

func clear_typewriter_preview(owner_id: int) -> void:
	if _type_preview_owner == owner_id:
		_type_preview = {}
		_type_preview_owner = 0
		queue_redraw()

## 进入/退出放置状态（虚影跟随鼠标，左键落格）
func set_tool(t: String) -> void:
	_tool_type = t
	if t == '':
		clear_ghost()
		return
	var st: Dictionary = ItemTypes.TOOL_STYLES.get(t, {})
	if st.is_empty():
		clear_ghost()
		return
	set_ghost(str(st.get('text', '?')), st.get('color', Color.WHITE))

## 命中测试与绘制共用内核字面布局；＿ 虽不画实体字，仍占据物件格。
## 返回该格所有物件（按 z 从高到低），供选中与"重叠物件"浮层使用。
func hit_test(cell: Vector2i) -> Array:
	var hits := []
	for it in _items:
		var pv: Array = it.get('pos', [-99999, -99999])
		var origin := Vector2i(int(pv[0]), int(pv[1]))
		if ItemTextLayout.contains_cell(str(it.get('text', '')), origin, cell, true):
			hits.append(it)
	var cmp := func(a, b): return _z(a) > _z(b)
	hits.sort_custom(cmp)
	return hits

func _z(it: Dictionary) -> int:
	var li := ['back', 'mid', 'front'].find(str(it.get('layer', 'mid')))
	return maxi(li, 0) * 2000 + int(it.get('level', 0))

## 框选命中：返回字面占据格与 rect 相交的所有物件 id（含玩家）。
## 用字面矩形相交而非逐格相交——框选是"沾到即选中"，比单击逐格判定宽松。
func frame_hit(rect: Rect2i) -> Array:
	var out := []
	for it in _items:
		var pv: Array = it.get('pos', [-99999, -99999])
		var origin := Vector2i(int(pv[0]), int(pv[1]))
		var size: Vector2i = ItemTextLayout.layout(str(it.get('text', '')))['size']
		var ib := Rect2i(origin, Vector2i(maxi(size.x, 1), maxi(size.y, 1)))
		if ib.intersects(rect):
			out.append(int(it.get('id', -1)))
	return out

# ---------- 渲染 ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	var s := CELL * zoom
	var origin := cell_to_screen(Vector2.ZERO)
	# 图外余量 / 图内底色
	draw_rect(Rect2(pan - Vector2(MARGIN, MARGIN) * s,
		Vector2(cols + MARGIN * 2, rows + MARGIN * 2) * s), C_OUT)
	draw_rect(Rect2(origin, Vector2(cols, rows) * s), C_IN)
	# 网格线（青）
	for i in range(cols + 1):
		var px := origin.x + i * s
		draw_line(Vector2(px, origin.y), Vector2(px, origin.y + rows * s), C_GRID, 1.0)
	for j in range(rows + 1):
		var py := origin.y + j * s
		draw_line(Vector2(origin.x, py), Vector2(origin.x + cols * s, py), C_GRID, 1.0)
	draw_rect(Rect2(origin, Vector2(cols, rows) * s), C_EDGE, false, 1.0)
	# 物件（按 z 从低到高画，保证上层盖住下层）
	var ordered := _items.duplicate(false)
	var cmp := func(a, b): return _z(a) < _z(b)
	ordered.sort_custom(cmp)
	# 打字机 {物件名} 令牌在内核里会把物件瞬移到打字位，
	# 预览时隐藏原位置的它，再在打字位画虚影，直观表达「替换物件」。
	# 只有打字机预览会临时挪走 {物件} 引用到的物件；传送 / 创建预览不隐藏原物件。
	var hidden_ids: Array = _type_preview.get('ref_ids', []) \
			if str(_type_preview.get('kind', '')) == 'typewriter' else []
	for it in ordered:
		if hidden_ids.has(int(it.get('id', -1))):
			continue
		_draw_item(it, s)
	# 断点检查：指令结果虚影（打字机 / 创建物件 / 传送与跳到）
	if not _type_preview.is_empty():
		_draw_type_preview(s)
	# 手持工具虚影
	if _ghost_text != '' and _hover.x > -999:
		var gp := cell_to_screen(Vector2(_hover.x, _hover.y))
		draw_rect(Rect2(gp, Vector2(s, s)), C_GHOST, false, 2.0)
		_draw_centered(_ghost_text, gp, s, Color(_ghost_color.r, _ghost_color.g, _ghost_color.b, 0.65))
	# 悬停格
	if _hover.x > -999:
		var hp := cell_to_screen(Vector2(_hover.x, _hover.y))
		draw_rect(Rect2(hp + Vector2(0.5, 0.5), Vector2(s - 1, s - 1)), C_HOVER, false, 1.0)
	# Ctrl 框选矩形（含首尾格，半透明填充 + 亮边框）
	if _framing:
		var r := _frame_rect()
		var fp := cell_to_screen(Vector2(r.position))
		var fs := Vector2(r.size) * s
		draw_rect(Rect2(fp, fs), Color(C_SELECT.r, C_SELECT.g, C_SELECT.b, 0.14))
		draw_rect(Rect2(fp, fs), C_SELECT, false, 1.5)

func _draw_item(it: Dictionary, s: float) -> void:
	var pv: Array = it.get('pos', [0, 0])
	var draw_pos := Vector2i(int(pv[0]), int(pv[1]))
	if _drag_preview_ids.has(int(it.get('id', -1))):
		draw_pos += _drag_preview_delta
	var o := cell_to_screen(Vector2(draw_pos))
	# 物件渲染 = 内核条目本体字段（text / text_color），编辑器不造私有渲染字段
	var text := str(it.get('text', ''))
	var data := ItemTextLayout.layout(text)
	var bounds: Vector2i = data['size']
	var bbox := Rect2(o, Vector2(maxi(bounds.x, 1), maxi(bounds.y, 1)) * s)
	var back_alpha := clampf(float(it.get('backrect_opacity', 1.0)), 0.0, 1.0)
	var col := Color.WHITE
	if Color.html_is_valid(str(it.get('text_color', '#FFFFFFFF'))):
		col = Color.html(str(it.get('text_color', '#FFFFFFFF')))
	var alpha := clampf(float(it.get('opacity', 1.0)), 0.0, 1.0)
	var tcol := Color(col.r, col.g, col.b, col.a * alpha)
	for entry in data['cells']:
		if not bool(entry['solid']):
			continue
		var cell_origin := o + Vector2(entry['pos']) * s
		if back_alpha > 0.0:
			draw_rect(Rect2(cell_origin, Vector2.ONE * s), Color(0.0, 0.0, 0.0, back_alpha))
		if str(entry['kind']) == 'block':
			draw_rect(Rect2(cell_origin, Vector2.ONE * s), tcol)
		else:
			_draw_centered(str(entry['ch']), cell_origin, s, tcol)
	var id := int(it.get('id', -1))
	if _selection.has(id):
		draw_rect(Rect2(o - Vector2(1, 1), bbox.size + Vector2(2, 2)), C_SELECT, false, 2.0)

func _draw_centered(ch: String, o: Vector2, s: float, col: Color) -> void:
	var f := _zpix if _zpix != null else ThemeDB.fallback_font
	var fs := int(s * 0.62)
	draw_string(f, Vector2(o.x, o.y + s * 0.72), ch, HORIZONTAL_ALIGNMENT_CENTER, s, fs, col)

## 断点结果预览：typewriter = 打字机虚影；create_item = 新物件虚影；move_to = 路径与目标格。
## ＿ 画下划线提示空位，` 画实心块，{物件} 的字用浅蓝区分。
func _draw_type_preview(s: float) -> void:
	var preview_kind := str(_type_preview.get('kind', 'typewriter'))
	if preview_kind == 'move_to':
		_draw_move_preview(s)
		return
	var cells: Array = _type_preview.get('cells', [])
	if cells.is_empty():
		if preview_kind == 'create_item':
			_draw_empty_create_marker(s)
		return
	var color := Color.WHITE
	var raw_color := str(_type_preview.get('color', '#FFFFFFFF'))
	if Color.html_is_valid(raw_color):
		color = Color.html(raw_color)
	var glyph := Color(color.r, color.g, color.b, 0.62)
	var ref_glyph := Color(0.62, 0.92, 1.0, 0.78)
	var back := Color(0, 0, 0, 0.60)
	var min_cell := Vector2i(1 << 30, 1 << 30)
	var max_cell := Vector2i(-(1 << 30), -(1 << 30))
	for entry in cells:
		var p: Vector2i = entry.get('pos', Vector2i.ZERO)
		min_cell = Vector2i(mini(min_cell.x, p.x), mini(min_cell.y, p.y))
		max_cell = Vector2i(maxi(max_cell.x, p.x), maxi(max_cell.y, p.y))
		var o := cell_to_screen(Vector2(p))
		var kind := str(entry.get('kind', 'text'))
		if kind == 'blank':
			# 空位：不落字，只画短下划线，避免和背景网格混淆
			draw_line(o + Vector2(s * 0.22, s * 0.78), o + Vector2(s * 0.78, s * 0.78),
					Color(color.r, color.g, color.b, 0.50), 2.0)
			continue
		draw_rect(Rect2(o, Vector2(s, s)), back)
		if kind == 'block':
			draw_rect(Rect2(o + Vector2(2, 2), Vector2(s - 4, s - 4)), glyph)
		else:
			_draw_centered(str(entry.get('ch', '')), o, s,
					ref_glyph if kind == 'ref' else glyph)
	# 预览范围框：提示这段结果会覆盖的地图区域
	var bounds := Rect2(cell_to_screen(Vector2(min_cell)),
			Vector2(max_cell - min_cell + Vector2i.ONE) * s)
	if preview_kind == 'create_item':
		# 新物件用绿色虚线框，和打字机的青色实线框区分
		var frame := Color(0.55, 0.95, 0.70, 0.80)
		_draw_dashed_rect(bounds.grow(3.0), frame)
		draw_string(ThemeDB.fallback_font, bounds.position + Vector2(0, -6), '新物件',
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, frame)
	else:
		draw_rect(bounds.grow(2.0), Color(0.31, 0.79, 0.69, 0.55), false, 1.5)

func _draw_dashed_rect(rect: Rect2, color: Color) -> void:
	var p := rect.position
	var q := rect.position + rect.size
	var top_right := Vector2(q.x, p.y)
	var bottom_left := Vector2(p.x, q.y)
	draw_dashed_line(p, top_right, color, 1.2, 5.0)
	draw_dashed_line(top_right, q, color, 1.2, 5.0)
	draw_dashed_line(q, bottom_left, color, 1.2, 5.0)
	draw_dashed_line(bottom_left, p, color, 1.2, 5.0)

## 空字面的新物件没有可画的字，只在 pos 格画一个虚线占位框。
func _draw_empty_create_marker(s: float) -> void:
	var pos: Array = _type_preview.get('pos', [0, 0])
	var o := cell_to_screen(Vector2(int(pos[0]), int(pos[1])))
	var col := Color(0.55, 0.95, 0.70, 0.80)
	_draw_dashed_rect(Rect2(o, Vector2(s, s)).grow(3.0), col)
	draw_string(ThemeDB.fallback_font, o + Vector2(0, -6), '新物件',
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

## 传送器 / 跳到：虚线路径 + 箭头 + 目标方框，标出物件将被送到哪一格。
func _draw_move_preview(s: float) -> void:
	var col := Color(0.55, 0.80, 1.0, 0.95)
	var to: Array = _type_preview.get('to', [0, 0])
	var to_o := cell_to_screen(Vector2(int(to[0]), int(to[1])))
	var from = _type_preview.get('from', null)
	if from is Array and (from as Array).size() >= 2:
		var from_o := cell_to_screen(Vector2(int(from[0]), int(from[1])))
		var a := from_o + Vector2.ONE * s * 0.5
		var b := to_o + Vector2.ONE * s * 0.5
		if a != b:
			draw_dashed_line(a, b, col, 1.6, 7.0)
			var dir := (b - a).normalized()
			var side := dir.rotated(PI * 0.5) * 5.0
			draw_line(b - dir * 9.0 + side, b, col, 1.6)
			draw_line(b - dir * 9.0 - side, b, col, 1.6)
		draw_arc(a, 4.0, 0.0, TAU, 16, col, 1.4)
	draw_rect(Rect2(to_o, Vector2(s, s)).grow(2.0), col, false, 2.0)
	draw_line(to_o + Vector2(s * 0.3, s * 0.3), to_o + Vector2(s * 0.7, s * 0.7),
			Color(col.r, col.g, col.b, 0.6), 1.2)
	draw_line(to_o + Vector2(s * 0.3, s * 0.7), to_o + Vector2(s * 0.7, s * 0.3),
			Color(col.r, col.g, col.b, 0.6), 1.2)
	var label := str(_type_preview.get('target', ''))
	if not label.is_empty():
		draw_string(ThemeDB.fallback_font, to_o + Vector2(0, -6), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

# ---------- 交互 ----------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, 1.1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, 1.0 / 1.1)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			if _dragging:
				cancel_item_drag()
			_reset_press()
			_start_pan(mb.position, MOUSE_BUTTON_MIDDLE)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and not mb.pressed:
			_panning = false
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if _dragging:
				cancel_item_drag()
			_reset_press()
			if _tool_type != '':
				tool_cancelled.emit()
			else:
				cell_right.emit(floor_cell(mb.position), get_global_mouse_position())
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _tool_type != '':
			var pc := floor_cell(mb.position)
			place_requested.emit(pc.x, pc.y, mb.shift_pressed, _tool_type)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and mb.alt_pressed:
			_reset_press()
			_start_pan(mb.position, MOUSE_BUTTON_LEFT)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_press_active = true
			_press_pos = mb.position
			_press_cell = floor_cell(mb.position)
			_press_ctrl = mb.ctrl_pressed
			_press_shift = mb.shift_pressed
			_press_item_id = -1
			var hits := hit_test(_press_cell)
			if not hits.is_empty():
				_press_item_id = int(hits[0].get('id', -1))
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _panning and _pan_btn == MOUSE_BUTTON_LEFT:
				_panning = false
			elif _dragging:
				var delta := floor_cell(mb.position) - _press_cell
				_dragging = false
				_reset_press()
				mouse_default_cursor_shape = Control.CURSOR_ARROW
				item_drag_commit_requested.emit(delta)
			elif _press_active:
				if _framing:
					frame_select.emit(_frame_rect())
				else:
					cell_left.emit(_press_cell, _press_ctrl, _press_shift)
				_reset_press()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			pan = _pan_origin + (mm.position - _pan_start)
		elif _dragging:
			item_drag_preview_requested.emit(floor_cell(mm.position) - _press_cell)
		elif _press_active:
			# Ctrl + 空地起手：超过阈值进入框选（物件上起手仍走拖拽移动）
			if _press_ctrl and _press_item_id < 0 and mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD:
				_framing = true
				_frame_start = _press_cell
				_frame_end = floor_cell(mm.position)
			elif not _press_ctrl and _press_item_id >= 0 and mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD:
				_dragging = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				item_drag_started.emit(_press_item_id, _press_cell)
				item_drag_preview_requested.emit(floor_cell(mm.position) - _press_cell)
			elif _framing:
				_frame_end = floor_cell(mm.position)
		else:
			var c := floor_cell(mm.position)
			if c != _hover:
				_hover = c
				hover_changed.emit(c)
		queue_redraw()

func _start_pan(p: Vector2, btn: int) -> void:
	_panning = true
	_pan_btn = btn
	_pan_start = p
	_pan_origin = pan

func _on_mouse_exited() -> void:
	_hover = Vector2i(-9999, -9999)
	hover_changed.emit(_hover)
	queue_redraw()

# ---------- 拖拽放置（物件栏按钮拖进来直接落格） ----------

func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and str(data.get('type', '')) == 'wgr_place'

func _drop_data(pos: Vector2, data: Variant) -> void:
	var t := str(data.get('item_type', ''))
	if t == '':
		return
	var c := floor_cell(pos)
	place_requested.emit(c.x, c.y, false, t)
