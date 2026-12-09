extends MarginContainer

const code_block = preload("res://ui/debug/code_block.tscn")

const var_block = preload("res://ui/debug/var_block.tscn")

## 指令块高度（和 code_block.tscn custom_minimum_size 一致）
const BLOCK_H: float = 35.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# jump_line 需要填满 HBoxContainer 的垂直高度才能画完整的线
	var jl: Control = $code/HBoxContainer/jump_line
	jl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 注入 ScrollContainer 引用，jump_line 每帧轮询滚动位置自己重绘
	# （Godot 4 ScrollContainer 没有 scroll_changed 信号）
	jl.scroll_ref = $code/HBoxContainer/PanelContainer/ScrollContainer

## 把 VBoxContainer spacing 加进去算真实的每块纵向间距
func _get_code_y() -> float:
	var vbox: VBoxContainer = $code/HBoxContainer/PanelContainer/ScrollContainer/commands
	return BLOCK_H + vbox.get_theme_constant('separation', 'VBoxContainer')

var process: Dictionary = {}

@onready
var varlist: Node = $vars/MarginContainer/ScrollContainer/varlist

var valid: bool = true:
	set(val):
		valid = val
		if not valid:
			$set_val_expand.visible = false
		$"code/HBoxContainer/op/调试器失效".visible = not valid
		$code/HBoxContainer/op/Next.disabled = not valid
		$code/HBoxContainer/op/press_run.disabled = not valid
		$code/HBoxContainer/op/slow_press_run.disabled = not valid
		reload_vars({})

func start(pro: Dictionary):
	var commands = pro['code']
	var vars = pro['vars']
	var int_object: Item = pro['object']
	for i: int in range(commands.size()):
		var code: Dictionary = commands[i]
		var c: PanelContainer = code_block.instantiate()
		var section = int_object.commands_data.find_key(i)
		if section == null:
			section = ''
		c.rip = i
		c.pro = pro
		c.path = "Rip: {0} [color=FFFF00]{1}[/color]".format([i, section.left(-4) + ':'])
		c.op = "{op} {args}".format({'op': code['op'], 'args': ", ".join(code['args'].map(func(x): return x.source if x is ExprProgram else str(x)))})
		$code/HBoxContainer/PanelContainer/ScrollContainer/commands.add_child(c)
		c.connect("copy", _on_code_copy)
		c.connect("expand", _on_code_expand)
	reload_vars(vars)
	process = pro
	# 初始常显跳转线 + code_y
	$code/HBoxContainer/jump_line.set_code_y(_get_code_y())
	$code/HBoxContainer/jump_line.set_code(pro['code'])

func reload_code(frame: Dictionary):
	## 清掉旧代码块，用 frame['code'] 重新渲染
	var commands_container = $code/HBoxContainer/PanelContainer/ScrollContainer/commands
	for node in commands_container.get_children():
		node.queue_free()
	var int_object: Item = frame['object']
	var commands = frame['code']
	for i: int in range(commands.size()):
		var code: Dictionary = commands[i]
		var c: PanelContainer = code_block.instantiate()
		var section = int_object.commands_data.find_key(i)
		if section == null:
			section = ''
		c.rip = i
		c.pro = frame
		c.path = "Rip: {0} [color=FFFF00]{1}[/color]".format([i, section.left(-4) + ':'])
		c.op = "{op} {args}".format({'op': code['op'], 'args': ", ".join(code['args'].map(func(x): return x.source if x is ExprProgram else str(x)))})
		commands_container.add_child(c)
		c.connect("copy", _on_code_copy)
		c.connect("expand", _on_code_expand)
	# 常显跳转线：根据新帧 code 重建，code_y 也刷新一下（虽然 reload_code 不影响它）
	$code/HBoxContainer/jump_line.set_code_y(_get_code_y())
	$code/HBoxContainer/jump_line.set_code(frame['code'])
	$code/HBoxContainer/jump_line.set_scroll_y(0.0)

func reload_vars(vars):
	var old_vals = {}
	var old_gvals = {}
	for node in varlist.get_children():
		if node.is_gvar:
			old_gvals[node.var_name] = node.val
		else:
			old_vals[node.var_name] = node.val
		node.queue_free()
	if valid:
		for v in vars:
			var ob = var_block.instantiate()
			ob.var_name = v
			ob.val = vars[v]
			ob.vars = vars
			varlist.add_child(ob)
			ob.connect("set_val", _on_vars_set)
			ob.connect("expand", _on_vars_expand)
			if old_vals.has(v) and old_vals[v] != vars[v]:
				ob.highlight()
	for v in GameData.vars:
		var ob = var_block.instantiate()
		ob.is_gvar = true
		ob.var_name = v
		ob.val = GameData.vars[v]
		ob.vars = GameData.vars
		varlist.add_child(ob)
		ob.connect("set_val", _on_vars_set)
		ob.connect("expand", _on_vars_expand)
		if old_gvals.has(v) and old_gvals[v] != GameData.vars[v]:
			ob.highlight()

