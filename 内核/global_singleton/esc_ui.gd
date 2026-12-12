extends CanvasLayer

var _tick_timer: Timer

## 实例化当帧的帧号：同一次 Esc 按下（触发 Ui 打开本界面）不当关闭指令
var _spawn_frame: int = -1

## 四选项（2×2 网格，照原版 EscMenu：option_hint/setting/back/leave）
const HINT_LABELS := ['想沉思一下', '想沉思二下', '想沉思三下']
var _select_enabled := false   # 淡入播完才允许操作选项（对应原版 is_open）
var _select_index := 0
var _hint_index := 0
var _fade_tween: Tween

## 沉思提示文本（对应原版 hint_texts / murmur_data 的 hint_1~3）。
## 数据源 = GameData.hint_list：键用当前 level_id，缺则落 null 兜底项——
## 外加载式设计定案后只改 GameData 侧怎么填这份字典，本界面无感
var _hint_texts: Array = []
var _hint_data: Dictionary = {}   # 当前关卡的提示条目（主标题/描述也从这取）
var _is_typing := false        # 打字中挡掉全部输入（原版 is_typing 守卫）

@onready var _hint_label_sprite = $options/option_hint/WordSprite
@onready var _hint_content_sprite = $options/hint_content/WordSprite
@onready var _title_sprite = $options/title/WordSprite
@onready var _hint_title_sprite = $options/hint_title/WordSprite

# ---------- 状态设置子界面 ----------
## 与主选项同一套字面画法（draw.gd 自绘 60px 方块字），行内是
## 「状态名：档位」——状态名本身最多 6 字，冒号是全角
const WordSpriteScript = preload('res://component/script/draw.gd')
## 设置行起始高度 / 纵向间距（行数多时压缩间距，避免顶出屏幕）
const SETTINGS_TOP := 360.0
const SETTINGS_TOP_MIN := 240.0
const SETTINGS_ROW_STEP := 80.0
const SETTINGS_ROW_STEP_MIN := 54.0
const SETTINGS_NAME_X := 480.0
const SETTINGS_CURSOR_X := 420.0

## 正在关闭（淡出中）：防止玩家 Esc / 指令 close_esc 重复触发关闭与钩子
var _closing := false
var _in_settings := false
## 设置子界面游标：0..状态数-1 = 状态行；状态数 = 底部「想回到沉思」
var _settings_index := 0
var _settings_root: Node2D
var _settings_title: Node2D
var _settings_cursor: Node2D
var _settings_back: Node2D
var _settings_rows: Array = []
var _settings_top := SETTINGS_TOP
var _settings_step := SETTINGS_ROW_STEP


var can_push: bool = true
var can_delete: bool = true
var can_split: bool = false

