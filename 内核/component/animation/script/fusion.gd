extends Node2D

## 融合动画：数值对齐原版 PlayerPerson 的 merge 演出。
## 原版数据（PlayerPerson.tscn 的 effect/WordSprite 与 merge_event 动画）：
##   0 ~ 0.35s  人形残影沿方向滑 60px；0.1s 内沿轴压到 0.5、垂直拉到 1.25，0.35s 回正
##   0.35s      目标字换成结果字并变黄（modulate.b=0）；黄闪 α0.3，0.5s 前淡出
##   0.4 ~ 0.65s 目标格金边 60→120 扩散，α 0.3→0
## 本重做版里“结果字”长在主动字身上，所以这些效果都落在主动字上；
## 被融合的字保持原样，只作为落点。
##
## 【不打弯】Item 原点在格子左上角，字面视觉中心在局部 (30,30)*scale。
## 每帧按中心反推 position，缩放严格以字面中心为基准。

var mover: Item = null
var to_text: String = ''
var cell: Vector2i = Vector2i.ZERO

var _axis: Vector2 = Vector2.RIGHT
var _horizontal := false
var _start_center: Vector2
var _fx_center: Vector2
var _scale0: Vector2 = Vector2.ONE
var _flash := 0.0:
	set(v):
		_flash = v
		queue_redraw()
## 金边进度：-1 = 未开始，0~1 = 扩散淡出
var _ring := -1.0:
	set(v):
		_ring = v
		queue_redraw()

const DUR_HOP := 0.35      # 原版人形残影滑入时长
const DUR_FLASH := 0.15    # 0.35 → 0.5s
const RING_DELAY := 0.05   # 原版金边 0.4s 才出现
const DUR_RING := 0.25     # 0.4 → 0.65s

# 位移：前 0.05s 蓄住（0.143 = 0.05/0.35），再推进 60px
const T_OFF := [0.0, 0.143, 1.0]
const OFF := [0.0, 0.0, 60.0]
# 缩放：0.1s 达到极值（0.286 = 0.1/0.35）
const T_SCALE := [0.0, 0.286, 1.0]
const S_ALONG := [1.0, 0.5, 1.0]
const S_PERP := [1.0, 1.25, 1.0]

func start(d: GameData.direction) -> void:
	z_index = 4002
	if mover == null or not is_instance_valid(mover):
		push_warning('fusion: mover 未填')
		queue_free()
		return
	_axis = Vector2(GameData.base_map.get_direction_vec2i(d))
	_horizontal = _axis.x != 0.0
	# 掐掉上一段融合的残留（可能还在做离开回弹），恢复基准缩放
	_kill_prev_fusion_fx()
	if mover._fusion_active:
		_scale0 = mover._fusion_base_scale
		mover.scale = _scale0
		mover.position = mover.pos * Item.block_w
	else:
		_scale0 = mover.scale
	_start_center = mover.position + Vector2(30, 30) * _scale0

	# 重入融合：途中先闪回原字面（原版旧字立即还原 + 人影从旧字滑入）
	mover.begin_fusion_hop()
	# 动画期间背景块隐藏（rect_opacity→0），动画节点退出时由 _exit_tree 恢复旧值
	mover.hide_bg_for_fusion(self)

	# 原版人字融合音效：随机三选一
	Sound.play('user/power/SE_human_merge_' + str(randi_range(1, 3)))

	var tw := create_tween()
	tw.tween_method(func(u: float):
		var along := _sample(T_SCALE, S_ALONG, u)
		var perp := _sample(T_SCALE, S_PERP, u)
		var k := Vector2(along, perp) if _horizontal else Vector2(perp, along)
		_set_scale_at_center(mover, _start_center + _axis * _sample(T_OFF, OFF, u), _scale0 * k)
	, 0.0, 1.0, DUR_HOP)
	tw.tween_callback(_finish)

func _finish() -> void:
	if not is_instance_valid(mover):
		queue_free()
		return
	# 落地：归位、跳到前方格子
	mover.scale = _scale0
	mover.pos = cell
	_fx_center = mover.position + Vector2(30, 30) * _scale0
	# 结果为空 = 不进入融合状态（同时把上一次融合的字面/颜色还原）
	var entered: bool = not to_text.is_empty()
	if entered:
		mover.enter_fusion_state(to_text)
	else:
		mover.leave_fusion_state()
	# 落地变成目标字：瞬间恢复背景遮挡底下被融合物件（不淡入——半透明时会透出底下字）
	mover.restore_bg_after_fusion(self)
	# 黄闪：原版 α0.3，0.35→0.5s 淡出
	_flash = 0.3
	var tf := create_tween()
	tf.tween_property(self, '_flash', 0.0, DUR_FLASH)
	if entered:
		# 金边：延迟 0.05s 后 60→120 扩散，α0.3→0
		var tr := create_tween()
		tr.tween_interval(RING_DELAY)
		tr.tween_callback(func(): _ring = 0.0)
		tr.tween_property(self, '_ring', 1.0, DUR_RING)
		tr.tween_callback(queue_free)
	else:
		tf.tween_callback(queue_free)
	# 广播 on_fusion（主动字与被融合的字都会收到）
	for node: Item in GameData.interpreter.on_fusion_item_list.duplicate():
		if is_instance_valid(node):
			node.execute('on_fusion')

func _exit_tree() -> void:
	# 只有没进入融合状态（to_text 为空、动画白播一场）才瞬间恢复背景兜底；
	# 进入融合状态的背景由 item 退出融合状态时淡入——此处若恢复会同格挡字。
	if is_instance_valid(mover) and not mover._fusion_active:
		mover.restore_bg_after_fusion(self)

## 掐掉同一物件上一段还没播完的融合特效：tween 绑在节点上，queue_free 即停。
func _kill_prev_fusion_fx() -> void:
	for sib in GameData.base_map.get_children():
		if sib == self:
			continue
		var sc: Script = sib.get_script()
		if sc != null and sc.resource_path == 'res://component/animation/script/fusion.gd':
			if sib.mover == mover:
				sib.queue_free()

## 关键帧线性插值
func _sample(times: Array, values: Array, t: float) -> float:
	if t <= times[0]:
		return float(values[0])
	for i in range(1, times.size()):
		if t <= times[i]:
			var span := float(times[i]) - float(times[i - 1])
			var k := (t - float(times[i - 1])) / span if span > 0.0 else 1.0
			return lerpf(float(values[i - 1]), float(values[i]), k)
	return float(values[values.size() - 1])

## 以视觉中心为锚设 scale 并反向补偿 position——不打弯的关键
func _set_scale_at_center(item: Item, center: Vector2, s: Vector2) -> void:
	item.scale = s
	item.position = center - Vector2(30, 30) * s

func _draw() -> void:
	if is_instance_valid(mover) and _flash > 0.0:
		var s := Vector2(60, 60) * _scale0
		draw_rect(Rect2(_fx_center - s / 2.0, s), Color(1, 1, 0, _flash))
	# 金边：60→120，边框 6→12px，α0.3→0（对齐原版 shader）
	if is_instance_valid(mover) and _ring >= 0.0 and _ring < 1.0:
		var grow := 60.0 + 60.0 * _ring
		var rect := Rect2(_fx_center - Vector2(grow, grow) * 0.5, Vector2(grow, grow))
		draw_rect(rect, Color(1, 1, 0, 0.3 * (1.0 - _ring)), false, 6.0 + 6.0 * _ring)
