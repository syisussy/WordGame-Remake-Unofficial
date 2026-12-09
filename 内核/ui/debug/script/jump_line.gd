extends Control

## 每块指令的纵向间距（从外部注入，等于 指令块高度 + VBoxContainer spacing）
var code_y: float = 39.0

## 线从指令块顶部偏移多少像素（画在块中间）
const line_top_offset: float = 17.5

## 拐弯高度：最小 10px，每跨 1 条指令加 2px，上限 60px——
## 高度直接反映跳转跨度，扫一眼读数（(高-10)/2 = 指令条数）
const bend_height_min: float = 10.0   # 基础高度（0 条指令时）
const bend_height_max: float = 60.0   # 上限（≥25 条指令封顶）
const bend_per_instruction: float = 2.0   # 每跨 1 条指令增加的高度

## 线宽
const line_width_base: float = 1.5
const line_width_top: float = 2.5

## 动画时长（秒）
const FADE_IN_LENGTH: float = 0.25    # 淡入：线从起点生长到终点
const FADE_OUT_ALPHA: float = 0.40    # 淡出：整条线透明度降到 0（不缩短）

## 颜色
const C_JMP := Color(1.0, 0.9, 0.1, 0.75)
const C_IF := Color(0.3, 0.6, 1.0, 0.75)
const C_STEP := Color(1.0, 1.0, 1.0, 1.0)

## 常显跳转线
var static_jumps: Array[Dictionary] = []
var _code_ref = null

## 滚动偏移
var scroll_y: float = 0.0

## ScrollContainer 引用（由外部注入），每帧轮询其 v_scroll_bar.value
var scroll_ref: ScrollContainer = null

## 所有活跃的 pc 步进线
## 每项: { 'from', 'to', 'progress', 'alpha' }
## - progress: 0→1 表示线从起点生长到终点（淡入阶段），之后一直保持 1
## - alpha:    1→0 表示整条线透明度降低（淡出阶段）
## 新 step_line 进来时，所有旧线的 alpha 立刻开始往 0 走，不延迟
var step_lines: Array[Dictionary] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	# 轮询滚动位置：Godot 4 ScrollContainer 没有 scroll_changed 信号，
	# 只能每帧读 v_scroll_bar.value，有变化就重绘
	if scroll_ref != null and is_instance_valid(scroll_ref):
		var v: float = scroll_ref.get_v_scroll_bar().value
		if abs(v - scroll_y) > 0.5:
			scroll_y = v
			queue_redraw()
	var changed := false
	for line in step_lines:
		# 淡入：progress 从 0 生长到 1
		if line['progress'] < 1.0:
			line['progress'] = minf(line['progress'] + delta / FADE_IN_LENGTH, 1.0)
			changed = true
		# 淡出：alpha 从当前值往 0 走（如果已经在淡出）
		if line.get('fading', false):
			line['alpha'] -= delta / FADE_OUT_ALPHA
			changed = true
	# 过滤掉 alpha <= 0 的线
	var before = step_lines.size()
	step_lines = step_lines.filter(func(l): return l['alpha'] > 0.001)
	if changed or step_lines.size() != before:
		queue_redraw()

func set_code_y(y: float) -> void:
	code_y = y
	queue_redraw()

func set_code(code: Array) -> void:
	# 换帧了立刻清空 pc 步进线——新旧帧 rip 坐标完全不对应
	step_lines.clear()
	if code == _code_ref:
		return
	_code_ref = code
	static_jumps.clear()
	if code == null:
		queue_redraw()
		return
	for i in range(code.size()):
		var cmd: Dictionary = code[i]
		var op: String = cmd.get('op', '')
		var args: Array = cmd.get('args', [])
		if op == 'jmp':
			if args.size() >= 1 and args[0] is int:
				static_jumps.append({'from': i, 'to': args[0], 'is_jmp': true})
		elif op == 'if_jmp':
			if args.size() >= 2 and args[1] is int:
				static_jumps.append({'from': i, 'to': args[1], 'is_jmp': false})
	queue_redraw()

func step_line(_from: int, _to: int) -> void:
	# 所有旧线立刻开始淡出（不延迟）
	for line in step_lines:
		line['fading'] = true
	# append 新线：progress=0 开始生长，alpha=1，还没 fading
	step_lines.append({
		'from': _from,
		'to': _to,
		'progress': 0.0,
		'alpha': 1.0,
		'fading': false,
	})
	queue_redraw()

func set_scroll_y(y: float) -> void:
	if abs(y - scroll_y) > 0.5:
		scroll_y = y
		queue_redraw()

func _y_of(pc: int) -> float:
	return pc * code_y + line_top_offset - scroll_y

