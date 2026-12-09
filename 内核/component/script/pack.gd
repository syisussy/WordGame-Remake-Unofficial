extends Node2D

## 合字动画：对齐原版 merge_front/next/new_event_animation 三层演出。
## 【接口约定】from_target[0]=front（被推主动字，冲撞+压扁+淡出），
##            from_target[1]=next （被撞字，小幅挤压+淡出），
##            to_text=合成字面（'$名字'=复用已有物件），d=推击方向。
##            合字结果落在 next 原位（原版 new_event.transport_to(front+dir)）。
##
## 【核心难点·不打弯】Item 原点在格子左上角 (0,0)，字面视觉中心在局部 (30,30)。
## 直接 tween scale 会以左上角为基准缩放，字中心漂移打弯。原版 WordSprite
## position=(30,30)+centered 天然以中心缩放，所以不打弯。
## 解法：视觉中心 = position + (30,30)*scale。每帧同步算 scale 与
## position = 中心轨迹 - (30,30)*scale，中心严格沿原版 P(t) 走。
##
## 【新物件】原版没有"淡入新字"——新 Event 是瞬间 type() 出来的，
## 动画末尾才生成（只有特效层黄闪），所以这里 block1 在 tween 收尾瞬间创建。

var from_target: Array[Item] = [null, null]
var to_text: String = ''
var block1: Item = null                 # 新合字（末尾瞬间生成）

var _front: Item
var _next: Item
var _axis: Vector2 = Vector2.RIGHT      # 运动方向单位向量
var _horizontal: bool = false           # 运动是否水平（决定 scale 两轴谁是压扁）
var _front_base: Vector2                # front 格子左上角世界基准
var _next_base: Vector2

# ---- 原版关键帧（沿运动轴参数化，四方向通用；times 单位=秒）----
const FT  := [0.0, 0.4, 0.5, 0.53, 0.54, 0.96]
const FOFF := [0.0, -3.0, 0.0, 24.0, 30.0, 45.0]   # 沿轴中心偏移
const FSQ  := [1.0, 1.1, 1.0, 0.5, 0.4, 0.5]        # 沿轴 scale（压扁）
const FST  := [1.0, 0.85, 1.0, 1.3, 1.35, 1.0]      # 垂直轴 scale（拉伸）
const NT  := [0.0, 0.53, 0.55, 0.57, 1.0]
const NOFF := [0.0, 0.0, 8.0, 12.0, 15.0]
const NSQ  := [1.0, 1.0, 0.75, 0.6, 0.5]
const NST  := [1.0, 1.0, 1.15, 1.15, 1.0]
const FFLASH_T := [0.0, 0.05, 0.4, 0.9, 0.99, 1.0]
const FFLASH_A := [0.0, 0.0, 0.125, 0.502, 0.502, 0.0]
const NFLASH_A := [0.0, 0.0, 0.06, 0.25, 0.25, 0.0]

var _flash_front := 0.0
var _flash_next := 0.0
var _flash_new := 0.0:
	set(v):
		_flash_new = v
		queue_redraw()   # tween 直改属性不触发重绘

func start(d: GameData.direction) -> void:
	z_index = 4002
	_front = from_target[0]
	_next = from_target[1]
	if _front == null or _next == null:
		push_warning('pack: from_target[0/1] 未填（front/next 两源字）')
		return

	# ---- 先复位两目标物件 + 掐掉未播完的拆字动画 ----
	# 拆字(unpack)动画期间半字被 tween 到中间位/缩放，玩家若立刻合字，
	# 不复位就从错位状态起算、且残留 tween 会覆盖本动画 → 先归位再掐残留
	_kill_unpack_fx()
	_reset_item(_front)
	_reset_item(_next)

	_axis = Vector2(GameData.base_map.get_direction_vec2i(d))
	_horizontal = _axis.x != 0.0
	_front_base = _front.position
	_next_base = _next.position

	Sound.play('pack/pack')   # 原版 zip_1.wav

	# ---- front：冲撞 + squash（全程不透明，1.0s）----
	var tf := create_tween()
	tf.tween_method(func(u: float):
		var off := _sample(FT, FOFF, u)
		var sq := _sample(FT, FSQ, u)
		var st := _sample(FT, FST, u)
		var s := Vector2(sq, st) if _horizontal else Vector2(st, sq)
		var center := _front_base + Vector2(30, 30) + _axis * off
		_set_scale_at_center(_front, center, s)
		# 原版 ..:modulate 是 update=1（DISCRETE）：全程 alpha=1，t=1s 瞬间跳 0，
		# 不是渐变淡出。这里不能在每帧写 opacity=1-u。
		_flash_front = _sample(FFLASH_T, FFLASH_A, u * FFLASH_T.back())
		queue_redraw()
	, 0.0, 1.0, 1.0)

	# ---- next：小幅挤压（全程不透明，1.0s）----
	var tn := create_tween()
	tn.tween_method(func(u: float):
		var off := _sample(NT, NOFF, u)
		var sq := _sample(NT, NSQ, u)
		var st := _sample(NT, NST, u)
		var s := Vector2(sq, st) if _horizontal else Vector2(st, sq)
		var center := _next_base + Vector2(30, 30) + _axis * off
		_set_scale_at_center(_next, center, s)
		_flash_next = _sample(FFLASH_T, NFLASH_A, u * FFLASH_T.back())
		queue_redraw()
	, 0.0, 1.0, 1.0)

	# ---- 收尾（1.0s）：材料字一到极值就换上新字 + 两源字复位离场 ----
	# 1.5s 是原版"特效层"(黄闪/粒子)的长度，不是新字出现时刻——
	# 原版新 Event 在 been_merge 里 type() 瞬间创建，两源字动画一停就该出字，
	# 拖到 1.5s 会让两个字在极值多杵 0.5s。
	# 不碰 opacity：物件"消失"靠 pos 移到 -10,-10，透明度是物件的固有属性，
	# 动画一旦写过就必须还原（0.5 的字会被写成 0 或 1），纯粹自找麻烦。
	var tclr := create_tween()
	tclr.tween_callback(func():
		_spawn_merged()                    # 先生成（要读 _next.pos 原值）
		for it in [_front, _next]:
			if is_instance_valid(it):
				it.scale = Vector2.ONE
				# 源物件去向：无名（动态生成产物）→ 移出视野后释放；
				# 有名 → 停在 (-10,-10) 保留待 '$' 引用
				if it.is_anonymous():
					it.pos = Vector2i(-10, -10)   # 先移出视野再释放（queue_free 帧末才生效）
					it.queue_free()
				else:
					it.pos = Vector2i(-10, -10)
		_flash_front = 0.0
		_flash_next = 0.0
		queue_redraw()
	).set_delay(1.0)

