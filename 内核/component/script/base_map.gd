class_name BaseMap
extends Node2D

@export
var size:Vector2i = Vector2i(31, 17):
	set(val):
		size = Vector2i(max(31, val.x), max(17, val.y))
# 地图大小，x轴不能小于31，y轴不能小于17

const block_w = 60

@onready
var camera:Camera2D = $Camera2D

## 摄像机按轴跟随玩家；关闭的轴保留当前位置，也不受地图边界约束。
var camera_follow_player_x: bool = true
var camera_follow_player_y: bool = true

func _process(_delta: float) -> void:
	if not camera_follow_player_x and not camera_follow_player_y:
		return
	var player = Items.get_node_or_null('player')
	if player == null:
		return
	var target := camera.position
	if camera_follow_player_x:
		target.x = player.position.x + 30
	if camera_follow_player_y:
		target.y = player.position.y + 30
	camera.position = _clamp_camera_to_map(target, camera_follow_player_x, camera_follow_player_y)

## 把一个期望摄像机中心点 clamp 到"视野所有格都在地图内"的位置。
## 地图比视野还小时直接锁地图正中（最小图 31x17 恰好等于视口）
func _clamp_camera_to_map(p: Vector2, clamp_x: bool = true, clamp_y: bool = true) -> Vector2:
	if camera == null:
		return p
	var view: Vector2 = get_viewport_rect().size / camera.zoom
	var world: Vector2 = Vector2(size + Vector2i.ONE) * block_w
	var out := p
	if clamp_x:
		if world.x <= view.x:
			out.x = world.x * 0.5
		else:
			out.x = clampf(p.x, view.x * 0.5, world.x - view.x * 0.5)
	if clamp_y:
		if world.y <= view.y:
			out.y = world.y * 0.5
		else:
			out.y = clampf(p.y, view.y * 0.5, world.y - view.y * 0.5)
	return out

## 摄像机指令（camera_move/camera_zoom）的落点：跟随开启时落点同样
## 吃出图约束，关闭时自由。time > 0 走补间
var _camera_tween: Tween = null

func camera_move_to(target: Vector2, time: float = 0.0) -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	if time > 0.0:
		_camera_tween = create_tween()
		_camera_tween.tween_property(camera, 'position', target, time) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	else:
		camera.position = target

func camera_zoom_to(z: float, time: float = 0.0) -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	var target := Vector2(z, z)
	if time > 0.0:
		_camera_tween = create_tween()
		_camera_tween.tween_property(camera, 'zoom', target, time) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	else:
		camera.zoom = target

var plot_material: Dictionary[Vector2i, String] = {}

const plot_type: Dictionary[String, String] = {
	'none': 'step/stone_stair2/',
	'碎纸堆': 'step/abstract/',
	'地毯': 'step/carpet/',
	'回声洞': 'step/cave/',
	'泥土': 'step/dirt/',
	'铁板': 'step/dragon_back/',
	'花园草地': 'step/garden/',
	'湿地': 'step/goose/',
	'河水': 'step/goose_swim/',
	'草地': 'step/grass/',
	'苔石': 'step/marble/',
	'石砖': 'step/pavement1/',
	'沉闷石砖': 'step/pavement2/',
	'湿沙子': 'step/riverside/',
	'沙砾': 'step/ruin1/',
	'沙子': 'step/ruin1/',
	'雪地': 'step/snow_little/',
	'深雪地': 'step/snow_thick/',
	'粗糙岩石': 'step/stone_stair1/',
	'岩石': 'step/stone_stair2/',
	'清脆岩石': 'step/walk_stone/',
	'木头': 'step/wood/',

	'碎紙堆': 'step/abstract/',
	'回聲洞': 'step/cave/',
	'鐵板': 'step/dragon_back/',
	'花園草地': 'step/garden/',
	'濕地': 'step/goose/',
	'石磚': 'step/pavement1/',
	'沉悶石磚': 'step/pavement2/',
	'濕沙子': 'step/riverside/',
	'沙礫': 'step/ruin1/',
	'木頭': 'step/wood/'
}

func init_plot(rags:Dictionary[String, String]):
	var vec = Vector2i.ZERO
	var end = size + Vector2i.ONE
	
	var rect_list: Dictionary[Rect2i, String] = {}
	
	for dict: String in rags:
		var r = dict.split(':')
		if r.size() < 2:
			printerr('圈定地块范围至少需要两个坐标')
			continue
		var vec1 = r[0].split(',')
		var vec2 = r[1].split(',')
		vec1 = Vector2i(int(vec1[0].strip_edges()), int(vec1[1].strip_edges()))
		vec2 = Vector2i(int(vec2[0].strip_edges()), int(vec2[1].strip_edges()))
		var rect2i = Rect2i(vec1, vec2-vec1+Vector2i.ONE)
		rect_list[rect2i] = rags[dict]
	while vec != end:
		plot_material[vec] = 'none'
		for dict in rect_list:
			var rect2i = dict
			var id = rect_list[dict]
			if rect2i.has_point(vec):
				if plot_type.has(id):
					plot_material[vec] = id
					break
		if vec.x == end.x:
			vec.y += 1
			vec.x = 0
		else:
			vec.x += 1


func get_camera_area() -> Rect2i:
	if not camera:
		printerr('err: 摄像机不存在')
		return Rect2i()

	var zoom: Vector2 = camera.zoom
	if zoom.x == 0.0 or zoom.y == 0.0:
		printerr('err: 摄像机 zoom 非法')
		return Rect2i()

	# 可见世界范围 = 视口尺寸 / zoom，zoom 越大看到的世界越小
	var half_world: Vector2 = get_viewport_rect().size / zoom * 0.5

	# 用屏幕中心对应的世界坐标，自动吃掉 offset / drag / limit / 平滑
	var center: Vector2 = camera.get_screen_center_position()

	var top_left: Vector2 = center - half_world
	var bottom_right: Vector2 = center + half_world

	# 向外取整：左上 floor，右下 ceil，保证边缘格子不会被裁掉
	var p_min := Vector2i(floori(top_left.x), floori(top_left.y))
	var p_max := Vector2i(ceili(bottom_right.x), ceili(bottom_right.y))

	return Rect2i(p_min, p_max - p_min)



