extends Node2D

@export var text := ""
## 竖向成句：下划线改为整列右侧的竖线，向下展开
@export var vertical := false
@export var cell := 60.0
@export var line_width := 4.0
@export var color := Color.AZURE

@export_group("Tween")
@export var grow_duration := 0.40
@export var hold_duration := 0.02
@export var shrink_duration := 0.60
@export var grow_trans := Tween.TRANS_SINE
@export var grow_ease := Tween.EASE_IN
@export var shrink_trans := Tween.TRANS_SINE
@export var shrink_ease := Tween.EASE_OUT

@export_group("Cells")
@export var cell_color := Color(1.0, 1.0, 1.0, 0.3)
@export var cell_fade := 0.08
@export var cell_stagger := 0.012
@export var done := false

@export_group("Underline")
@export var underline_color := Color(1.0, 1.0, 1.0, 0.6)
@export var underline_offset := 0.0
@export var underline_close_duration := 0.4
@export var underline_close_trans := Tween.TRANS_SINE
@export var underline_close_ease := Tween.EASE_IN

@export_group("LoopLight")
@export var loop_light_shrink_duration := 0.3
@export var loop_light_shrink_trans := Tween.TRANS_SINE
@export var loop_light_shrink_ease := Tween.EASE_IN

@export_range(0.0, 1.0) var head := 0.0:
	set(v):
		head = v
		queue_redraw()

@export_range(0.0, 1.0) var tail := 0.0:
	set(v):
		tail = v
		queue_redraw()

@export_range(0.0, 1.0) var time := 0.0:
	set(v):
		time = v
		queue_redraw()

@export_range(0.0, 1.0) var underline_open := 0.0:
	set(v):
		underline_open = v
		queue_redraw()

@export_range(0.0, 1.0) var underline_close := 0.0:
	set(v):
		underline_close = v
		queue_redraw()

var size := Vector2i.ZERO
var cell_count := 0
var text_line_list: Array[Vector2] = []
var _tween: Tween
var _underline_tween: Tween

var light_list := []
var light_tick: int = 0

func _ready() -> void:
	_recalc_size()

func _physics_process(delta: float) -> void:
	light_tick += 1
	if light_tick > 180:
		for v in light_list:
			var light = GameData.animation_object["light"].instantiate()
			light.position = v
			add_child(light)
		light_tick = 0

func _recalc_size() -> void:
	var max_w := 0
	var cur_w := 0
	var lines := 1
	cell_count = 0
	text_line_list.clear()
	light_list.clear()
	var line_start := -1
	var line_end := -1
	for ch in text:
		if ch == "&" or ch == "\n":
			if line_start >= 0:
				text_line_list.append(Vector2(line_start, line_end + 1))
			else:
				text_line_list.append(Vector2(-1, -1))
			line_start = -1
			line_end = -1
			max_w = maxi(max_w, cur_w)
			cur_w = 0
			lines += 1
		elif ch == "＿" or ch == " ":
			cur_w += 1
		else:
			if line_start < 0:
				line_start = cur_w
			line_end = cur_w
			var light = GameData.animation_object["light"].instantiate()
			light.position = Vector2i(
				int(cur_w * cell + cell * 0.5),
				int((lines - 1) * cell + cell * 0.5)
			)
			light_list.append(light.position)
			add_child(light)
			cur_w += 1
			cell_count += 1
	if line_start >= 0:
		text_line_list.append(Vector2(line_start, line_end + 1))
	else:
		text_line_list.append(Vector2(-1, -1))
	max_w = maxi(max_w, cur_w)
	size = Vector2i(int(max_w * cell), int(lines * cell))

func _cell_total() -> float:
	return cell_fade + float(maxi(cell_count - 1, 0)) * cell_stagger

func play() -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()
	head = 0.0
	tail = 0.0
	time = 0.0
	underline_open = 0.0
	underline_close = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "head", 1.0, grow_duration) \
		.set_trans(grow_trans).set_ease(grow_ease)
	_tween.parallel().tween_property(self, "time", 1.0, maxf(_cell_total(), 0.2)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.parallel().tween_property(self, "underline_open", 1.0, grow_duration / 2) \
		.set_trans(grow_trans).set_ease(grow_ease)
	_tween.tween_interval(hold_duration)
	_tween.tween_property(self, "tail", 1.0, shrink_duration) \
		.set_trans(shrink_trans).set_ease(shrink_ease)
	_tween.tween_interval(0.2)
	_tween.tween_property(self, "done", true, 0) \
		.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "time", 0.0, maxf(_cell_total(), 0.15)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return _tween

## 自毁程序：下划线关闭 → 释放自己
func _underlines() -> void:
	if _underline_tween and _underline_tween.is_valid():
		_underline_tween.kill()
	_underline_tween = create_tween()

	# 1. 下划线关闭
	_underline_tween.chain().tween_property(self, "underline_close", 1.0, underline_close_duration/2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# 2. 下划线关完，释放自己
	_underline_tween.tween_callback(queue_free)

func _draw() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var w := float(size.x)
	var h := float(size.y)
	var tl := Vector2.ZERO
	var tr := Vector2(w, 0.0)
	var bl := Vector2(0.0, h)
	var br := Vector2(w, h)
	_edge(tr, tl)
	_edge(tl, bl)
	_edge(bl, br)
	_edge(br, tr)
	_cells()
	_draw_underlines()

func _draw_underlines() -> void:
	if vertical:
		# 横句的底线旋转 90 度：位于整列左侧，从上向下展开
		var x := -underline_offset
		var top := lerpf(0.0, float(size.y), underline_close)
		var bottom := lerpf(0.0, float(size.y), underline_open)
		if bottom <= top:
			return
		draw_line(Vector2(x, top), Vector2(x, bottom), underline_color, line_width)
		return
	for i in text_line_list.size():
		var r := text_line_list[i]
		if r.x < 0.0:
			continue
		var x0 := r.x * cell
		var x1 := r.y * cell
		var left := lerpf(x0, x1, underline_close)
		var right := lerpf(x0, x1, underline_open)
		if right <= left:
			continue
		var y := float(i + 1) * cell + underline_offset
		draw_line(Vector2(left, y), Vector2(right, y), underline_color, line_width)

func _cells() -> void:
	if cell_count <= 0:
		return
	var n := cell_count
	var fade := maxf(cell_fade, 0.0001)
	var stagger := maxf(cell_stagger, 0.0)
	var total := fade + float(n - 1) * stagger
	var fade_n := fade / total
	var stagger_n := stagger / total

	var x := 0.0
	var y := 0.0
	var idx := 0
	for ch in text:
		if ch == "＿" or ch == " ":
			x += cell
			continue
		if ch == "&" or ch == "\n":
			y += cell
			x = 0.0
			continue
		var order := idx if not done else (n - 1 - idx)
		var local := clampf((time - float(order) * stagger_n) / fade_n, 0.0, 1.0)
		if local > 0.0:
			var c := Color(cell_color, cell_color.a * local)
			draw_rect(Rect2(Vector2(x, y), Vector2(cell, cell)), c)
		x += cell
		idx += 1

func _edge(p0: Vector2, p1: Vector2) -> void:
	if head <= tail:
		return
	draw_line(p0.lerp(p1, tail), p0.lerp(p1, head), color, line_width)