func _ready() -> void:
	# 树可能被暂停（get_tree().paused），本界面必须照常运转
	process_mode = Node.PROCESS_MODE_ALWAYS
	var input_scn: Node2D = $input_key_scn
	input_scn.modulate.a = 0.0
	$TileMap.modulate.a = 0.0
	$"input_key_scn/操作2".modulate.a = 0.0
	$options.modulate.a = 0.0
	# 每次打开重置：游标回第一个选项、沉思文案回第一句
	_select_index = 0
	_hint_index = 0
	_load_hints()
	_hint_label_sprite.text = HINT_LABELS[0]
	_hint_label_sprite.queue_redraw()
	_hint_content_sprite.text = ''
	_hint_content_sprite.queue_redraw()
	# 主标题/关卡描述（原版 print_title/print_murmur 的显示位）
	# 字段映射按现有 hint_list 口径：level_name=主标题、title=关卡描述，
	# 外加载设计定案后如字段改名只动 _load_hints/_dict_str 这两处
	_title_sprite.text = _dict_str('level_name', '陷入沉思')
	_title_sprite.queue_redraw()
	_hint_title_sprite.text = _dict_str('title')
	_hint_title_sprite.queue_redraw()
	_update_cursor_pos()
	_build_settings_panel()
	_fade_tween = create_tween()
	_fade_tween.parallel().tween_method(
		func(v: float): $ColorRect.material.set_shader_parameter("time", v),
		0.0, 1.0, 2.0
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_fade_tween.parallel().tween_property(input_scn, "modulate:a", 1.0, 1.5) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_fade_tween.parallel().tween_property($TileMap, "modulate:a", 1.0, 1.5) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_fade_tween.parallel().tween_property($options, "modulate:a", 1.0, 1.5) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_fade_tween.parallel().tween_callback(func(): _select_enabled = true).set_delay(0.5)
	GameData.stop = true
	Music.set_lowpass(true)   # 原版 open_menu：菜单打开时 BGM 闷化
	_spawn_frame = Engine.get_process_frames()
	_start_tick_timer()
	Sound.play("system/SE_S_29_thought_A")
	reload_ability_hint()

func reload_ability_hint():
	$"input_key_scn/操作1/移动".visible = true
	$"input_key_scn/操作1/互动".visible = true
	$"input_key_scn/操作1/删字".visible = false
	$"input_key_scn/操作1/推字".visible = false
	$"input_key_scn/操作2/移动".visible = true
	$"input_key_scn/操作2/互动".visible = true
	$"input_key_scn/操作2/删字".visible = false
	$"input_key_scn/操作2/推字".visible = false
	$"input_key_scn/移动".visible = true
	$"input_key_scn/互动".visible = true
	$"input_key_scn/跑步".visible = true
	$"input_key_scn/删字".visible = false
	$"input_key_scn/推字_组字".visible = false
	$"input_key_scn/推字".visible = false
	$"input_key_scn/拉字".visible = false
	$"input_key_scn/拆字1".visible = false
	$"input_key_scn/拆字2".visible = false
	if can_push:
		$"input_key_scn/操作1/推字".visible = true
		$"input_key_scn/操作2/推字".visible = true
		$"input_key_scn/推字".visible = true
		$"input_key_scn/拉字".visible = true
	if can_split:
		$"input_key_scn/推字_组字".visible = true
		$"input_key_scn/推字".visible = false
		$"input_key_scn/操作1/推字".visible = true
		$"input_key_scn/操作2/推字".visible = true
		$"input_key_scn/拆字1".visible = true
		$"input_key_scn/拆字2".visible = true
	if can_delete:
		$"input_key_scn/操作2/删字".visible = true
		$"input_key_scn/操作1/删字".visible = true
		$"input_key_scn/删字".visible = true

# 周期触发：每 1 秒调用一次 _on_tick()
func _start_tick_timer() -> void:
	_tick_timer = Timer.new()
	_tick_timer.wait_time = 2.0
	_tick_timer.one_shot = false
	_tick_timer.autostart = true
	_tick_timer.timeout.connect(_on_tick)
	add_child(_tick_timer)

var bl: bool = false

func _on_tick() -> void:
	bl = not bl
	var o1 = $"input_key_scn/操作1"
	var o2 = $"input_key_scn/操作2"
	var _tween = create_tween()
	_tween.parallel().tween_property(o1, "modulate:a", float(not bl), 1.0) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property(o2, "modulate:a", float(bl), 1.0) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)


# Esc 触发 + 四选项导航（照原版 _input 的 ui_down/left/right/up + ui_accept）
func _process(_delta: float) -> void:
	if Engine.get_process_frames() == _spawn_frame:
		return
	if _is_typing:
		return   # 原版 is_typing 守卫：打字中连 Esc 关菜单都挡
	if Input.is_action_just_pressed("沉思"):
		# 设置子界面里 Esc = 退回主选项（原版 ui_cancel 关 SettingMenu），
		# 主菜单里 Esc 才是关掉整个沉思界面
		if _in_settings:
			_close_settings()
		else:
			_on_esc_pressed()
		return
	if not _select_enabled:
		return
	if _in_settings:
		if Input.is_action_just_pressed("下"):
			_move_settings_cursor(1)
		elif Input.is_action_just_pressed("上"):
			_move_settings_cursor(-1)
		elif Input.is_action_just_pressed("左"):
			_adjust_setting(-1)
		elif Input.is_action_just_pressed("右"):
			_adjust_setting(1)
		elif Input.is_action_just_pressed("确认|交互"):
			_confirm_setting()
		_refresh_settings_text()   # 外部 set_setting / 繁簡快捷键改了值也能跟上
		return
	if Input.is_action_just_pressed("下"):
		_move_cursor(2)
	elif Input.is_action_just_pressed("左"):
		_move_cursor(4)
	elif Input.is_action_just_pressed("右"):
		_move_cursor(6)
	elif Input.is_action_just_pressed("上"):
		_move_cursor(8)
	elif Input.is_action_just_pressed("确认|交互"):
		_select_option()