# 返回包括在摄像机显示范围内的格子
func get_camera_area_cells() -> Rect2i:
	var px := get_camera_area()
	if px.size == Vector2i.ZERO:
		return px
	var b := float(block_w)   # 或 tile_set.tile_size.x
	var p_min := Vector2i(floori(px.position.x / b), floori(px.position.y / b))
	var p_max := Vector2i(ceili(px.end.x / b), ceili(px.end.y / b))
	return Rect2i(p_min, p_max - p_min)


@export
var plot_table:Dictionary[String, String] = {}
# 地块材质表

@export_multiline()
var unpack_table:String = ""
# 解字规则表

@export_multiline()
var pack_table:String = ""
# 拼字规则表

@export_multiline()
var effective_arrange_table:String = ""
# 有效排列表（成句规则），JSON 数组字符串，每个元素是一条规则：
# {
#   'text': String,         # 要匹配的字面，* 匹配任意一格，＿ 匹配空位，& 表示换行
#   'call': Item 或 String, # 成句时要触发的物件（对象引用或物件名），缺省时只播放动画
#   'level': int,           # 成句演出等级 -5 ~ 5：决定成句动画音效（-5 wrong / -4~-1 egg_4~egg_1 /
#                           #   0 progress_1 / 1~4 progress_2~5 / 5 complete），5 级额外全屏闪白
#   'blacklist': String,    # * 不会匹配这些字；＿ 表示空位；纯字面量匹配不受影响
#   'storedata': Array,     # [pos变量名, text变量名]，触发时把句子起点格坐标与整个匹配文本写入 GameData.vars
#   'animation': bool       # 是否需要成句动画；false 时不调整 wait，直接激活物件
# }
# 成句状态在屏幕字符表上按“向右 / 向下”两个方向检测；任一方向完整匹配即成立

@export_multiline()
var items_init_table:String = ""

@export
var player_init_data:Dictionary[String, Variant] = {
	'pos': Vector2i(0, 0),
	'text': '我',
	'text_color': '#FFFFFFFF',
	'backrect_opacity': 1.0,
	'opacity': 1.0,
	'can_push': false,
	'can_delete': false,
	'can_split': false,
	'allow_push_ability': true,
	'allow_delete_ability': true,
	'allow_split_ability': true,
	'command_list': "",
	'fusion_table': "",
	'layer': "mid",
	'tags': [],
	'tilt_effect': false,
	'animation': true,
	'level': 0,
	'show_direction_marker': true,
	'footsteps': true
}
# 地图开始时玩家的信息

@export
var wait: bool = false

# 单进程模式的进入开关，如果非null则表示单进程模式
var single_process_item: Item = null

@export
var pause_player: bool = false

# 成句动画专用层：置于最高层，避免被物件字面盖住；跟随相机保证世界坐标一致
var _arrange_layer: CanvasLayer

func _ready() -> void:
	_arrange_layer = CanvasLayer.new()
	_arrange_layer.layer = 48
	_arrange_layer.follow_viewport_enabled = true
	add_child(_arrange_layer)
	GameData.tick_event.connect(_on_arrange_tick)
	# 打字机：屏幕空间对话框层（不跟随视口）
	var typewriter := TypeWriter.new()
	add_child(typewriter)
	GameData.typewriter = typewriter

# 开始时建立游戏规则
# run_on_start = false 用于存档恢复：物件照常编译（事件响应都在），
# 但不重跑 on_start——开场剧情只在首次进入地图时播
func reload(run_on_start: bool = true) -> void:
	# 初始化游戏场景
	size = Vector2i(max(size.x, 31), max(size.y, 17))
	reset_background_color(GameData.background_color)
	_reset_arrange()
	for child in Items.get_children():
		Items.remove_child(child)
		child.queue_free()
	init_item(items_init_table)
	init_split_rules(unpack_table)   # 解字规则表
	init_pack_rules(pack_table)      # 拼字规则表（自解析格式）
	init_player(player_init_data)
	# 首帧以地图中心为基准，跟随轴吸到玩家，非跟随轴保持地图中心。
	var initial_camera := Vector2(size + Vector2i.ONE) * block_w * 0.5
	var initial_player = Items.get_node_or_null('player')
	if initial_player != null:
		if camera_follow_player_x:
			initial_camera.x = initial_player.position.x + 30
		if camera_follow_player_y:
			initial_camera.y = initial_player.position.y + 30
	camera.position = _clamp_camera_to_map(
		initial_camera, camera_follow_player_x, camera_follow_player_y)
	init_plot(plot_table)
	GameData.base_map = self
	GameData.interpreter = $Items

	for child in Items.get_children():
		child.compile(child.command_list)
		if child.commands_data['on_init_pos'] != -1 and run_on_start: # 新加的 init 事件段，抢在最早的时候执行，第一帧开始前完成
			child.execute('on_init')
	GameData.interpreter._tick(GameData._tick_)
	GameData.interpreter._init_mode = false

	for child in Items.get_children():
		if run_on_start:
			child.execute('on_start')

	# 物件全部建立后再编译成句规则，规则里的物件名才能解析
	compile_arrange(effective_arrange_table)

func reset_background_color(color:Color):
	RenderingServer.set_default_clear_color(color)
	for node in Items.get_children():
		node.queue_redraw()

func compile_pack(table:String):
	pass

func compile_unpack(table:String):
	pass

# 成句规则运行时状态，与编译后的规则一一对应
var _arrange_states:Array = []

## 编译成句规则表：table 为 JSON 数组字符串，逐项注册
func compile_arrange(table:String):
	clear_arrange()
	if table.strip_edges().is_empty():
		return
	var json = JSON.new()
	if json.parse(table) != OK or not json.data is Array:
		printerr('error: 成句规则表不是合法的 JSON 数组')
		return
	for rule in json.data:
		add_arrange(rule)