func _open(text: String):
	var block = $code_block_expand
	var set_val = $set_val_expand
	if set_val.visible:
		set_val.visible = false
	block.visible = true
	block.get_node('VBoxContainer/TextEdit').text = text
	block.get_node('VBoxContainer/PanelContainer/title').text = text

func _set_val(this):
	var block = $code_block_expand
	var set_val = $set_val_expand
	if block.visible:
		block.visible = false
	set_val.visible = true
	$set_val_expand/VBoxContainer/PanelContainer/title.text = this.var_name
	$set_val_expand/VBoxContainer/TextEdit.text = str(this.val)
	set_is_gvar = this.is_gvar

func _on_code_copy(this):
	DisplayServer.clipboard_set(str(this.rip))
	this.get_node("op").text = '已复制地址✓'

func _on_code_expand(this):
	_open(this.op)

func _on_vars_set(this):
	_set_val(this)

func _on_vars_expand(this):
	_open(this.var_name + ': ' + str(this.val))

func _on_close_pressed() -> void:
	$code_block_expand.visible = false


func switch_code_menu(bol: bool):
	$code.visible = bol
	$display_code.visible = not bol

func _on_fold_pressed() -> void:
	switch_code_menu(false)


func _on_display_code_pressed() -> void:
	switch_code_menu(true)

var set_is_gvar: bool = false

func _on_set_val_yes_pressed() -> void:
	var var_name = $set_val_expand/VBoxContainer/PanelContainer/title.text
	var val = $set_val_expand/VBoxContainer/TextEdit.text
	# 一次性输入的表达式：临时编译成 ExprProgram 求值（RefCounted 用完自动回收，不进全局缓存）
	val = ExprProgram.compile(val).eval(process)
	if set_is_gvar:
		GameData.vars[var_name] = val
	else:
		process['vars'][var_name] = val
	$set_val_expand.visible = false
	reload_vars(process['vars'])


func _on_set_val_close_pressed() -> void:
	$set_val_expand.visible = false
	set_is_gvar = false


func _on_exit_pressed() -> void:
	GameData.int_debug = false
	GameData.stop = false
	$"..".queue_free()


func _on_next_pressed() -> void:
	var top_before_frame = GameData.interpreter._top_of(process)
	var before_pc: int = top_before_frame['pc']

	GameData.stop = false
	var result = GameData.interpreter.debug_step(process, process['object'])
	if not result['ok']:
		valid = false
		GameData.stop = true
		return

	var top = result['top']
	var transition = result['transition']

	if transition == 'blocking':
		# 阻塞指令：debug_step 已经把下一条替换成 int3 并关掉 stop/int_debug，
		# 这里直接关掉自己。游戏自然跑到 int3 时 command_int3 会重新开面板
		valid = false
		$"..".queue_free()
		return

	GameData.stop = true

	if transition == 'call':
		reload_code(top)
		reload_vars(top['vars'])
	elif transition == 'return':
		reload_code(top)
		reload_vars(top['vars'])
	elif transition == 'exit':
		# 根帧退出了，显示最后状态但禁用 Next
		reload_code(top)
		reload_vars(top['vars'])
		valid = false
	else:
		reload_vars(top['vars'])

	var scroll_container = $code/HBoxContainer/PanelContainer/ScrollContainer
	$code/HBoxContainer/jump_line.set_scroll_y(scroll_container.get_v_scroll_bar().value)
	if transition == 'same':
		$code/HBoxContainer/jump_line.step_line(before_pc, top['pc'])

	process = GameData.interpreter._root_of(process)



var press_run: bool = false
func _on_press_run_button_down() -> void:
	press_run = true



func _on_press_run_button_up() -> void:
	press_run = false


var ti: int = 0
func _physics_process(delta: float) -> void:
	if slow_press_run:
		if ti < 3:
			ti += 1
			return
		else:
			ti = 0
			_on_next_pressed()
	elif press_run:
		_on_next_pressed()
		ti = 0
	elif overrunning:
		for i in range(10):
			if not valid or not overrunning:
				break
			_on_next_pressed()
		ti = 0

var slow_press_run: bool = false
func _on_slow_press_run_button_down() -> void:
	slow_press_run = true


func _on_slow_press_run_button_up() -> void:
	slow_press_run = false

var overrunning: bool = false
func _on_overrunning_button_down() -> void:
	overrunning = true


func _on_overrunning_button_up() -> void:
	overrunning = false
