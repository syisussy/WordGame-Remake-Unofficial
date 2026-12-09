extends Node


# 单例名称 Ui
## UI 层单例：承载跨场景常驻 UI。当前职责只有一件——
## 监听 Esc（沉思），把 esc_ui.tscn 实例化挂到 CanvasLayer 上。
## CanvasLayer(100) 保证沉思界面画在地图（默认层 0）之上；
## 打开期间的 Esc 关闭逻辑由 esc_ui 自己处理（淡出后 queue_free），
## 本单例靠 is_instance_valid 挡住重复打开（含淡出中）。

const ESC_UI: PackedScene = preload('res://global_singleton/esc_ui.tscn')

var _esc_ui: CanvasLayer = null

func _ready() -> void:
	# 树暂停时本单例照常可收输入（PAUSABLE 的 Ui 收不到暂停期的输入也没关系：
	# 菜单开着时不需要打开器动作，关闭由 esc_ui 自己接管）
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	shrink_view()


const SHRINK_SHADER: Shader = preload('res://shaders/shrink_view.gdshader')

func shrink_view():
	# 原版灰边效果：全屏面具不涂色，而是挂屏幕采样着色器——把下层画面
	# 整体居中缩小（四周各缩 60px），空出来的边框填灰。用的是屏幕纹理，
	# 所以下层画什么（地图/控制台/沉思界面）都会被一并缩进内框
	var view = add_mask('play_view', Color(1.0, 1.0, 1.0, 1.0))
	var mat := ShaderMaterial.new()
	mat.shader = SHRINK_SHADER
	view.material = mat


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed('沉思') or GameData.int_debug:
		return
	if GameData.player_dead:
		return    # 死亡流程中不允许开沉思菜单（死亡选择界面自己管选项）
	if is_instance_valid(_esc_ui):
		return    # 已打开（含淡出中），本次按下交给 esc_ui 去关闭
	var player: Item = GameData.base_map.Items.find_child('player', true, false)
	_esc_ui = ESC_UI.instantiate()
	get_child(0).add_child(_esc_ui)
	if player:
		_esc_ui.can_push = player.allow_push_ability
		_esc_ui.can_delete = player.allow_delete_ability
		_esc_ui.can_split = player.allow_split_ability
		_esc_ui.reload_ability_hint()

const command_debug_object = preload("res://ui/debug/command_debug.tscn")



func start_debug_mode(pro):
	GameData.int_debug = true
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 128
	# 调试器是屏幕空间 UI，不能被世界相机带着走（同遮罩问题）
	layer.follow_viewport_enabled = false
	var debug = command_debug_object.instantiate()
	add_child(layer)
	layer.add_child(debug)
	debug.start(pro)
	GameData.stop = true

var mask: Dictionary[String, ColorRect] = {}

## 添加一个全局遮罩层
func add_mask(maskname: String, color: Color) -> ColorRect:
	if mask.has(maskname):
		mask[maskname].get_parent().queue_free()
	var rect = ColorRect.new()
	mask[maskname] = rect
	var lay: CanvasLayer = CanvasLayer.new()
	lay.layer = 50
	# 遮罩必须固定在屏幕上（不跟随世界相机）：shrink_view 这类着色器用
	# SCREEN_TEXTURE 采样再重画边框，一旦跟着相机走，相机离开原点遮罩就
	# 跑出屏幕，四周灰边整块消失/错位（走出地图时最明显）。
	lay.follow_viewport_enabled = false
	add_child(lay)
	lay.add_child(rect)
	rect.color = color
	rect.size = get_viewport().get_visible_rect().size
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

## 移除一个全局遮罩层
func sub_mask(maskname: String) -> bool:
	if mask.has(maskname):
		mask[maskname].get_parent().queue_free()
		mask.erase(maskname)
	else:
		return false
	return true


# ---------- 调试控制台（debug 模式专属） ----------

const DEBUG_CONSOLE: PackedScene = preload('res://ui/debug/debug_console.tscn')

var _console: Control = null

func _process(_delta: float) -> void:
	# 按"控制台"（F2）切换开/关——不开"按住"模式（按住显示松开释放改成切换式）。
	# 任何情况下都可用（玩家也允许开）——只是 debug 模式才额外落日志文件；
	# LoggerSink 常驻缓冲，晚开控制台也能看到之前打过的行
	if Input.is_action_just_pressed('控制台'):
		if _console == null:
			_console = DEBUG_CONSOLE.instantiate()
			get_child(0).add_child(_console)   # layer=100 的常驻 CanvasLayer
		else:
			_console.queue_free()
			_console = null