## 往成句规则表里塞一个项目（运行期直接注册，无需整表编译）
func add_arrange(rule) -> bool:
	if not rule is Dictionary:
		printerr('error: 成句规则不是字典')
		return false
	var text = rule.get('text', '')
	if not text is String or text.is_empty():
		printerr('error: 成句规则的 text 为空或不是字符串')
		return false
	# call 缺省：静默跳过激活，触发时只有动画
	# call 给了但解析失败：报错提示，规则保留，同样只播放动画
	var target = rule.get('call', null)
	if target is String:
		var found = Items.find_child(target, false, false)
		if found is Item:
			target = found
		else:
			printerr('error: 成句规则找不到名为 {0} 的物件，本规则只播放动画'.format([target]))
			target = null
	elif target != null and not target is Item:
		printerr('error: 成句规则的 call 类型非法，本规则只播放动画')
		target = null
	_arrange_states.append({
		'rule': {
			'text': text,
			'call': target,
			'level': int(rule.get('level', 0)),
			'blacklist': str(rule.get('blacklist', '')),
			'storedata': rule.get('storedata', []),
			'animation': bool(rule.get('animation', true)),
		},
		'active': false,    # 是否为当前活跃成句（阻断其他成句）
		'confirmed': false, # 动画成句是否已被玩家确认
		'match': {},        # 成立时的匹配信息
		'anim': null,       # 成句动画节点
	})
	return true

## 把成句规则表清空并往里面塞一个项目
func set_arrange(rule) -> bool:
	clear_arrange()
	return add_arrange(rule)

## 根据字面清除规则表里全部字面相同的项目
func remove_arrange_by_text(text:String):
	for i in range(_arrange_states.size() - 1, -1, -1):
		var state:Dictionary = _arrange_states[i]
		if state['rule']['text'] == text:
			if is_instance_valid(state['anim']):
				state['anim'].queue_free()
			_arrange_states.remove_at(i)
	# 手动动画仍在等待确认时保持 wait
	wait = is_instance_valid(_manual_anim)

## 清空所有成句声明
func clear_arrange():
	for state:Dictionary in _arrange_states:
		if is_instance_valid(state['anim']):
			state['anim'].queue_free()
	_arrange_states.clear()
	wait = is_instance_valid(_manual_anim)

## 清空所有成句状态（重载地图时调用）
func _reset_arrange():
	clear_arrange()
	if is_instance_valid(_manual_anim):
		_manual_anim.queue_free()
	_manual_anim = null
	wait = false

## 在字符表中查找一条规则的成句位置
## 成功返回 {'pos': 起点格坐标, 'dir': 方向, 'text': 实际匹配文本}，失败返回 {}
func _match_arrange(rule:Dictionary, char_table:Dictionary) -> Dictionary:
	var text:String = rule['text']
	var blacklist:String = rule['blacklist']
	for start in char_table:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var matched := true
			var actual := ''
			var cursor := Vector2i.ZERO
			var line_start := Vector2i.ZERO
			# 横向规则换行后向下走；纵向规则换行后向右走
			var next_line := Vector2i(d.y, d.x)
			for want in text:
				if want == '&' or want == '\n':
					# 与物件字面一致：& 表示换行，并回到下一行的开头
					line_start += next_line
					cursor = line_start
					actual += '&'
					continue
				var got:String = char_table.get(start + cursor, '')
				if want == '＿':
					# ＿ 只匹配空位，字面量匹配不受黑名单影响
					if not got.is_empty():
						matched = false
						break
					actual += '＿'
				elif want == '*':
					if got.is_empty():
						# 空位按 ＿ 检查黑名单；未禁用时保留占位符，避免位置错位
						if blacklist.contains('＿'):
							matched = false
							break
						actual += '＿'
					else:
						if blacklist.contains(got):
							matched = false
							break
						actual += got
				else:
					if got.is_empty() or want != got:
						matched = false
						break
					actual += got
				cursor += d
			if matched:
				return {'pos': start, 'dir': d, 'text': actual}
	return {}

func _on_arrange_tick(_tick_count:int):
	# 每tick检测单进程运作的合法性
	if single_process_item:
		if not GameData.interpreter.include_schedule(single_process_item):
			single_process_item = null

	# 成句检测的部分
	if _arrange_states.is_empty():
		return
	var char_table:Dictionary = get_screen_char_tabel()
	# 先更新活跃成句：句子被破坏就释放
	for state:Dictionary in _arrange_states:
		if state['active'] and _match_arrange(state['rule'], char_table).is_empty():
			_release_arrange(state)
	# active 只用于「有动画成句」互斥：演出/等确认期间挡住别的有动画成句。
	# 无动画成句触发时不进 active（见 _trigger_arrange），所以既不会被挡，
	# 也能在句子成立的每一 tick 重复触发，用来做周期循环效果。
	var animated_busy := false
	for state:Dictionary in _arrange_states:
		if state['active'] and state['rule']['animation']:
			animated_busy = true
			break
	for state:Dictionary in _arrange_states:
		if state['active']:
			# 活跃的有动画成句不重复触发
			continue
		var is_anim := bool(state['rule']['animation'])
		if is_anim and animated_busy:
			continue
		var m:Dictionary = _match_arrange(state['rule'], char_table)
		if m.is_empty():
			continue
		_trigger_arrange(state, m)
		if is_anim:
			# 同一 tick 只让一条有动画成句起步，避免同时演出/抢 wait；
			# 无动画成句继续往下扫，保持每 tick 一次
			animated_busy = true

## 触发一条成句
func _trigger_arrange(state:Dictionary, m:Dictionary):
	state['match'] = m
	if state['rule']['animation']:
		# 有动画：进入 active 互斥、打开 wait，等玩家确认后才激活物件
		state['active'] = true
		state['confirmed'] = false
		wait = true
		state['anim'] = play_arrange_animation(m['text'], m['pos'], m['dir'] == Vector2i(0, 1), state['rule']['level'])
	else:
		# 无动画：不能进 active，否则下一 tick 会被自己的 active 挡住；
		# 也不调整 wait，直接激活物件，句子仍成立就每 tick 再触发一次
		state['active'] = false
		state['confirmed'] = true
		_activate_arrange(state)


const level_sound: Array[String] = [
	"progress/MEL_Iegal_wrong",
	"progress/MEL_Iegal_egg_4",
	"progress/MEL_Iegal_egg_3",
	"progress/MEL_Iegal_egg_2",
	"progress/MEL_Iegal_egg_1",
	"progress/progress_1",
	"progress/progress_2",
	"progress/progress_3",
	"progress/progress_4",
	"progress/progress_5",
	"progress/complete"
]