## 游标移动（原版 move_cursor 同款：列内上下、行内左右，越界不动）
func _move_cursor(d: int) -> void:
	match d:
		2:
			if _select_index in [0, 1]:
				_select_index += 2
		4:
			if _select_index in [1, 3]:
				_select_index -= 1
		6:
			if _select_index in [0, 2]:
				_select_index += 1
		8:
			if _select_index in [2, 3]:
				_select_index -= 2
	_update_cursor_pos()
	_play_walk_se()


func _update_cursor_pos() -> void:
	var options: Array = [$options/option_hint, $options/option_setting,
			$options/option_back, $options/option_leave]
	$options/cursor.position = options[_select_index].position - Vector2(60, 0)


# ---------- 状态设置子界面 ----------

## 建骨架（行内容随状态数变化，打开时重建）。挂在 $options 下，
## 跟随主菜单一起淡入淡出
func _build_settings_panel() -> void:
	_settings_root = Node2D.new()
	_settings_root.name = 'settings_panel'
	_settings_root.visible = false
	$options.add_child(_settings_root)
	_settings_title = _make_word('想調整狀態')
	_settings_title.position = Vector2(820, 230)
	_settings_root.add_child(_settings_title)
	_settings_cursor = _make_word('我')
	_settings_cursor.position = Vector2(SETTINGS_CURSOR_X, SETTINGS_TOP)
	_settings_root.add_child(_settings_cursor)
	_settings_back = _make_word('想回到沉思')
	_settings_root.add_child(_settings_back)

## 一行字面 = 一个自绘 draw 节点（与场景里 WordSprite 同脚本同画法）
func _make_word(t: String) -> Node2D:
	var node = WordSpriteScript.new()
	node.text = t
	return node

## 进入设置：主选项整组隐藏，设置行按当前「官方 + 地图自定义」状态重建
func _open_settings() -> void:
	_in_settings = true
	_settings_index = 0
	_set_options_visible(false)
	_rebuild_settings_rows()
	_settings_root.visible = true
	_update_settings_cursor()
	_refresh_settings_text()

func _close_settings() -> void:
	_in_settings = false
	_settings_root.visible = false
	_set_options_visible(true)
	Sound.play('system/SE_S_25_cancel')

## 主菜单元素整组显隐（设置子界面不显示它们）
func _set_options_visible(on: bool) -> void:
	for p in ['option_hint', 'option_setting', 'option_back', 'option_leave',
			'cursor', 'hint_content', 'title', 'hint_title']:
		$options.get_node(p).visible = on

## 重建设置行。行多（自定义状态多）时压缩间距并整体上移，
## 保证底部「想回到沉思」仍留在屏幕内
func _rebuild_settings_rows() -> void:
	for row in _settings_rows:
		row.queue_free()
	_settings_rows.clear()
	var names := GameData.setting_names()
	_settings_top = SETTINGS_TOP
	_settings_step = SETTINGS_ROW_STEP
	var total := names.size() + 1
	while total > 1 and _settings_top + (total - 1) * _settings_step > 900.0 \
			and _settings_step > SETTINGS_ROW_STEP_MIN:
		_settings_step -= 4.0
		_settings_top = maxf(SETTINGS_TOP_MIN, _settings_top - 4.0)
	for i in names.size():
		var row = _make_word('')
		row.position = Vector2(SETTINGS_NAME_X, _settings_top + i * _settings_step)
		_settings_root.add_child(row)
		_settings_rows.append(row)
	_settings_back.position = Vector2(SETTINGS_NAME_X,
			_settings_top + names.size() * _settings_step)