## 拐弯高度 = bend_height_min + 跨过的指令条数 × bend_per_instruction
## （截断在 max）。指令条数用像素距离 / code_y 换算，天然跟随行距
func _bend_height(from_y: float, to_y: float) -> float:
	var instructions := absf(to_y - from_y) / code_y
	return minf(bend_height_min + instructions * bend_per_instruction, bend_height_max)

func _build_bezier_points(from_y: float, to_y: float) -> PackedVector2Array:
	var edge_x: float = 0.0
	var mx: float = _bend_height(from_y, to_y)
	var cy1: float = from_y + (to_y - from_y) * 0.35
	var cy2: float = from_y + (to_y - from_y) * 0.65
	var pts := PackedVector2Array()
	pts.append(Vector2(edge_x, from_y))
	pts.append(Vector2(mx, from_y))
	pts.append(Vector2(mx, cy1))
	pts.append(Vector2(mx, cy2))
	pts.append(Vector2(mx, to_y))
	pts.append(Vector2(edge_x, to_y))
	return pts

func _sample_bezier(pts: PackedVector2Array, samples: int = 24) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.append(pts[0])
	for i in range(samples):
		var t: float = float(i + 1) / float(samples)
		result.append(_cubic(pts[0], pts[1], pts[2], pts[3], t))
	for i in range(samples):
		var t: float = float(i + 1) / float(samples)
		result.append(_cubic(pts[3], pts[4], pts[5], pts[5], t))
	return result

func _cubic(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	return u*u*u*p0 + 3*u*u*t*p1 + 3*u*t*t*p2 + t*t*t*p3

func _draw_static_line(from_pc: int, to_pc: int, is_jmp: bool) -> void:
	var y1: float = _y_of(from_pc)
	var y2: float = _y_of(to_pc)
	var upper: float = min(y1, y2)
	var lower: float = max(y1, y2)
	if lower < -30 or upper > size.y + 30:
		return
	var color := C_JMP if is_jmp else C_IF
	var pts := _build_bezier_points(y1, y2)
	var sampled := _sample_bezier(pts)
	for i in range(sampled.size() - 1):
		draw_line(sampled[i], sampled[i + 1], color, line_width_base)
	var arrow_tip: Vector2 = Vector2(-1.0, y2)
	var arrow_top: Vector2 = Vector2(5.5, y2 - 4.0)
	var arrow_bot: Vector2 = Vector2(5.5, y2 + 4.0)
	draw_colored_polygon(PackedVector2Array([arrow_tip, arrow_top, arrow_bot]), color)

## 画一条带 progress 长度截断 + alpha 透明度的 pc 步进线
func _draw_one_step_line(from_pc: int, to_pc: int, progress: float, alpha: float) -> void:
	if alpha <= 0.001 or progress <= 0.0:
		return
	var y1: float = _y_of(from_pc)
	var y2: float = _y_of(to_pc)
	var pts := _build_bezier_points(y1, y2)
	var sampled := _sample_bezier(pts)
	var total_len: float = 0.0
	for i in range(sampled.size() - 1):
		total_len += (sampled[i + 1] - sampled[i]).length()
	if total_len < 0.01:
		return
	var visible_len: float = total_len * progress
	var drawn_len: float = 0.0
	var color: Color = C_STEP
	color.a = alpha  # 整条线统一透明度，progress 不再控 alpha
	for i in range(sampled.size() - 1):
		var seg_start: Vector2 = sampled[i]
		var seg_end: Vector2 = sampled[i + 1]
		var seg_len: float = (seg_end - seg_start).length()
		if drawn_len >= visible_len:
			break
		var seg_left: float = visible_len - drawn_len
		if seg_left >= seg_len:
			draw_line(seg_start, seg_end, color, line_width_top)
			drawn_len += seg_len
		else:
			var t: float = seg_left / seg_len
			draw_line(seg_start, seg_start.lerp(seg_end, t), color, line_width_top)
			drawn_len = visible_len
	if progress > 0.45:
		var arrow_alpha: float = alpha * (progress - 0.45) / 0.55
		if arrow_alpha > 0:
			var arrow_color: Color = C_STEP
			arrow_color.a = arrow_alpha
			var arrow_tip: Vector2 = Vector2(-1.0, y2)
			var arrow_top: Vector2 = Vector2(6.5, y2 - 4.5)
			var arrow_bot: Vector2 = Vector2(6.5, y2 + 4.5)
			draw_colored_polygon(PackedVector2Array([arrow_tip, arrow_top, arrow_bot]), arrow_color)

func _draw() -> void:
	for jump in static_jumps:
		_draw_static_line(jump['from'], jump['to'], jump['is_jmp'])
	for line in step_lines:
		_draw_one_step_line(line['from'], line['to'], line['progress'], line['alpha'])