var save_music_val: float = 1.0

## 播放成句动画（独立函数，成句规则与 arrange_animation 指令共用）
## down=false 向右，true 向下；level 为 -5~5 的演出等级，等级5时全屏闪白
func play_arrange_animation(text:String, pos:Vector2i, down:bool, level:int = 0) -> Node2D:
	if level >= -5 and level <= 5:
		save_music_val = Music.volume
		Music._fade_linear(0.2, 0.2)
		Sound.play(level_sound[level+5])
		if level == 5 or (level < 0 and level > -5):
			var mask = Ui.add_mask('play_arrange', Color(1.0, 1.0, 1.0, 0.0))
			var _tween = create_tween()
			_tween.tween_property(mask, "color:a", 0.75, 0.2)
			_tween.tween_property(mask, "color:a", 0.0, 0.4)
			_tween.tween_callback(func (): Ui.sub_mask('play_arrange'))
	var anim = GameData.eff_arrange.new()
	if down:
		# 纵向匹配会把规则的各行转成各列，动画文本也要做同样的转置
		var source_lines := text.split('&')
		var max_length := 0
		for source_line in source_lines:
			max_length = maxi(max_length, source_line.length())
		var display_lines := PackedStringArray()
		for row in range(max_length):
			var display_line := ''
			for source_line in source_lines:
				display_line += source_line[row] if row < source_line.length() else '＿'
			display_lines.append(display_line)
		anim.text = '&'.join(display_lines)
		anim.vertical = true
	else:
		anim.text = text
	anim.position = Vector2(pos) * block_w
	_arrange_layer.add_child(anim)
	anim.play()
	return anim

# arrange_animation 指令播放的手动动画（无匹配规则，仅演出 + 玩家确认）
var _manual_anim: Node2D = null

## 由 arrange_animation 指令调用：只播放成句动画并等待玩家确认，不激活任何物件
func start_manual_arrange_animation(text:String, pos:Vector2i, down:bool, level:int = 0):
	if is_instance_valid(_manual_anim):
		_manual_anim.queue_free()
	_manual_anim = play_arrange_animation(text, pos, down, level)
	wait = true

## 玩家确认当前成句（由 Me 的 tick 循环在 wait 期间调用）
func confirm_arrange():
	for state:Dictionary in _arrange_states:
		if state['active'] and not state['confirmed'] and state['rule']['animation']:
			# 动画必须彻底完成（done 置位）才允许确认，提前按键无效
			if is_instance_valid(state['anim']) and not state['anim'].done:
				return
			state['confirmed'] = true
			wait = false
			if is_instance_valid(state['anim']):
				# 下划线关闭后动画自毁
				state['anim']._underlines()
				state['anim'] = null
			_activate_arrange(state)
			Sound.play("system/typerwriter_return")
			Music._fade_linear(save_music_val, 0.2)
			return
	# 指令播放的手动成句动画：确认后仅关闭动画，不激活物件
	if is_instance_valid(_manual_anim):
		if not _manual_anim.done:
			return
		_manual_anim._underlines()
		_manual_anim = null
		wait = false
		Sound.play("system/typerwriter_return")
		Music._fade_linear(save_music_val, 0.2)

## 激活成句物件：暂存成句信息并执行其 on_call 事件段
func _activate_arrange(state:Dictionary):
	var rule:Dictionary = state['rule']
	var storedata:Array = rule['storedata']
	if storedata.size() >= 1 and storedata[0] is String and not storedata[0].is_empty():
		GameData.vars[storedata[0]] = state['match']['pos']
	if storedata.size() >= 2 and storedata[1] is String and not storedata[1].is_empty():
		GameData.vars[storedata[1]] = state['match']['text']
	var target = rule['call']
	if is_instance_valid(target):
		target.execute('on_call')

## 释放一条活跃成句（句子不再成立时调用）
func _release_arrange(state:Dictionary):
	if is_instance_valid(state['anim']):
		state['anim'].queue_free()
	state['anim'] = null
	state['active'] = false
	state['confirmed'] = false
	state['match'] = {}
	wait = false

func init_item(table:String) -> bool:
	var json = JSON.new()
	var error = json.parse(table)
	if error != OK:
		printerr('error: 物件初始化时解析失败')
		return false
	if not json.data is Array:
		printerr('error: 物件初始化表不是数组类型，无法进行解析')
		return false
	var data:Array = json.data
	for ob:Dictionary in data:
		var item: Item = GameData.item_object.instantiate()
		Items.add_child(item)
		if ob.has('name') and ob['name'] is String:
			item.name = ob['name']
		else:
			printerr('error: 物件声明缺失名称参数或名称类型错误')
			return false
		item.system = self
		var pos = ob.get('pos', [0, 0])
		if not (pos is Array) or len(pos) != 2:
			printerr('error: 声明时发现坐标格式错误')
			return false
		item.init_item_data(
			ob.get('text', ''),
			Vector2i(pos[0], pos[1]),
			ob.get('text_color', "#FFFFFFFF"),
			ob.get('backrect_opacity', 1.0),
			ob.get('opacity', 1.0),
			ob.get('can_push', false),
			ob.get('can_delete', false),
			ob.get('can_split', false),
			ob.get('allow_push_ability', false),
			ob.get('allow_delete_ability', false),
			ob.get('allow_split_ability', false),
			ob.get('command_list', ""),
			ob.get('fusion_table', ""),
			ob.get('layer', "mid"),
			ob.get('tags', []),
			ob.get('tilt_effect', false),
			ob.get('animation', false),
			ob.get('level', 0),
			ob.get('show_direction_marker', false),
			ob.get('footsteps', false)
		)
		if ob.has('shader_ref') and ob['shader_ref'] is String:
			item.set_shader(ob['shader_ref'])
	return true