## 物件归位：只复位动画会动的两个量——scale（squash 过）与 pos（position 轨迹）。
## opacity 不碰：它是物件固有属性，本来是 0.5 就保持 0.5。
func _reset_item(it: Item) -> void:
	it.scale = Vector2.ONE
	it.pos = it.pos

## 掐掉还没播完的拆字特效节点——tween 绑在它身上，queue_free 即停，
## 否则残留 tween 下一帧覆盖复位值。unpack.gd 的末尾回调 block2.pos+=offset
## 本就落在离场前，这里 kill 不影响（合字后两源字都去 -10,-10）。
func _kill_unpack_fx() -> void:
	for sib in GameData.base_map.get_children():
		var sc: Script = sib.get_script()
		if sc != null and sc.resource_path == 'res://component/script/unpack.gd':
			sib.queue_free()

## 合字产物 tags：继承源物件 + 固定标记 'new_pack'（'$' 引用旧物件不加）
func _product_tags() -> PackedStringArray:
	var tg := PackedStringArray(_front.tags)
	if not 'new_pack' in tg:
		tg.append('new_pack')
	return tg

## 动画末尾瞬间生成合字（无淡入，只有短促黄闪）——对齐原版 type() 瞬间出字
func _spawn_merged() -> void:
	if to_text.left(1) != '$':
		block1 = GameData.item_object.instantiate()
		GameData.base_map.Items.add_child(block1)
		block1.system = GameData.base_map
		block1.init_item_data(
			to_text,
			_next.pos,
			_front.text_color, _front.rect_opacity, 1.0,   # 新字是 type() 出来的全新物件，用默认不透明
			_front.can_push, _front.can_delete, _front.can_split,
			_front.allow_push_ability, _front.allow_delete_ability, _front.allow_split_ability,
			'', '', _front.layer, _product_tags(), _front.tilt_effect, _front.animation,
			_front.level, _front.show_direction_marker, _front.footsteps
		)
		block1.compile(block1.command_list)
	else:
		block1 = GameData.base_map.Items.find_child(to_text.right(-1), true, false)
		block1.pos = _next.pos
	_flash_new = 0.45
	var tf := create_tween()
	tf.tween_property(self, '_flash_new', 0.0, 0.25).set_ease(Tween.EASE_OUT)
	var a = GameData.animation_object['pack_particle'].instantiate()
	a.position = Vector2(block1.pos * 60) + Vector2(30, 30)
	GameData.base_map.add_child(a)
	queue_free()

## 关键帧线性插值（原版 bezier 手柄基本为 0，线性足够接近；t 为实际秒）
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
	var yellow := Color(1, 1, 0)
	# 黄块中心对齐字的视觉中心、尺寸随 scale（原版白块挂在 WordSprite 下跟着挤压）
	if _front and _flash_front > 0.0:
		var sf := Vector2(60, 60) * _front.scale
		draw_rect(Rect2(_front.position + Vector2(30, 30) * _front.scale - sf / 2.0, sf), Color(yellow.r, yellow.g, yellow.b, _flash_front))
	if _next and _flash_next > 0.0:
		var sn := Vector2(60, 60) * _next.scale
		draw_rect(Rect2(_next.position + Vector2(30, 30) * _next.scale - sn / 2.0, sn), Color(yellow.r, yellow.g, yellow.b, _flash_next))
	if block1 and _flash_new > 0.0:
		draw_rect(Rect2(block1.position, Vector2(60, 60)), Color(yellow.r, yellow.g, yellow.b, _flash_new))
