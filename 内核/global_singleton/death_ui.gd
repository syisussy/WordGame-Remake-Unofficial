extends CanvasLayer
## 死亡选择界面：player_death 打完死亡文本 1 秒后弹出（无 tscn，程序化搭 UI，
## base_map.player_death 直接 .new() 挂到根上）。
## 两个选项：
##   继续 = Ctrl+Z 同一条路（interpreter.command_load：漩涡转场 + 原地重建，
##          重建时场上一切——死亡文字/玩家/锁——随重建复位）
##   退出 = esc 菜单"想离开旅程"同款（MapLoader.quit_game，写退出快照后关游戏）
## 键盘 上/下 + 确认|交互 导航（esc_ui 同款输入映射），Zpix 字体；
## 暗化层只压一层薄黑，玩家位置竖排的死亡文字仍清晰可见。

const OPTS := ['继续', '退出']

var _index := 0
var _labels: Array[Label] = []
var _decided := false   # 确认后防重复触发（load 漩涡 3 秒期间再按键无效）

func _ready() -> void:
	layer = 120   # 高于控制台(100)、低于调试器(128)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# CanvasLayer 不是 CanvasItem，没有 modulate——淡入动画要作用在
	# 子控件上，所以所有 UI 先装进一个全屏 Control 容器再整体调 alpha
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN   # 从底边锚点向上长
	box.offset_top = -80
	box.offset_bottom = -80
	box.add_theme_constant_override('separation', 18)
	root.add_child(box)
	for opt in OPTS:
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override('font', GameData.fonts)
		lbl.add_theme_font_size_override('font_size', 32)
		box.add_child(lbl)
		_labels.append(lbl)
	root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(root, 'modulate:a', 1.0, 0.6)
	_refresh()

## 选中态：前缀 '> ' + 全亮；未选中半透明灰（Zpix 像素字体，前缀定宽对齐）
func _refresh() -> void:
	for i in _labels.size():
		var on: bool = i == _index
		var lbl := _labels[i]
		lbl.text = ('> ' if on else '  ') + OPTS[i]
		lbl.add_theme_color_override('font_color',
				Color(1, 1, 1) if on else Color(1, 1, 1, 0.35))

func _process(_delta: float) -> void:
	if _decided:
		return
	if Input.is_action_just_pressed('上'):
		_index = (_index + OPTS.size() - 1) % OPTS.size()
		_refresh()
	elif Input.is_action_just_pressed('下'):
		_index = (_index + 1) % OPTS.size()
		_refresh()
	elif Input.is_action_just_pressed('确认|交互'):
		_decide()

func _decide() -> void:
	_decided = true
	match _index:
		0:
			# 继续：先摘自己再读档——漩涡面具压上来时本界面已不在
			Sound.play('system/typerwriter_return')
			queue_free()
			GameData.interpreter.command_load()
		1:
			# 退出：与 esc 菜单"想离开旅程"同一条路（写 data.json 退出快照）
			Sound.play('system/typerwriter_feedpaper_2')
			MapLoader.quit_game()