func init_player(data:Dictionary) -> bool:
	var player = GameData.player_object.instantiate()
	Items.add_child(player)
	player.name = "player"
	player.system = self
	player.init_item_data(
		data.get('text', '我'),
		data.get('pos', Vector2i.ZERO),
		data.get('text_color', '#FFFFFFFF'),
		data.get('backrect_opacity', 1.0),
		data.get('opacity', 1.0),
		data.get('can_push', false),
		data.get('can_delete', false),
		data.get('can_split', false),
		data.get('allow_push_ability', false),
		data.get('allow_delete_ability', false),
		data.get('allow_split_ability', false),
		data.get('command_list', ""),
		data.get('fusion_table', ""),
		data.get('layer', "mid"),
		data.get('tags', []),
		data.get('tilt_effect', false),
		data.get('animation', true),
		data.get('level', 0),
		data.get('show_direction_marker', true),
		data.get('footsteps', true)
	)
	if data.has('shader_ref') and data['shader_ref'] is String:
		player.set_shader(data['shader_ref'])
	return true

@onready
var Items = $Items

## 计算一个物件移动后是否与任何物件碰撞，没有碰撞时返回true
func collision_detection(item:Item, d:GameData.direction):
	var bb := item.collider_rect2

	var offset: Vector2i = get_direction_vec2i(d)
	var offset_bb:Rect2i = Rect2i(bb.position + offset, bb.size)

	# 遍历全部物件做AABB
	for t:Item in Items.get_children():
		# 如果找到自己则跳过
		if t == item:
			continue

		# 找到了重合的碰撞箱则进入精细检测
		var aa := t.collider_rect2
		if aa.intersects(offset_bb):

			for vec in item.collider:
				if get_collider(t, vec + bb.position + offset):
					return false

	return true

## 如果物件前方是边界墙则返回 false
## 判界用整体 AABB 而非锚点：多格物件贴边走时最远列也必须留在图内
## 格子含 0 共 size+1 格（size.x=31 即 0..31 列），锚点合法区间 [0, size]，
## 即 AABB 闭区间末端 a+sz-1 <= size，等价开区间端点 end <= size+1
func border_wall(item:Item, d:GameData.direction) -> bool:
	var off := get_direction_vec2i(d)
	var sz := item.collider_rect2.size
	var end: Vector2i = item.pos + sz + off   # 走完一步后 AABB 的右下角（开区间端点）
	if end.x < sz.x or end.y < sz.y:
		return false   # 锚点 < 0
	if end.x > size.x + 1 or end.y > size.y + 1:
		return false
	return true


## 寻路模拟：判定物件若站在 from 格朝 d 走一步是否可通行（不实际移动）。
## 规则与 collision_detection + border_wall 完全一致，
## 区别仅在于 AABB 用模拟位置 from 构造，而不是物件的当前 pos
func goto_passable(item: Item, from: Vector2i, d: GameData.direction) -> bool:
	var offset: Vector2i = get_direction_vec2i(d)
	var nxt: Vector2i = from + offset
	# 边界检查对关碰撞的物件同样生效（与 move() 口径一致），
	# 且放在 collider_switch 早退之前——否则关碰撞物件的 BFS 会走出地图。
	# 格子含 0 共 size+1 格，锚点合法区间 [0, size]，即 end <= size+1
	var sz := item.collider_rect2.size
	var end: Vector2i = nxt + sz
	if end.x < sz.x or end.y < sz.y:
		return false   # 锚点 < 0
	if end.x > size.x + 1 or end.y > size.y + 1:
		return false
	if not item.collider_switch:
		return true   # 与 move() 口径一致：关碰撞的物件视作任意格可走
	var bb := Rect2i(from, item.collider_rect2.size)
	var offset_bb := Rect2i(bb.position + offset, bb.size)
	for t: Item in Items.get_children():
		if t == item:
			continue
		if t.collider_rect2.intersects(offset_bb):
			for vec in item.collider:
				if get_collider(t, vec + bb.position + offset):
					return false
	return true

## 返回该物件朝向的前方物件引用（仅支持单格物件）
func get_neighbor_item(item:Item, d:GameData.direction) -> Item:
	if not collision_detection(item, d):
		var level_table := []
		var target_pos := item.pos + get_direction_vec2i(d)
		for node: Item in Items.get_children():
			if node == item:
				continue
			# 逐字面判定：只认该格真的有字，不用 AABB（多格物件中间空心不算占位）
			if get_text(node, target_pos):
				level_table.append(node)
		level_table.sort_custom(func (a:Item, b:Item):
			return a.z_index > b.z_index
		)
		return level_table.get(0)
	return null



func get_item(pos: Vector2i) -> Item:
	var nodes: Array[Item] = []
	for node: Item in Items.get_children():
		# 逐字面判定：只认该格真的有字，不用 AABB（多格物件中间空心不算占位）
		if get_text(node, pos):
			nodes.append(node)
	if nodes.is_empty():
		return null
	nodes.sort_custom(
		func (a:Item, b:Item):
			return a.z_index > b.z_index
	)
	return nodes.get(0)



func get_direction_vec2i(d:GameData.direction) -> Vector2i:
	var vec2i = Vector2i(0, 0)
	match d:
		GameData.direction.up:
			vec2i.y -= 1
		GameData.direction.down:
			vec2i.y += 1
		GameData.direction.left:
			vec2i.x -= 1
		GameData.direction.right:
			vec2i.x += 1
	return vec2i

# 返回该物件在某个点上的碰撞
func get_collider(target:Item, pos:Vector2i) -> bool:
	var bool_map = target.collider
	var off_pos = pos - target.pos
	return bool_map.get(off_pos, false)

# 返回该物件在某个点上的字面
func get_text(target:Item, pos:Vector2i) -> String:
	var text_map = target.text_dict
	var off_pos = pos - target.pos
	return text_map.get(off_pos, '')

# 返回整个屏幕内所有字符的表
func get_screen_char_tabel():
	var nodes:Array = Items.get_children()
	nodes.sort_custom(func (a:Item, b:Item):
		return a.z_index < b.z_index
	)
	var ret_text_table:Dictionary[Vector2i, String] = {}
	var camera_area:Rect2i = get_camera_area_cells()
	for node in nodes:
		var text_table:Dictionary[Vector2i, String] = node.text_dict
		for vec2i in text_table:
			var g_vec2i = vec2i + node.pos
			if camera_area.has_point(g_vec2i):
				if text_table[vec2i] != "＿":
					ret_text_table[g_vec2i] = text_table[vec2i]
	return ret_text_table

