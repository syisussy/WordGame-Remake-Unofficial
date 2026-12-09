extends Node2D

var from_target: Item = null

var to_text: Array[String] = ['', '']

## 拆字产物 tags：继承源物件 + 固定标记 'new_unpack'（'$' 引用旧物件不加）
func _product_tags() -> PackedStringArray:
	var tg := PackedStringArray(from_target.tags)
	if not 'new_unpack' in tg:
		tg.append('new_unpack')
	return tg

func start(d: GameData.direction):
	z_index = 4002
	if to_text.get(1).left(1) != '$':
		block2 = GameData.item_object.instantiate()
		GameData.base_map.Items.add_child(block2)
		block2.system = GameData.base_map
		block2.init_item_data(
			to_text.get(1),
			from_target.pos,
			from_target.text_color,
			from_target.rect_opacity,
			from_target.opacity,
			from_target.can_push,
			from_target.can_delete,
			from_target.can_split,
			from_target.allow_push_ability,
			from_target.allow_delete_ability,
			from_target.allow_split_ability,
			'',
			'',
			from_target.layer,
			_product_tags(),
			from_target.tilt_effect,
			from_target.animation,
			from_target.level,
			from_target.show_direction_marker,
			from_target.footsteps
		)
		block2.compile(block2.command_list)
	else:
		block2 = GameData.base_map.Items.find_child(to_text.get(1).right(-1), true, false)
		block2.pos = from_target.pos
	if to_text.get(0).left(1) != '$':
		block1 = GameData.item_object.instantiate()
		GameData.base_map.Items.add_child(block1)
		block1.system = GameData.base_map
		block1.init_item_data(
			to_text.get(0),
			from_target.pos,
			from_target.text_color,
			from_target.rect_opacity,
			from_target.opacity,
			from_target.can_push,
			from_target.can_delete,
			from_target.can_split,
			from_target.allow_push_ability,
			from_target.allow_delete_ability,
			from_target.allow_split_ability,
			'',
			'',
			from_target.layer,
			_product_tags(),
			from_target.tilt_effect,
			from_target.animation,
			from_target.level,
			from_target.show_direction_marker,
			from_target.footsteps
		)
		block1.compile(block1.command_list)
	else:
		block1 = GameData.base_map.Items.find_child(to_text.get(0).right(-1), true, false)
		block1.pos = from_target.pos
	# 源物件去向：无名（动态生成产物）→ 移出视野后释放；有名 → 停在 (-10,-10) 保留待 '$' 引用
	if from_target.is_anonymous():
		from_target.pos = Vector2i(-10, -10)   # 先移出视野再释放（queue_free 帧末才生效）
		from_target.queue_free()
	else:
		from_target.pos = Vector2i(-10, -10)
	block_opacity = 0.5
	var offset = GameData.base_map.get_direction_vec2i(d)
	var block_w = GameData.base_map.block_w

	# 拆分方向决定（对齐原版 get_direction_been_squeezed_when_overlap 的简化版）：
	# 后半字默认往玩家面向（d）退一格；对面格子被挡住（占用者挤不开）就
	# 往反方向拆——前半字退、后半字留在原格。反向路上连玩家也一并挤开
	# （原版 squeeze player 分支的同款行为）
	var split_dir: GameData.direction = d
	var mover: Item = block2      # 退格的那一半
	var stayer: Item = block1     # 留原格做跳动画的那一半
	var dest: Vector2i = block2.pos + offset
	var occ: Item = GameData.base_map.get_item(dest)
	if occ != null and occ != block1 and occ != block2 and occ != from_target:
		# 前面有东西就直接反方向拆——不看它能不能推，也不尝试挤它
		split_dir = _opposite_direction(d)
		mover = block1
		stayer = block2
		var back: Vector2i = mover.pos + GameData.base_map.get_direction_vec2i(split_dir)
		var back_occ: Item = GameData.base_map.get_item(back)
		if back_occ != null and back_occ != block1 and back_occ != block2 and back_occ != from_target:
			# 让位：先沿反方向继续退；被堵了再往侧面找空位（玩家可挤判定在 is_squeezable）
			back_occ.squeeze_out_of_way(split_dir)
		# 反向也挤不开的极端夹缝（两侧都是不可推墙）才会在退格上重叠，
		# 原版此时整个拆字作废；本实现已过回退点（源物件即将退场），照拆

	var vec: Vector2i = GameData.base_map.get_direction_vec2i(split_dir)
	var c = mover.position
	mover.pos += vec
	mover.position = c

	var _tween = create_tween()
	_tween.parallel().tween_property(mover, "position", mover.position+Vector2(vec)*block_w, 0.5) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	_tween.parallel().tween_property(stayer, "position", stayer.position+Vector2(0, -30), 0.2) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property(stayer, "position", stayer.position, 0.8) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE).set_delay(0.2)
	_tween.parallel().tween_property(self, "block_opacity", 0.0, 1.0) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)


## 方向取反：up↔down、left↔right
func _opposite_direction(d: GameData.direction) -> GameData.direction:
	match d:
		GameData.direction.up:
			return GameData.direction.down
		GameData.direction.down:
			return GameData.direction.up
		GameData.direction.left:
			return GameData.direction.right
		_:
			return GameData.direction.left

var block1: Item
var block2: Item

var block_opacity := 0.0:
	set(v):
		block_opacity = v
		queue_redraw()   # tween 直改属性不触发重绘，必须 setter 里补

func _draw() -> void:
	if block1 and block2:
		draw_rect(Rect2(block1.position, Vector2(60, 60)), Color(1.0, 1.0, 0.0, block_opacity))
		draw_rect(Rect2(block2.position, Vector2(60, 60)), Color(1.0, 1.0, 0.0, block_opacity))