func _update_settings_cursor() -> void:
	if not _in_settings:
		return
	var names := GameData.setting_names()
	var y := _settings_top + _settings_index * _settings_step
	if _settings_index >= names.size():
		y = _settings_back.position.y
	_settings_cursor.position = Vector2(SETTINGS_CURSOR_X, y)

## 上下选行（含底部回程行；不循环，越界不动）
func _move_settings_cursor(d: int) -> void:
	var max_index := GameData.setting_names().size()   # 回程行下标
	var next := clampi(_settings_index + d, 0, max_index)
	if next == _settings_index:
		return
	_settings_index = next
	_update_settings_cursor()
	_play_walk_se()

## 确认键：状态行 = 档位 +1（原版同款，确认也能调）；回程行 = 返回主菜单
func _confirm_setting() -> void:
	if _settings_index >= GameData.setting_names().size():
		_close_settings()
		return
	_adjust_setting(1)

## 左右调档（回绕）
func _adjust_setting(d: int) -> void:
	var names := GameData.setting_names()
	if _settings_index >= names.size():
		return
	var name: String = names[_settings_index]
	var opts := GameData.setting_options(name)
	if opts.size() <= 1:
		return
	var next := posmod(GameData.setting_level(name) + d, opts.size())
	if not GameData.set_setting(name, next):
		return
	# 玩家在沉思界面切简体辅助功能 → on_switch_lang（排队的帧会等关掉 esc 才跑）
	if name == '簡體輔助功能':
		GameData.dispatch_lang_hook()
	Sound.play('system/typerwriter_feedpaper_1')
	_refresh_settings_text()

## 行文本 = 状态名 + "：" + 当前档位。文本没变就不重绘——
## 设置界面每帧都会调它，让 set_setting / 繁簡快捷键的外部改动能跟上
func _refresh_settings_text() -> void:
	var names := GameData.setting_names()
	for i in mini(_settings_rows.size(), names.size()):
		var line: String = str(names[i]) + '：' + GameData.get_setting(names[i])
		if _settings_rows[i].text != line:
			_settings_rows[i].text = line
			_settings_rows[i].queue_redraw()


## 选项确认（原版 match now_select_index）
func _select_option() -> void:
	match _select_index:
		0:    # 想沉思一下——打出当前提示文本（数据源 GameData.hint_list）
			_print_hint()
		1:    # 想調整狀態——打开状态设置子界面
			Sound.play('system/typerwriter_feedpaper_2')
			_open_settings()
		2:    # 想停止沉思
			Sound.play('system/SE_S_25_cancel')
			_on_esc_pressed()
		3:    # 想離開旅程——直接退出，不写任何存档（save 指令是唯一落盘入口）
			Sound.play('system/typerwriter_feedpaper_2')
			MapLoader.quit_game()


## 载入沉思提示（原版 open_menu 里的 hint_texts 装载段 + print_title/print_murmur）：
## GameData.hint_list 按 level_id 取条目，缺则落 null 兜底项；hint_1~3
## 非空才收（原版同款判空）；全空给原版同款字面兜底 ["hint_1","hint_2","hint_3"]
func _load_hints() -> void:
	_hint_data = GameData.hint_list.get(GameData.level_id, {})
	if _hint_data.is_empty():
		_hint_data = GameData.hint_list.get(null, {})
	_hint_texts.clear()
	for i in range(1, 4):
		var h: String = _full_sentence(_dict_str('hint_%d' % i))
		if not h.is_empty():
			_hint_texts.append(h)
	if _hint_texts.is_empty():
		_hint_texts = ['hint_1', 'hint_2', 'hint_3']


## 条目取字符串（null 防污染：str(null) 会变成 '<null>'）
func _dict_str(key: String, fallback := '') -> String:
	var v = _hint_data.get(key)
	return str(v) if v != null else fallback


## 标点后插 "||" 停顿标记（原版 getFullSentence 同款：
## ，。、！？⋯：」；后跟暂停，⋯/」后不加）
func _full_sentence(s: String) -> String:
	if s.is_empty():
		return ''
	var full := ''
	for i in s.length():
		var word := s[i]
		full += word
		if word in ['，', '。', '、', '！', '？', '⋯', '：', '」', '；']:
			if i + 1 >= s.length():
				continue
			if not (s[i + 1] in ['⋯', '」']):
				full += '||'
	return full