func sword_cut_item(target:Item) -> bool:
	if pause_player:
		return false
	if target.name == 'player':
		return false
	if target.commands_data['on_delete_pos'] == -1:
		target.delete_self(target.delete_eff.sword)
		pause_player = true
		await get_tree().create_timer(1.0).timeout
		pause_player = false
	else:
		target.execute('on_delete')
	return true


## —— 拆字（unpack）——

## 解析拆字规则初始化表（逐行，一行一条）：
##     '他': '人', '也'
## 键 = 物件字面或 '$物件名'；值 = 左半、右半（也可写 '$物件名' 复用物件）
func init_split_rules(table: String) -> bool:
	var line_no: int = 0
	for raw_line in table.split('\n'):
		line_no += 1
		var line: String = _strip_rule_comment(raw_line).strip_edges()
		if line.is_empty():
			continue
		var sides: PackedStringArray = _split_rule_text(line, ':', 1)
		if sides.size() != 2:
			printerr('error: 拆字规则第 %d 行缺少冒号：%s' % [line_no, line])
			return false
		var key: String = _unquote_rule_token(sides[0])
		var halves: PackedStringArray = _split_rule_text(sides[1], ',', -1)
		if key.is_empty() or halves.size() < 2:
			printerr('error: 拆字规则第 %d 行格式错误：%s' % [line_no, line])
			return false
		var left: String = _unquote_rule_token(halves[0])
		var right: String = _unquote_rule_token(halves[1])
		if left.is_empty() or right.is_empty():
			printerr('error: 拆字规则第 %d 行半字为空：%s' % [line_no, line])
			return false
		split_rules[key] = [left, right]
	return true

## 拆字规则表（运行时容器）：数据入口是 @export unpack_table（编辑器预填，
## reload 时 init_split_rules 解析合并进本表），运行时 append_split_rule
## 增补 / clear_split_rule 清空。
## 键 = 物件字面（如 '他'）或 '$物件名'（指定具体物件）；
## 值 = [左半, 右半] 或 [左半, 右半, {'event_name': [名1, 名2]}]。
## 拆出的两半由 unpack 动画脚本（component/script/unpack.gd）全权创建/复用，
## 地图只负责查表供货
var split_rules: Dictionary = {}

func clear_split_rule() -> void:
	split_rules = {}

## 删除一条拆字规则：参数是文本里的键（如 '他' / '$某物'），先去引号再删
func remove_split_rule(txt: String) -> void:
	split_rules.erase(_unquote_rule_token(txt))

## 解析一行拆字规则文本 → [key, [左半, 右半]]；无效返回空数组
## 与 unpack_table 字段格式完全一致：'a': 'b', 'c'
func parse_split_rule_line(line: String) -> Array:
	var text: String = _strip_rule_comment(line).strip_edges()
	if text.is_empty():
		return []
	var sides: PackedStringArray = _split_rule_text(text, ':', 1)
	if sides.size() != 2:
		return []
	var key: String = _unquote_rule_token(sides[0])
	var halves: PackedStringArray = _split_rule_text(sides[1], ',', -1)
	if key.is_empty() or halves.size() < 2:
		return []
	var left: String = _unquote_rule_token(halves[0])
	var right: String = _unquote_rule_token(halves[1])
	if left.is_empty() or right.is_empty():
		return []
	return [key, [left, right]]

## 增补拆字规则（文本格式，同 unpack_table 一行），返回生效条数
func append_split_rule_text(text: String) -> int:
	var n := 0
	for raw_line in text.replace('\n', '|').split('|'):
		var r: Array = parse_split_rule_line(raw_line)
		if r.is_empty():
			continue
		split_rules[r[0]] = r[1]
		n += 1
	return n

## 重置整张拆字规则表（文本格式，可多行）
func set_split_rules(text: String) -> void:
	split_rules = {}
	append_split_rule_text(text)

## 规则值归一化：带 event_name 复用选项时改写成 '$名字' 形式
## （原版 get_new_split_data_structure 的等价物）
func _split_data_normalized(data: Array) -> Array:
	if data.size() >= 3 and data[2] is Dictionary and data[2].has('event_name'):
		var names: Array = data[2]['event_name']
		return ['$' + str(names[0]), '$' + str(names[1])]
	return data

## 查拆字规则：先按字面查，再按 '$物件名' 查（同名多物件时字面规则命中所有，
## $ 名规则只命中那一个）
func get_split_data(item: Item):
	if item == null:
		return null
	if split_rules.has(item.text):
		return _split_data_normalized(split_rules[item.text])
	var key := '$' + str(item.name)
	if split_rules.has(key):
		return _split_data_normalized(split_rules[key])
	return null

func can_event_split(item: Item) -> bool:
	return item != null and get_split_data(item) != null

# ---------------- 拼字（合字）规则 ----------------

## 拼字规则表（运行时容器）：数据入口是 @export pack_table，自解析、不走 JSON。
## 标准结构：[{ ["人", "也"]: "他", ["日", "月"]: "明" }]
## 外层是数组，每个元素是字典；字典键 = [front, next] 两个字面，
## front 是被推主动字，next 是被撞字；值 = 合成字面。
## 字面可写成 '$物件名' 指定具体物件。值也可以写 '$物件名'（复用已有物件）。
var pack_rules: Dictionary = {}

## 解析拼字规则表（逐行，一行一条）：
##     '人', '也': '他'
## 冒号左边是 front、next 两个字面，右边是合成字面；支持 '$物件名'。
## 规则与方向无关，['人','也'] 同时覆盖反过来的情况。
func init_pack_rules(table: String) -> bool:
	var line_no: int = 0
	for raw_line in table.split('\n'):
		line_no += 1
		var line: String = _strip_rule_comment(raw_line).strip_edges()
		if line.is_empty():
			continue
		var sides: PackedStringArray = _split_rule_text(line, ':', 1)
		if sides.size() != 2:
			printerr('error: 拼字规则第 %d 行缺少冒号：%s' % [line_no, line])
			return false
		var pair: PackedStringArray = _split_rule_text(sides[0], ',', -1)
		if pair.size() != 2:
			printerr('error: 拼字规则第 %d 行左边必须是两个字面：%s' % [line_no, line])
			return false
		var front: String = _unquote_rule_token(pair[0])
		var next: String = _unquote_rule_token(pair[1])
		var to_text: String = _unquote_rule_token(sides[1])
		if front.is_empty() or next.is_empty() or to_text.is_empty():
			printerr('error: 拼字规则第 %d 行存在空字面：%s' % [line_no, line])
			return false
		pack_rules[_pack_key(front, next)] = to_text
	return true

## 去掉行内 # 注释（引号内的 # 保留）
func _strip_rule_comment(line: String) -> String:
	var quote: String = ''
	var escaped: bool = false
	for i in line.length():
		var ch: String = line[i]
		if escaped:
			escaped = false
			continue
		if quote != '':
			if ch == '\\':
				escaped = true
			elif ch == quote:
				quote = ''
			continue
		if ch == '"' or ch == "'":
			quote = ch
		elif ch == '#':
			return line.substr(0, i)
	return line

## 按分隔符切分，引号内的分隔符不切；maxsplit < 0 表示全部切
func _split_rule_text(text: String, sep: String, maxsplit: int) -> PackedStringArray:
	var result := PackedStringArray()
	var current: String = ''
	var quote: String = ''
	var escaped: bool = false
	var count: int = 0
	for ch in text:
		if escaped:
			current += ch
			escaped = false
			continue
		if quote != '':
			current += ch
			if ch == '\\':
				escaped = true
			elif ch == quote:
				quote = ''
			continue
		if ch == '"' or ch == "'":
			quote = ch
			current += ch
			continue
		if ch == sep and (maxsplit < 0 or count < maxsplit):
			result.append(current)
			current = ''
			count += 1
			continue
		current += ch
	result.append(current)
	return result

## 去掉两端空白与成对引号，处理反斜杠转义；裸词原样返回
func _unquote_rule_token(token: String) -> String:
	var text: String = token.strip_edges()
	if text.length() >= 2:
		var first: String = text[0]
		if (first == '"' or first == "'") and text[text.length() - 1] == first:
			var body: String = text.substr(1, text.length() - 2)
			var result: String = ''
			var i: int = 0
			while i < body.length():
				if body[i] == '\\' and i + 1 < body.length():
					result += body[i + 1]
					i += 2
				else:
					result += body[i]
					i += 1
			return result
	return text

func _pack_key(front: String, next: String) -> String:
	return front + '\u0001' + next

# ---------------- 拼字规则运行时操作（指令层入口）----------------
## 文本格式，与 pack_table 字段完全一致：'a', 'b': 'c'
## 与 pack_table 字段共用 pack_rules 容器；reload() 会重新 init 覆盖脚本改动。

## 解析一行拼字规则文本 → [pack_key, 合成字面]；无效返回空数组
func parse_pack_rule_line(line: String) -> Array:
	var text: String = _strip_rule_comment(line).strip_edges()
	if text.is_empty():
		return []
	var sides: PackedStringArray = _split_rule_text(text, ':', 1)
	if sides.size() != 2:
		return []
	var pair: PackedStringArray = _split_rule_text(sides[0], ',', -1)
	if pair.size() != 2:
		return []
	var front: String = _unquote_rule_token(pair[0])
	var nxt: String = _unquote_rule_token(pair[1])
	var to_text: String = _unquote_rule_token(sides[1])
	if front.is_empty() or nxt.is_empty() or to_text.is_empty():
		return []
	return [_pack_key(front, nxt), to_text]

## 增补拼字规则（文本格式，同 pack_table 一行），返回生效条数
func append_pack_rule_text(text: String) -> int:
	var n := 0
	for raw_line in text.replace('\n', '|').split('|'):
		var r: Array = parse_pack_rule_line(raw_line)
		if r.is_empty():
			continue
		pack_rules[r[0]] = r[1]
		n += 1
	return n

## 重置整张拼字规则表（文本格式，可多行）
func set_pack_rules(text: String) -> void:
	pack_rules = {}
	append_pack_rule_text(text)

## 删除一条拼字规则：参数是文本左边（如 'a', 'b'）
func remove_pack_rule(key: String) -> void:
	var pair: PackedStringArray = _split_rule_text(key, ',', -1)
	if pair.size() != 2:
		printerr('error: 拼字规则键必须为 字面,字面 → %s' % key)
		return
	pack_rules.erase(_pack_key(_unquote_rule_token(pair[0]), _unquote_rule_token(pair[1])))

func clear_pack_rules() -> void:
	pack_rules = {}

## 查拼字规则：方向无关，["人","也"] 同时覆盖 front/next 反过来的情况。
## 依次尝试两个字面的正反顺序，以及 '$物件名' 的组合。
func get_pack_data(front: Item, next: Item) -> String:
	if front == null or next == null:
		return ''
	var front_name: String = '$' + str(front.name)
	var next_name: String = '$' + str(next.name)
	var combos: Array = [
		# 纯字面：正序优先，再试反序
		[front.text, next.text],
		[next.text, front.text],
		# front 用 $名
		[front_name, next.text],
		[next.text, front_name],
		# next 用 $名
		[front.text, next_name],
		[next_name, front.text],
		# 两边都用 $名
		[front_name, next_name],
		[next_name, front_name]
	]
	for pair: Array in combos:
		var key: String = _pack_key(pair[0], pair[1])
		if pack_rules.has(key):
			return str(pack_rules[key])
	return ''

func can_event_pack(front: Item, next: Item) -> bool:
	return not get_pack_data(front, next).is_empty()