## 打出一段提示（原版 print_hint 同款）：0.07s/字 + 打字音；
## '|' 是停顿标记不显示只多停 0.07s；按住确认快进（skipping）；
## 打完挂 "▼" 等确认键 → 摘掉 ▼、索引进位、按钮标签跟着换、解锁回菜单；
## 下一次按确认（游标还停在"沉思"上）才会打出下一段
func _print_hint() -> void:
	_is_typing = true
	var content = _hint_content_sprite
	content.text = ''
	content.queue_redraw()
	Sound.play('system/typerwriter_feedpaper_2')
	if not await _type_text(content, _hint_texts[_hint_index]):
		return   # 菜单被关掉，打字协程就地终止
	content.text += '▼'
	content.queue_redraw()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	while not Input.is_action_just_pressed('确认|交互'):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	Sound.play('system/typerwriter_feedpaper_1')
	content.text = content.text.split('▼')[0]
	content.queue_redraw()
	_hint_index = (_hint_index + 1) % _hint_texts.size()
	_hint_label_sprite.text = HINT_LABELS[_hint_index % HINT_LABELS.size()]
	_hint_label_sprite.queue_redraw()
	# is_action_just_pressed 整帧为真，而本协程在帧首（process_frame 信号）恢复，
	# 跑在同帧 _process 之前——不清帧直接解锁的话，同帧 _process 会立刻又
	# 看到这次按键、直接跳去打下一段。多等一帧把这次按键所在的帧消耗掉
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_is_typing = false


## 打出一段文本（原版 print_hint 的逐字循环）；返回 false=菜单已关
func _type_text(content, hint_text: String) -> bool:
	var has_released := false
	var skipping := false
	for i in hint_text.length():
		if not has_released and not Input.is_action_pressed('确认|交互'):
			has_released = true
		elif has_released and Input.is_action_pressed('确认|交互'):
			skipping = true
		if hint_text[i] == '|':
			if not skipping:
				await get_tree().create_timer(0.07).timeout
				if not is_inside_tree():
					return false
		else:
			content.text += hint_text[i]
			content.queue_redraw()
			if not skipping:
				Sound.play_random('type/char_type/none_key/')
				await get_tree().create_timer(0.07).timeout
				if not is_inside_tree():
					return false
	return true


## 游标脚步声（原版 play_walking_se：footstep_2~7 随机，db -10；
## 重做版 Sound 无 pan 参数，左右交替声像暂缺）
var _walk_cycle := false
func _play_walk_se() -> void:
	_walk_cycle = not _walk_cycle
	Sound.play_random('step/pavement1/', -10.0)


## 外部关闭入口（Ui.close_esc / close_esc 指令）。与玩家 Esc 同一条链路
func request_close() -> void:
	_on_esc_pressed()


func _on_esc_pressed() -> void:
	if _closing:
		return
	_closing = true
	set_process(false)
	_select_enabled = false
	# 关闭即恢复世界 + 解除 BGM 低通（原版 close_menu 的 fade_bgm_esc_menu(false)）
	GameData.stop = false
	Music.set_lowpass(false)
	# on_close_esc：世界已解冻，钩子帧会在下一 tick 执行
	if GameData.interpreter != null and is_instance_valid(GameData.interpreter):
		GameData.interpreter.dispatch_hook('on_close_esc')
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()   # 淡入中途关闭：掐掉淡入，防止两条 tween 打架
	var input_scn: Node2D = $input_key_scn
	var _tween = create_tween()
	# 从当前 time 参数淡出（淡入中途关闭不闪跳），其余 modulate 自动从当前值出发
	_tween.parallel().tween_method(
		func(v: float): $ColorRect.material.set_shader_parameter("time", v),
		$ColorRect.material.get_shader_parameter("time"), 0.0, 1.5
	).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property(input_scn, "modulate:a", 0.0, 1.5) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property($TileMap, "modulate:a", 0.0, 1.5) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.parallel().tween_property($options, "modulate:a", 0.0, 1.5) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func():queue_free())
	Sound.play("system/SE_S_25_cancel")