## 播放合字动画：front=被推主动字，next=被撞字，结果落在 next 原位。
## 两源字由 pack.gd 收尾移到 (-10,-10) 保留。
func start_pack(front: Item, next: Item, d: GameData.direction, to_text: String) -> bool:
	if front == null or next == null or to_text.is_empty():
		return false
	# 动画期间锁定两个源物件，避免同一对字被反复合字
	if front.moveing >= GameData._tick_ or next.moveing >= GameData._tick_:
		return false
	if not GameData.animation_object.has('pack'):
		printerr('error: 缺少 pack 动画场景（component/animation/pack.tscn）')
		return false
	var fx = GameData.animation_object['pack'].instantiate()
	add_child(fx)   # 与物件同坐标系，和 unpack 一致
	var sources: Array[Item] = [front, next]
	fx.from_target = sources
	fx.to_text = to_text
	front.moveing = GameData._tick_ + 45   # 1.5s 动画 + 余量
	next.moveing = GameData._tick_ + 45
	# 合字成功：广播 on_pack（两源字去向由 pack.gd 收尾决定：无名释放/有名保留 -10,-10，均不回调它们自己）
	for node: Item in GameData.interpreter.on_pack_item_list.duplicate():
		if is_instance_valid(node) and node != front and node != next:
			node.execute('on_pack')
	if fx.has_method('start'):
		fx.start(d)
	return true

# ---------------- 融合规则（物件私有） ----------------

## 解析某个物件的融合表（逐行，一行一条）：
##     '尔': '你'
##     '故': ''
## 冒号左边是前方单个字的字面，右边是融合后的字面；
## 右边留空表示只播放融合特效、不改字。支持 # 注释与空行。
func parse_fusion_rules(table: String) -> Dictionary:
	var rules: Dictionary = {}
	var line_no: int = 0
	for raw_line in table.split('\n'):
		line_no += 1
		var line: String = _strip_rule_comment(raw_line).strip_edges()
		if line.is_empty():
			continue
		var sides: PackedStringArray = _split_rule_text(line, ':', 1)
		if sides.size() != 2:
			printerr('error: 融合表第 %d 行缺少冒号：%s' % [line_no, line])
			continue
		var key: String = _unquote_rule_token(sides[0])
		if key.length() != 1:
			printerr('error: 融合表第 %d 行左边必须是单个字：%s' % [line_no, line])
			continue
		rules[key] = _unquote_rule_token(sides[1])
	return rules

## 查融合规则：只用 front（主动字）的私有融合表，以 ch（前方格上的单字）为键。
## 返回 {} 表示没有命中；{'to_text': ''} 表示命中但只播特效、不改字。
func get_fusion_data(front: Item, ch: String) -> Dictionary:
	if front == null or ch.is_empty():
		return {}
	var rules: Dictionary = front.get_fusion_rules()
	if rules.is_empty():
		return {}
	if rules.has(ch):
		return {'to_text': str(rules[ch])}
	return {}

## 播放融合动画：mover（主动字）跳到 cell，落地时把自己的字面改成 to_text。
## 被融合的字不改变、不消失；to_text 为空时只播放特效和跳格。
## 连续触发（前方还是匹配字）会反复播放本动画，即"重入"。
func start_fusion(mover: Item, target: Item, d: GameData.direction, cell: Vector2i, to_text: String) -> bool:
	if mover == null or target == null:
		return false
	if mover.moveing >= GameData._tick_:
		return false
	if not GameData.animation_object.has('fusion'):
		printerr('error: 缺少 fusion 动画场景（component/animation/fusion.tscn）')
		return false
	var fx = GameData.animation_object['fusion'].instantiate()
	add_child(fx)   # 与物件同坐标系，和 unpack 一致
	fx.mover = mover
	fx.to_text = to_text
	fx.cell = cell
	# 动画比合字短，锁也短：落地后立刻能继续移动，连续融合才跟手
	mover.moveing = GameData._tick_ + 6
	if fx.has_method('start'):
		fx.start(d)
	return true


## —— 玩家死亡（death 指令后端）——
## 流程对齐原版 kill_player + 死亡畫面地图的分工，收拢成一条路：
## 1. 锁玩家（死亡后不能动；不用打字锁的登记机制——load 原地重建时
##    物件整体重建，wait 随之自动复位，无需手动解）
## 2. 释放地图里除玩家以外的所有物件（打字机旧产出物/游标由 clear 一并摘）
## 3. 在玩家位置用打字机竖排打字（每字符后跟一个换行），speed = 字符/秒
##    （tick 60Hz 换算成每字 tick 数；0.5 字/秒 = 每字 120 tick）；
##    need_accept=false 打完不等确认，文字留在场上
## 4. 等打完再等 1 秒，弹出死亡选择界面（继续=漩涡读档 / 退出=退出游戏）
func player_death(text: String, speed: float = 12.0) -> void:
	var player = Items.get_node_or_null('player')
	if player == null:
		printerr('[死亡:player_death] 地图上没有玩家，死亡流程取消')
		return
	if GameData.typewriter == null:
		printerr('[死亡:player_death] 没有打字机，死亡流程取消')
		return
	if not player.wait:
		player.wait = true   # 死亡锁
	GameData.player_dead = true   # 死亡状态：Ui 据此挡住 Esc
	# 玩家死亡音（原版就是死亡时单独播，不是打字机开场音）
	Sound.play('system/switch2')
	GameData.typewriter.clear('')   # 掐掉旧会话：旧游标/产出物清掉
	for child in Items.get_children():
		if child != player:
			child.queue_free()
	# 竖排文本：每个字符后跟一个换行（打字机解析里 '\n'/'&' 都是换行令牌）
	var vertical := ''
	for ch in text:
		vertical += ch + '\n'
	vertical = vertical.trim_suffix('\n')
	# 速度换算：speed 是字符/秒（默认 4.0 = 每 15 tick 一个字符）；<= 0 视为瞬间成形
	var per_tick := 0 if speed <= 0.0 else maxi(int(round(60.0 / speed)), 1)
	GameData.typewriter.type({
		'texts': vertical,
		# 起笔在玩家**下面一格**——第一个字不压玩家本体，竖排往下延伸
		'pos': [player.pos.x, player.pos.y + 1],
		'speed': per_tick,
		'need_accept': false,
		# 打字快（上面 speed），但开头停顿单独拉高——死亡气氛靠起笔前的留白
		'start_delay': 30,
	})
	# 等打完（can_skip 默认开着：确认键可跳过逐字，打字机自己处理）
	while is_instance_valid(GameData.typewriter) and GameData.typewriter.typing:
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(1.0).timeout
	# 死亡选择界面：程序化 CanvasLayer（death_ui.gd），无 tscn
	var death_ui: CanvasLayer = preload('res://global_singleton/death_ui.gd').new()
	get_tree().root.add_child(death_ui)
