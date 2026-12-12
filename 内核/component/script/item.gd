class_name Item
extends Node2D

# 地图实例，在地图生成物件时初始化
var system:BaseMap = null

const block_w:int = 60

func init_item_data(
	textc,
	posc,
	text_colorc,
	rect_opacityc,
	opacityc,
	can_pushc,
	can_deletec,
	can_splitc,
	allow_push_abilityc,
	allow_delete_abilityc,
	allow_split_abilityc,
	command_listc,
	fusion_tablec,
	layerc,
	tagsc,
	tilt_effectc,
	animationc,
	levelc,
	show_direction_markerc,
	footstepsc
) -> bool:
	var b = true
	if textc is String:
		text = textc
	else:
		printerr("error: text属性类型错误")
		b = false
	if posc is Vector2i:
		pos = posc
	else:
		printerr("error: pos属性格式或类型错误")
		b = false
	if text_colorc is String and Color.html_is_valid(text_colorc):
		text_color = Color(text_colorc)
	elif text_colorc is Color:
		# Color 入参直接当最终显示色（如拆字继承来源物件）
		text_color = text_colorc
	else:
		printerr("error: text_color属性格式或类型错误")
		b = false
	if rect_opacityc is float:
		rect_opacity = rect_opacityc
	else:
		printerr("error: rect_opacity属性类型错误")
		b = false
	if opacityc is float:
		opacity = opacityc
	else:
		printerr("error: opacity属性类型错误")
		b = false
	if can_pushc is bool:
		can_push = can_pushc
	else:
		printerr("error: can_push属性类型错误")
		b = false
	if can_deletec is bool:
		can_delete = can_deletec
	else:
		printerr("error: can_delete属性类型错误")
		b = false
	if can_splitc is bool:
		can_split = can_splitc
	else:
		printerr("error: can_split属性类型错误")
		b = false
	if allow_push_abilityc is bool:
		allow_push_ability = allow_push_abilityc
	else:
		printerr("error: allow_push_abilityc属性类型错误")
		b = false
	if allow_delete_abilityc is bool:
		allow_delete_ability = allow_delete_abilityc
	else:
		printerr("error: allow_delete_ability属性类型错误")
		b = false
	if allow_split_abilityc is bool:
		allow_split_ability = allow_split_abilityc
	else:
		printerr("error: allow_split_ability属性类型错误")
		b = false
	if command_listc is String:
		command_list = command_listc
	else:
		printerr("error: command_list属性类型错误")
		b = false
	if fusion_tablec is String:
		fusion_table = fusion_tablec
	else:
		printerr("error: fusion_table属性类型错误")
		b = false
	if layerc is String:
		var l = 0
		match layerc:
			"back":
				l = -1
			"mid":
				l = 0
			"front":
				l = 1
		layer = l
	elif layerc is int:
		# int 入参（-1/0/1）用于运行时继承（如拆字继承来源物件的图层）
		layer = layerc
	if tagsc is Array or tagsc is PackedStringArray:
		tags = tagsc
	else:
		printerr("error: tags属性格式或类型错误")
		b = false
	if tilt_effectc is bool:
		tilt_effect = tilt_effectc
	else:
		printerr("error: tilt_effect属性类型错误")
		b = false
	if animationc is bool:
		animation = animationc
	else:
		printerr("error: animation属性类型错误")
		b = false
	if levelc is int or levelc is float:
		level = levelc
	else:
		printerr("error: level属性类型错误")
		b = false
	if show_direction_markerc is bool:
		show_direction_marker = show_direction_markerc
	else:
		printerr("error: show_direction_marker属性类型错误")
		b = false
	if footstepsc is bool:
		footsteps = footstepsc
	else:
		printerr("error: footsteps属性类型错误")
		b = false
	return b

@onready
var text_draw: Item_draw = $SubViewport/offset/draw

@export_multiline()
var text: String = '':
	set(val):
		text = val
		rebuild_collider()
		_set_text(val)
		_reload_anim(val)
		if text_draw:
			text_draw.redraw(text, text_color, rect_opacity, $SubViewport)
# 物件字面

@export
var pos: Vector2i = Vector2i(0, 0):
	set(val):
		pos = val
		position = val * block_w
		rebuild_collider()
# 物件名义上位置

@export
var offset = Vector2(0, 0):
	set(val):
		offset = val
		if effect:
			effect.position = -Vector2(block_w, block_w) + offset

@export
var text_scale: Vector2 = Vector2(1.0, 1.0):
	set(val):
		text_scale = val
		if effect:
			effect.scale = text_scale

@export
var text_rot: float = 0.0:
	set(val):
		text_rot = val
		if effect:
			effect.rotation_degrees = text_rot


var footsteps: bool = false

var collider: Dictionary[Vector2i, bool] = {}
# 该物件的碰撞数据

var text_dict: Dictionary[Vector2i, String] = {}
# 该物件的字面数据

var collider_rect2: Rect2i = Rect2i(0, 0, 0, 0):
	set(val):
		collider_rect2 = val
# 该物件的范围边界，方便计算物件与物件间碰撞

@export
var collider_switch: bool = true
# 物件是否检查碰撞

@export
## 物件最终显示色。亮度不乘在这里——GameData.brightness 现在是 Ui 的全屏
## 半透明黑遮罩，乘进颜色只会让「改档位前已经存在的物件」不跟着变暗
var text_color: Color = GameData.default_text_color:
	set(val):
		text_color = val
		if text_draw:
			text_draw.redraw(text, text_color, rect_opacity, $SubViewport)
		if mask:
			for node in mask:
				node.self_modulate = text_color
		if animation_ob:
			animation_ob.self_modulate = text_color
# 文本颜色

@export
var rect_opacity: float = 1.0
# 背景不透明度

@export
var opacity: float = 1.0:
	set(val):
		opacity = val
		modulate.a = opacity
# 不透明度

@export var can_push: bool = false
@export var can_delete: bool = false
@export var can_split: bool = false

@export var allow_push_ability: bool = false
@export var allow_delete_ability: bool = false
@export var allow_split_ability: bool = false

@export_multiline()
var command_list: String = ''
# 该物件承载的指令序列

# commands数据
var commands_data: Dictionary = {
	'on_call_pos': -1,
	'on_start_pos': -1,
	'on_check_pos': -1,
	'on_touch_pos': -1,
	'on_p_touch_pos': -1,
	'on_unpack_pos': -1,
	'on_pack_pos': -1,
	'on_fusion_pos': -1,
	'on_delete_pos': -1,
	'on_push_pos': -1,
	'on_split_pos': -1,
	'on_player_move_pos': -1,
	'on_tick_pos': -1,
	'on_init_pos': -1,
	'on_open_esc_pos': -1,
	'on_close_esc_pos': -1,
	'on_switch_lang_pos': -1,
	'on_kill_pos': -1,
	'funcs': {},
	'code': []
}

const event_list: PackedStringArray = [
	'on_call',
	'on_start',
	'on_check',
	'on_touch',
	'on_p_touch',
	'on_unpack',
	'on_pack',
	'on_fusion',
	'on_delete',
	'on_push',
	'on_split',
	'on_player_move',
	'on_tick',
	'on_init',
	'on_open_esc',
	'on_close_esc',
	'on_switch_lang',
	'on_kill'
]

func _ready() -> void:
	rebuild_collider()
	GameData.tick_event.connect(_tick)

func compile(code: String) -> Array:
	# 编译产物：只包含真指令，伪指令在编译期展开
	var result: Array = []
	# 块栈：if / while / for
	var blocks: Array = []

	# 每次编译重置所有事件入口，未声明的段保持 -1
	for e in event_list:
		commands_data[e + '_pos'] = -1
	commands_data['funcs'] = {}
	# 函数调用语法糖的待回填列表：{idx, name, raw_args}
	var pending_calls: Array = []
	# 每次编译独立计数：for_in 展开时按 3 个一组分配 for_temp_N
	var for_temp_counter: int = 0

	var lines: PackedStringArray = _split_logical_lines(code)
	for raw_line in lines:
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue

		# 事件段头，例如 on_call:
		if line.ends_with(':'):
			var header: String = line.substr(0, line.length() - 1).strip_edges()
			if _is_identifier(header):
				if header in event_list:
					commands_data[header + '_pos'] = result.size()
					# 注册表事件段：编译时登记，触发端遍历注册表而非全图扫描
					if header in ['on_tick', 'on_player_move', 'on_unpack', 'on_pack',
							'on_fusion', 'on_open_esc', 'on_close_esc', 'on_switch_lang']:
						var list: Array[Item]
						match header:
							'on_tick':
								list = GameData.interpreter.on_tick_item_list
							'on_player_move':
								list = GameData.interpreter.on_player_move_item_list
							'on_unpack':
								list = GameData.interpreter.on_unpack_item_list
							'on_pack':
								list = GameData.interpreter.on_pack_item_list
							'on_fusion':
								list = GameData.interpreter.on_fusion_item_list
							'on_open_esc':
								list = GameData.interpreter.on_open_esc_item_list
							'on_close_esc':
								list = GameData.interpreter.on_close_esc_item_list
							'on_switch_lang':
								list = GameData.interpreter.on_switch_lang_item_list
						# 去重：同一物件可能被地图加载和 create_item 各编译一次
						if not list.has(self):
							list.append(self)
				else:
					printerr("compile error: 未知事件段 " + header)
				continue

		# 函数调用语法糖 Name(args) → call_jmp（地址和形参映射在编译末尾统一回填，支持前向引用）
		if _is_func_call(line):
			var call_paren: int = line.find('(')
			var call_name: String = line.substr(0, call_paren).strip_edges()
			var call_body: String = line.substr(call_paren + 1, line.length() - call_paren - 2)
			var raw_args: Array = []
			if not call_body.strip_edges().is_empty():
				for a in _split_top_level(call_body, ','):
					raw_args.append(a.strip_edges())
			result.append({'op': 'call_jmp', 'args': [-1, {}]})
			pending_calls.append({'idx': result.size() - 1, 'name': call_name, 'raw_args': raw_args})
			continue

		# 第一个空白前是 op，后面按逗号切参数
		var split_at: int = -1
		for i in line.length():
			var ch: String = line[i]
			if ch == ' ' or ch == '\t':
				split_at = i
				break
		var op: String
		var arg_text: String
		if split_at == -1:
			op = line
			arg_text = ''
		else:
			op = line.substr(0, split_at).strip_edges()
			arg_text = line.substr(split_at + 1).strip_edges()

		# 中文指令自动替换：查解释器的中英对照表（command_name_cn），
		# 中文指令名/控制关键字直接换成英文等价指令，之后走正常编译路径。
		# 中文键精确匹配，无大小写问题；表里没有的按原样保留（含未知指令报错）
		if GameData.interpreter != null and GameData.interpreter.command_name_cn.has(op):
			op = GameData.interpreter.command_name_cn[op]

		var args: Array = _parse_args(arg_text)

		match op.to_lower():
			'if_then':
				var cond_if: String = str(args[0]) if args.size() > 0 else '(false)'
				var jf_pos: int = result.size()
				result.append({'op': 'if_jmp', 'args': [ExprProgram.compile(cond_if), -1]})
				blocks.append({
					'type': 'if',
					'jf': jf_pos,
					'end_jmp': -1,
					'has_else': false
				})
			'else':
				if blocks.is_empty() or blocks.back()['type'] != 'if' or blocks.back()['has_else']:
					printerr("compile error: else 没有匹配的 if_then")
					continue
				var if_block: Dictionary = blocks.back()
				if_block['has_else'] = true
				result.append({'op': 'jmp', 'args': [-1]})
				if_block['end_jmp'] = result.size() - 1
				# 条件为假时跳到 else 分支起点（紧跟在这条 jmp 之后）
				result[if_block['jf']]['args'][1] = result.size()
			'end':
				if blocks.is_empty():
					printerr("compile error: end 没有匹配的块")
					continue
				var block: Dictionary = blocks.pop_back()
				match block['type']:
					'if':
						if block['end_jmp'] >= 0:
							result[block['end_jmp']]['args'][0] = result.size()
						else:
							result[block['jf']]['args'][1] = result.size()
					'while':
						result.append({'op': 'jmp', 'args': [block['start']]})
						var exit_while: int = result.size()
						result[block['jf']]['args'][1] = exit_while
						for bidx in block['breaks']:
							result[bidx]['args'][0] = exit_while
					'for':
						var step_pos: int = result.size()
						for cidx in block['continues']:
							result[cidx]['args'][0] = step_pos
						result.append({
							'op': 'var',
							'args': [ExprProgram.compile(block['name']), ExprProgram.compile('(' + block['name'] + '+' + block['step'] + ')')]
						})
						result.append({'op': 'jmp', 'args': [block['start']]})
						var exit_for: int = result.size()
						result[block['jf']]['args'][1] = exit_for
						for fidx in block['breaks']:
							result[fidx]['args'][0] = exit_for
					'for_in':
						# continue 跳到递增步
						var inc_pos: int = result.size()
						for cidx in block['continues']:
							result[cidx]['args'][0] = inc_pos
						# for_temp_X+2 = for_temp_X+2 + 1
						result.append({'op': 'var', 'args': [
							ExprProgram.compile(block['idx_var']),
							ExprProgram.compile('(' + block['idx_var'] + ' + 1)'),
						]})
						# 回跳循环头
						result.append({'op': 'jmp', 'args': [block['start']]})
						# 回填 if_jmp 的目标地址 = 循环尾（下一条指令）
						var exit_fi: int = result.size()
						result[block['jf']]['args'][1] = exit_fi
						for fidx in block['breaks']:
							result[fidx]['args'][0] = exit_fi
					'func':
						# 函数体末尾自动补一条无参 ret，防止执行流从函数尾部漏出
						result.append({'op': 'ret', 'args': []})
						# 回填定义点的 jmp，跳过整个函数体
						result[block['skip_jmp']]['args'][0] = result.size()
			'while':
				var cond_while: String = str(args[0]) if args.size() > 0 else '(false)'
				var start_while: int = result.size()
				result.append({'op': 'if_jmp', 'args': [ExprProgram.compile(cond_while), -1]})
				blocks.append({
					'type': 'while',
					'start': start_while,
					'jf': start_while,
					'breaks': []
				})
			'for':
				# 新语法：for 变量, 条件, 步长（变量自动初始化为 0）
				# 兼容：  for 变量, 初值, 条件, 步长
				var f_var: String
				var f_init: String
				var f_cond: String
				var f_step: String
				if args.size() >= 4:
					f_var = str(args[0])
					f_init = str(args[1])
					f_cond = str(args[2])
					f_step = str(args[3])
				elif args.size() == 3:
					f_var = str(args[0])
					f_cond = str(args[1])
					f_step = str(args[2])
					f_init = '0'
				else:
					printerr("compile error: for 需要 变量, 条件, 步长（或 变量, 初值, 条件, 步长）")
					f_var = 'i'
					f_cond = '(false)'
					f_step = '1'
					f_init = '0'
				result.append({'op': 'var', 'args': [ExprProgram.compile(f_var), ExprProgram.compile(f_init)]})
				var start_for: int = result.size()
				result.append({
					'op': 'if_jmp',
					'args': [ExprProgram.compile(f_cond), -1]
				})
				blocks.append({
					'type': 'for',
					'start': start_for,
					'jf': start_for,
					'breaks': [],
					'continues': [],
					'name': f_var,
					'step': f_step
				})
			'for_in':
				if args.size() < 2:
					printerr("compile error: for_in 需要 存值变量, 迭代对象 [, 索引变量]")
					continue
				var fi_val: String = str(args[0])
				var fi_iter: Variant = args[1]   # 可能是数组字面量 / 变量名 / 表达式
				var fi_idx: String = str(args[2]) if args.size() > 2 else ''

				var base: int = for_temp_counter
				for_temp_counter += 3
				var t_list: String = 'for_temp_' + str(base)
				var t_len: String = 'for_temp_' + str(base + 1)
				var t_idx: String = 'for_temp_' + str(base + 2)

				# 1) 可迭代对象 → 数组
				result.append({'op': 'iteration_list', 'args': [
					ExprProgram.compile(t_list),
					ExprProgram.compile(fi_iter),
				]})
				# 2) 长度
				result.append({'op': 'len', 'args': [
					ExprProgram.compile(t_len),
					ExprProgram.compile(t_list),
				]})
				# 3) 下标初始化
				result.append({'op': 'var', 'args': [
					ExprProgram.compile(t_idx),
					ExprProgram.compile('0'),
				]})
				# 4) 循环头：继续条件 idx < len，条件为假即跳到 end
				var start_fi: int = result.size()
				result.append({'op': 'if_jmp', 'args': [
					ExprProgram.compile(t_idx + ' < ' + t_len),
					-1,
				]})
				# 5) 循环体之前先把当前元素 / 索引灌进用户变量
				result.append({'op': 'get', 'args': [
					ExprProgram.compile(fi_val),
					ExprProgram.compile(t_idx),
					ExprProgram.compile(t_list),
				]})
				if not fi_idx.is_empty():
					result.append({'op': 'var', 'args': [
						ExprProgram.compile(fi_idx),
						ExprProgram.compile(t_idx),
					]})
				# 6) 压块栈，break/continue 会回填到此处（end 段）
				blocks.append({
					'type': 'for_in',
					'start': start_fi,
					'jf': start_fi,
					'breaks': [],
					'continues': [],
					'idx_var': t_idx,
				})
			'func':
				# func Name(x, y) 定义函数：记录入口与形参表，函数体编入 code；
				# 定义点插一条 jmp 跳过函数体，防止正常执行流误入
				var fname: String
				var fparams: Array = []
				var fp: int = arg_text.find('(')
				if fp >= 0:
					fname = arg_text.substr(0, fp).strip_edges()
					var fclose: int = arg_text.rfind(')')
					var pbody: String = arg_text.substr(fp + 1, fclose - fp - 1) if fclose > fp else ''
					for p in _split_top_level(pbody, ','):
						var pn: String = p.strip_edges()
						if not pn.is_empty():
							fparams.append(pn)
				else:
					fname = arg_text.strip_edges()
				if not _is_identifier(fname):
					printerr("compile error: func 函数名非法 " + fname)
					continue
				if commands_data['funcs'].has(fname):
					printerr("compile error: 函数重复定义 " + fname)
					continue
				for pn in fparams:
					if not _is_identifier(pn):
						printerr("compile error: func 形参名非法 " + pn)
				var skip_jmp: int = result.size()
				result.append({'op': 'jmp', 'args': [-1]})
				commands_data['funcs'][fname] = {'pos': result.size(), 'params': fparams}
				blocks.append({'type': 'func', 'name': fname, 'skip_jmp': skip_jmp})
			'break':
				var brk_loop: Variant = _nearest_loop(blocks)
				if brk_loop == null:
					printerr("compile error: break 不在循环内")
					continue
				result.append({'op': 'jmp', 'args': [-1]})
				brk_loop['breaks'].append(result.size() - 1)
			'continue':
				var cont_loop: Variant = _nearest_loop(blocks)
				if cont_loop == null:
					printerr("compile error: continue 不在循环内")
					continue
				if cont_loop['type'] == 'while':
					result.append({'op': 'jmp', 'args': [cont_loop['start']]})
				else:
					result.append({'op': 'jmp', 'args': [-1]})
					cont_loop['continues'].append(result.size() - 1)
			_:
				# 预编译：所有参数统一包装成 ExprProgram（栈式指令序列），
				# 运行期 get_args 直接 eval；变量名/方向/函数名等取原文的参数走 ExprProgram.source
				var compiled_args: Array = []
				for a in args:
					compiled_args.append(ExprProgram.compile(a))
				result.append({'op': op, 'args': compiled_args})

	if not blocks.is_empty():
		printerr("compile error: 有 %d 个未闭合的块" % blocks.size())

	# 回填函数调用：入口地址 + 形参名→实参表达式的字典（值留作表达式字符串，运行时逐个求值）
	for pc_item in pending_calls:
		var call_name: String = pc_item['name']
		if not commands_data['funcs'].has(call_name):
			printerr("compile error: 调用了未定义的函数 " + call_name)
			continue
		var f: Dictionary = commands_data['funcs'][call_name]
		var raws: Array = pc_item['raw_args']
		var dict: Dictionary = {}
		for i in min(raws.size(), f['params'].size()):
			dict[f['params'][i]] = raws[i]
		result[pc_item['idx']]['args'] = [f['pos'], dict]

	commands_data['code'] = result
	return result

## 把物理行合并成逻辑行：支持跨行的 []/{} 和行尾逗号续行
func _split_logical_lines(code: String) -> PackedStringArray:
	var result := PackedStringArray()
	var buffer: String = ''
	var scan_pos: int = 0
	var depth: int = 0
	var quote: String = ''
	var escaped: bool = false
	for raw_line in code.split('\n'):
		var line: String = _strip_comment(raw_line)
		if buffer.is_empty():
			buffer = line
		else:
			buffer += '\n' + line
		while scan_pos < buffer.length():
			var ch: String = buffer[scan_pos]
			scan_pos += 1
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
			elif ch in '([{':
				depth += 1
			elif ch in ')]}':
				depth -= 1
		var trimmed: String = buffer.strip_edges()
		if depth <= 0 and quote == '' and not trimmed.ends_with(','):
			if not trimmed.is_empty():
				result.append(buffer)
			buffer = ''
			scan_pos = 0
			depth = 0
			quote = ''
			escaped = false
	if not buffer.strip_edges().is_empty():
		result.append(buffer)
	return result

## 去掉行内注释，字符串里的 # 保留
func _strip_comment(line: String) -> String:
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

## 按分隔符切分，忽略字符串和 () [] {} 内部的字符
func _split_top_level(text: String, sep: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var buf: String = ''
	var quote: String = ''
	var escaped: bool = false
	var depth: int = 0
	for i in text.length():
		var ch: String = text[i]
		if escaped:
			buf += ch
			escaped = false
			continue
		if quote != '':
			if ch == '\\':
				escaped = true
			elif ch == quote:
				quote = ''
			buf += ch
			continue
		if ch == '"' or ch == "'":
			quote = ch
			buf += ch
			continue
		if ch in '([{':
			depth += 1
		elif ch in ')]}':
			depth -= 1
		if ch == sep and depth == 0:
			parts.append(buf)
			buf = ''
			continue
		buf += ch
	parts.append(buf)
	return parts

## 判断 [] / {} 是否把整个 token 包住
func _is_wrapped(text: String, open_ch: String, close_ch: String) -> bool:
	if text.length() < 2 or not text.begins_with(open_ch) or not text.ends_with(close_ch):
		return false
	var quote: String = ''
	var escaped: bool = false
	var depth: int = 0
	for i in text.length():
		var ch: String = text[i]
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
			continue
		if ch == open_ch:
			depth += 1
		elif ch == close_ch:
			depth -= 1
			if depth == 0 and i != text.length() - 1:
				return false
	return depth == 0

## 编译期只预解析数组/字典字面量；其余参数原样保留，交给运行期表达式解析
func _parse_value(token: String) -> Variant:
	var t: String = token.strip_edges()
	if _is_wrapped(t, '[', ']') or _is_wrapped(t, '{', '}'):
		var json := JSON.new()
		if json.parse(t) == OK and (json.data is Array or json.data is Dictionary):
			return json.data
		return t
	if _is_quoted(t):
		return _normalize_quoted(t.substr(1, t.length() - 2))
	return t

## 判断 token 是否整段被一对引号包住（'a' / "a"）
func _is_quoted(text: String) -> bool:
	if text.length() < 2:
		return false
	var quote: String = text[0]
	if quote != '"' and quote != "'":
		return false
	var escaped: bool = false
	for i in range(1, text.length()):
		var ch: String = text[i]
		if escaped:
			escaped = false
			continue
		if ch == '\\':
			escaped = true
			continue
		if ch == quote:
			return i == text.length() - 1
	return false

## 把字符串字面量统一成双引号形式，转义字符转为本体
func _normalize_quoted(body: String) -> String:
	var value: String = _unescape_body(body)
	var out: String = '"'
	for j in value.length():
		var c: String = value[j]
		if c == '\\':
			out += '\\\\'
		elif c == '"':
			out += '\\"'
		else:
			out += c
	out += '"'
	return out

## 把转义字符转为本体
func _unescape_body(body: String) -> String:
	var value: String = ''
	var i: int = 0
	while i < body.length():
		var ch: String = body[i]
		if ch == '\\' and i + 1 < body.length():
			match body[i + 1]:
				'n':
					value += '\n'
				't':
					value += '\t'
				'r':
					value += '\r'
				'"':
					value += '"'
				"'":
					value += "'"
				'\\':
					value += '\\'
				_:
					value += body[i + 1]
			i += 2
		else:
			value += ch
			i += 1
	return value

## 按顶层逗号切参数
func _parse_args(text: String) -> Array:
	var args: Array = []
	if text.strip_edges().is_empty():
		return args
	for part in _split_top_level(text, ','):
		if part.strip_edges().is_empty():
			continue
		args.append(_parse_value(part))
	return args

## 找最近一层可用的循环块
func _nearest_loop(blocks: Array) -> Variant:
	for i in range(blocks.size() - 1, -1, -1):
		var t: String = blocks[i]['type']
		if t == 'while' or t == 'for' or t == 'for_in':
			return blocks[i]
	return null

## 事件段名必须是标识符
func _is_identifier(text: String) -> bool:
	if text.is_empty():
		return false
	for i in text.length():
		var ch: String = text[i]
		var is_digit: bool = ch >= '0' and ch <= '9'
		var is_alpha: bool = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z')
		if not (is_alpha or is_digit or ch == '_'):
			return false
	return true

## 判断一行是否是函数调用语法糖 Name(...)：标识符后紧跟括号，
## 且该标识符不是伪指令关键字或已注册的真指令（避免把 type (expr) 之类误判为调用）
func _is_func_call(line: String) -> bool:
	var paren: int = line.find('(')
	if paren <= 0 or not line.ends_with(')'):
		return false
	var name: String = line.substr(0, paren).strip_edges()
	if not _is_identifier(name):
		return false
	var lower: String = name.to_lower()
	if lower in ['if_then', 'else', 'end', 'while', 'for', 'break', 'continue', 'func']:
		return false
	if GameData.interpreter.command_args_num.has('command_' + lower):
		return false
	return true


# 物件的图层位置
enum layer_enum {
	back = -1,
	mid = 0,
	front = 1
}

@onready
var layer:layer_enum = layer_enum.mid:
	set(val):
		layer = val
		z_index = layer*2000 + level
		rebuild_collider()

## 重新构建碰撞体
func rebuild_collider():
	collider.clear()
	text_dict.clear()
	var xy: Vector2i = Vector2i.ZERO
	var x_max: int = 0
	var y_max: int = 0
	var oldch := '?'
	for ch in text:
		if ch == '＿':
			xy.x += 1
			oldch = ch
			continue
		if ch in '&\n':
			xy.y += 1
			if xy.x > x_max:
				x_max = xy.x
			if xy.y > y_max:
				y_max = xy.y
			xy.x = 0
			oldch = '\n'
			continue
		if layer == layer_enum.mid:
			collider[xy] = true
		text_dict[xy] = ch
		oldch = ch
		xy.x += 1
	if xy.x > x_max:
		x_max = xy.x
	if xy.y > y_max:
		y_max = xy.y
	if oldch in '\n&':
		y_max -= 1
	collider_rect2 = Rect2i(pos, Vector2i(x_max, y_max+1))

var face: GameData.direction = GameData.direction.up
var moveing: int = 0
## 进行中的移动/跳跃补间。cancel_move 必须能把它停掉，
## 否则瞬移（打字机插入物件、tp 等）后补间会继续把 position 拽回旧目标
var _move_tween: Tween = null

## 融合表：本物件作为主动字时的私有规则（一行一条，格式见 BaseMap.parse_fusion_rules）。
## 结果字面留空表示只播放融合特效、不改字。首次使用时解析并缓存。
@export
var fusion_table: String = '':
	set(val):
		fusion_table = val
		_fusion_table_parsed = false

var _fusion_rules: Dictionary = {}
var _fusion_table_parsed: bool = false

## 取得解析后的融合规则：键 = 前方单个字，值 = 结果字面（可为空）
func get_fusion_rules() -> Dictionary:
	if not _fusion_table_parsed and system != null:
		_fusion_table_parsed = true
		_fusion_rules = system.parse_fusion_rules(fusion_table)
	return _fusion_rules

## —— 融合状态 ——
## 站在融合字上时：字面换成结果字、颜色锁定为原版的纯黄色；
## 离开（pos 变化）或融合结果为空时自动还原为第一次融合前的字面与颜色。
const FUSION_GOLD: Color = Color(1.0, 1.0, 0.0)

var _fusion_active: bool = false
var _fusion_origin_text: String = ''
var _fusion_origin_color: Color = Color.WHITE
var _fusion_anchor: Vector2i = Vector2i.ZERO
var _fusion_base_scale: Vector2 = Vector2.ONE
var _fusion_leave_tween: Tween = null

## 融合动画播放期间隐藏背景块（rect_opacity → 0），动画节点退出时恢复旧值。
## owner 标记防重入：旧动画被掐掉、新动画接管的瞬间，旧动画的退出不应把
## 背景恢复掉（否则新动画一整段都顶着背景播）——只有当前 owner 才负责恢复。
var _fusion_bg_owner: Node = null
var _fusion_bg_orig: float = 1.0
var _fusion_bg_tween: Tween = null

func hide_bg_for_fusion(fx: Node) -> void:
	if _fusion_bg_owner == null:
		_fusion_bg_orig = rect_opacity
	_fusion_bg_owner = fx
	rect_opacity = 0.0
	_redraw_rect()

## 动画失败兜底：没进入融合状态就还原时用（瞬间，不算"出来"）
func restore_bg_after_fusion(fx: Node) -> void:
	if _fusion_bg_owner != fx:
		return
	_fusion_bg_owner = null
	_fusion_bg_tween_stop()
	rect_opacity = _fusion_bg_orig
	_redraw_rect()

## 物件退出融合状态（从目标字变回原字那一瞬间）：
## 先把背景不透明度置 0（字面刚还原，此刻不该有背景），再 tween 恢复旧值。
func fade_in_bg_after_fusion() -> void:
	_fusion_bg_tween_stop()
	var to: float = _fusion_bg_orig
	_fusion_bg_owner = null
	rect_opacity = 0.0
	_redraw_rect()
	if is_equal_approx(0.0, to):
		return
	_fusion_bg_tween = create_tween()
	_fusion_bg_tween.tween_method(func(v: float):
		rect_opacity = v
		_redraw_rect()
	, 0.0, to, 0.25)

func _fusion_bg_tween_stop() -> void:
	if _fusion_bg_tween != null and _fusion_bg_tween.is_valid():
		_fusion_bg_tween.kill()
	_fusion_bg_tween = null

func _redraw_rect() -> void:
	if text_draw:
		text_draw.redraw(text, text_color, rect_opacity, $SubViewport)

## 进入（或重入）融合状态：首次记下原字面/原颜色/原缩放，然后切到结果字并锁定黄色
func enter_fusion_state(result: String) -> void:
	if _fusion_leave_tween != null and _fusion_leave_tween.is_valid():
		_fusion_leave_tween.kill()
		_reset_effect_layer_scale()
	if not _fusion_active:
		_fusion_active = true
		_fusion_origin_text = text
		_fusion_origin_color = text_color
		_fusion_base_scale = scale
	_fusion_anchor = pos
	text = result
	_set_effective_text_color(FUSION_GOLD)

## 退出融合状态：字面立即还原；颜色 0.25s 渐变回原色；
## 同时沿离开方向做原版 out_ 的 0.85 / 1.15 回弹。
## 回弹缩 effect_layer（Control 的 pivot_offset 放在贴图中心），
## 这样以字面中心为轴心，也不会和移动动画抢 Item.position。
func leave_fusion_state() -> void:
	if not _fusion_active:
		return
	_fusion_active = false
	# 退出融合 = 物件离开目标格、与底层物件无交集 → 这时背景淡入恢复
	fade_in_bg_after_fusion()
	text = _fusion_origin_text

	var delta := pos - _fusion_anchor
	var along_x := absi(delta.x) >= absi(delta.y)
	var squash := Vector2(0.85, 1.15) if along_x else Vector2(1.15, 0.85)

	if _fusion_leave_tween != null and _fusion_leave_tween.is_valid():
		_fusion_leave_tween.kill()
	_fusion_leave_tween = create_tween()
	_fusion_leave_tween.set_parallel(true)
	_fusion_leave_tween.tween_method(
		func(c: Color): _set_effective_text_color(c),
		text_color, _fusion_origin_color, 0.25
	)
	var t = text_scale
	text_scale = squash
	_fusion_leave_tween.tween_property(self, 'text_scale', t, 0.25)

## 清掉离开回弹留下的缩放
func _reset_effect_layer_scale() -> void:
	var layer := get_node_or_null('effect_layer') as TextureRect
	if layer:
		layer.scale = Vector2.ONE

## 重入融合起跳前先闪回原字面（原版离开字里时露出玩家本体的效果）
func begin_fusion_hop() -> void:
	if _fusion_active:
		text = _fusion_origin_text
		_set_effective_text_color(_fusion_origin_color)

## 按"最终显示色"赋值
func _set_effective_text_color(c: Color) -> void:
	text_color = c

@export
var move_ticknum = 3
# 本次 move 是否触发了合字/融合（push 用它跳过推击特效与 on_push）
var packed_this_move: bool = false


var pull_s = null            # 拉拽状态：{'target': Item, 'eff': 锁扣特效, 'line': 连接线, 'direction': 被拉物件相对自己的方向}
var pulled_by: Item = null   # 拉着自己的物件（在被拉物件身上）
var _pull_following := false # 本次移动是拖拽跟随：放行被拉物件的移动封锁

## 拉拽：连接 d 方向的邻居物件。之后自己移动时被拉物件拖尾跟随
## （本物件位移完成它才动，跟进补进自己让出的旧格）；
## 垂直于拉拽方向的移动会强制断开连接。
## 不可拉：自己正在拉别人 / 正被别人拉、对方正在拉别人 / 已被别人拉。
func pull(d:GameData.direction) -> bool:
	if not allow_push_ability or text.length() > 1 or pull_s or pulled_by or moveing >= GameData._tick_:
		return false
	var target: Item = system.get_neighbor_item(self, d)
	if target == null or target == self or target.pull_s or target.pulled_by \
			or target.moveing >= GameData._tick_ or not target.can_push \
			or target.layer != layer_enum.mid:   # 推拉只操作 mid 层物件
		return false
	var ov: Vector2i = system.get_direction_vec2i(d)
	# 连接点 = 自身前缘与目标最近格的交界中点（世界像素），转到目标局部坐标
	var joint: Vector2 = position + Vector2(30, 30) \
			- target.position
	var pull_node = GameData.animation_object['pull'].instantiate()
	pull_node.play(&'lock')
	target.add_child(pull_node)
	pull_node.z_index = 4095
	pull_node.position = joint
	match d:                      # 锁扣朝向随拉拽方向旋转，与 push 特效一致
		GameData.direction.up:
			pull_node.rotation = deg_to_rad(90)
		GameData.direction.down:
			pull_node.rotation = deg_to_rad(-90)
		GameData.direction.left:
			pull_node.rotation = 0
		GameData.direction.right:
			pull_node.rotation = deg_to_rad(180)
	pull_s = {
		'target': target,
		'eff': pull_node,
		'line': _pull_make_line(target, ov),
		'direction': d
	}
	target.pulled_by = self
	Sound.play("dulr/pull/lock/pull_grab")
	return true

## 取消拉拽：清双侧状态、删连接线，锁扣特效播 un_lock 后自毁
func unpull() -> bool:
	if pull_s == null:
		return false
	var t: Item = pull_s['target']
	var eff = pull_s['eff']
	var line = pull_s['line']
	pull_s = null
	if is_instance_valid(t):
		t.pulled_by = null
	if is_instance_valid(line):
		line.queue_free()
	if is_instance_valid(eff):
		eff.play(&'un_lock')
		Sound.play("dulr/pull/lock/pull_ungrab")
		eff.animation_finished.connect(eff.queue_free, CONNECT_ONE_SHOT)
	return true

## 旧名兼容
func depull():
	unpull()

## 黄色连接线：挂在被拉物件下，动态元件——每帧按拉拽者表面到物件表面的
## 实际距离重画（拖拽间隙期线拉开、贴近后收拢）。
## 物件表面点 = 连接格朝玩家的边中点，连接瞬间格对齐时算一次定死
## （拉拽期间相对方位不变，该点在目标局部坐标系里恒定）；
## 拉拽者表面随其 position 动画在 _draw 里实时取。
func _pull_make_line(target:Item, ov:Vector2i) -> Node2D:
	var line := Node2D.new()
	line.set_script(load('res://component/animation/script/pull_line.gd'))
	line.z_index = 4094
	target.add_child(line)
	line.puller = self
	line.target = target
	line.axis = Vector2(ov)
	line.surface_local = Vector2(pos + ov - target.pos) * block_w \
			+ Vector2(30, 30) - Vector2(ov) * block_w * 0.5
	line.queue_redraw()
	return line

## 拉拽跟随：主物件本体移动成功后调用（四个常规移动分支各挂一次）。
## 移动方向垂直于拉拽轴 → 连接强制断开（本物件照常走，被拉物件原地留下）；
## 远离被拉物件方向 → 等本体位移动画播完，被拉物件才拖尾跟进；
## 跟进失败（被挡、或它推字顶替了位移）→ 连接强制断开。
func _pull_after_move(d:GameData.direction, tween:Tween) -> void:
	var t: Item = pull_s['target']
	var ov: Vector2i = system.get_direction_vec2i(pull_s['direction'])
	var mv: Vector2i = system.get_direction_vec2i(d)
	if ov.x * mv.x + ov.y * mv.y == 0:   # Vector2i 没有 dot()，手动点积判垂直
		unpull()             # 垂直于拉拽方向：强制断开
		return
	if ov == mv:
		return               # 朝被拉物件方向走：正常会被碰撞挡住，保险起见不跟随
	if tween != null:
		await tween.finished # 本物件走完它才动
	if not is_instance_valid(t) or t.pulled_by != self:
		pull_s = null
		return
	while is_instance_valid(t) and t.moveing >= GameData._tick_:
		await GameData.tick_event   # 目标自身冷却未结束：等它走完再跟随，防止误判"没跟上"
	if not is_instance_valid(t) or t.pulled_by != self:
		pull_s = null
		return
	var before: Vector2i = t.pos
	t._pull_following = true
	var w: bool = t.wait
	t.wait = false
	Sound.play_random("dulr/pull/move/")
	await t.move(d)
	if not is_instance_valid(t):
		pull_s = null        # 跟随途中被删：静默清状态
		return
	t.wait = w
	t._pull_following = false
	if t.pos == before:
		unpull()             # 没跟上：强制断开

## 推击：遍历自身每个实心格，把该格前方邻居物件沿 d 推走（多目标）。
## 前方格仍被自身 AABB 覆盖的是推击方向的内部点，跳过；
## 目标须在推点处有实字（AABB 命中但该格是 ＿ 空心的不算撞上）。
## 任一目标推成功即整次成功；每个被推走的物件各自触发 on_push，
## 并在离它中心最近的推点各放一次推击特效。
func push(d:GameData.direction) -> bool:
	if not allow_push_ability or pull_s:
		return false
	var offset: Vector2i = system.get_direction_vec2i(d)
	var targets: Array[Item] = []
	var hit_cells := {}          # Item -> 离目标中心最近的推点（局部格坐标）
	for vec in collider:
		if not collider[vec]:
			continue
		var front: Vector2i = pos + vec + offset
		# 只跳过推点仍是自己"实心格"的情况；空心格不算自身占位
		if collider.get(vec + offset, false):
			continue
		# 推拉只操作 mid 层物件
		var t: Item = system.get_item(front)
		if t != null and t != self and t.can_push \
				and t.layer == layer_enum.mid \
				and system.get_text(t, front) and not targets.has(t):
			targets.append(t)
			hit_cells[t] = vec + offset
		elif hit_cells.has(t):
			# 同一目标被多个格子命中，保留离它 AABB 中心最近的推点
			var center: Vector2 = Vector2(t.pos - pos) \
					+ Vector2(t.collider_rect2.size - Vector2i.ONE) * 0.5
			if Vector2(vec + offset).distance_squared_to(center) \
					< Vector2(hit_cells[t]).distance_squared_to(center):
				hit_cells[t] = vec + offset
	if targets.is_empty():
		return false
	var any := false
	var pushed := false
	for t in targets:
		var move_tick_c = t.move_ticknum
		var mv = t.moveing          # 快照判据：目标冷却期内 move() 早退不动，旧 moveing 也 >= _tick_
		t.move_ticknum = move_ticknum
		t.move(d)
		t.move_ticknum = move_tick_c
		if t.moveing != mv:
			any = true
			# 合字成功时不再叠推击特效和 on_push
			if not t.packed_this_move:
				pushed = true
				t.execute("on_push")
				_play_push_effect(d, hit_cells[t])
	if not any:
		return false
	if pushed:
		Sound.play_random('dulr/push/')
	return true

## 融合探测：看前方格子里的字（必须在更低的 z 层），命中自己的私有融合表
## 就播放融合动画（优先于合字）。融合只改自己字面并跳到那一格，对方不变。
func _try_fusion_next(d: GameData.direction) -> bool:
	var offset: Vector2i = system.get_direction_vec2i(d)
	var checked: Array[Item] = []
	for vec2 in collider:
		if not collider[vec2]:
			continue
		var cell: Vector2i = pos + vec2 + offset
		var t: Item = system.get_item(cell)
		if t == null or t == self or t.name == 'player' or checked.has(t):
			continue
		checked.append(t)
		# 只能融合更低 z 层的字，自己才能叠在它上面
		if t.z_index >= z_index:
			continue
		# 取那一格上的单字（多字物件按格子拆开匹配）
		var ch: String = system.get_text(t, cell)
		if ch.is_empty():
			continue
		var data: Dictionary = GameData.base_map.get_fusion_data(self, ch)
		if data.is_empty():
			continue
		if GameData.base_map.start_fusion(self, t, d, cell, data['to_text']):
			packed_this_move = true
			# 原版融合演出 0.5s，期间锁住移动
			moveing = maxi(moveing, GameData._tick_ + 10)
			return true
	return false

## 合字探测：以自身为 front，按方向找相邻的 next，命中拼字规则就播放合字动画
func _try_pack_next(d: GameData.direction) -> bool:
	var offset: Vector2i = system.get_direction_vec2i(d)
	var checked: Array[Item] = []
	for vec2 in collider:
		if not collider[vec2]:
			continue
		var t: Item = system.get_item(pos + vec2 + offset)
		if t == null or t == self or t.name == 'player' or checked.has(t):
			continue
		checked.append(t)
		if t.moveing >= GameData._tick_:
			continue
		var to_text: String = GameData.base_map.get_pack_data(self, t)
		if to_text.is_empty():
			continue
		if GameData.base_map.start_pack(self, t, d, to_text):
			packed_this_move = true
			return true
	return false

## 推击特效：放在局部格 cell 的中心（节点 position 即 pos*block_w，
## 故局部格中心 = 格偏移 * block_w + 半格）
func _play_push_effect(d:GameData.direction, cell:Vector2i) -> void:
	var push_eff: Node2D = GameData.animation_object['push'].instantiate()
	match d:
		GameData.direction.up:
			push_eff.rotation = deg_to_rad(-90)
		GameData.direction.down:
			push_eff.rotation = deg_to_rad(90)
		GameData.direction.left:
			push_eff.rotation = deg_to_rad(180)
		GameData.direction.right:
			push_eff.rotation = 0
	add_child(push_eff)
	push_eff.position = Vector2(cell * block_w) + Vector2(30, 30)


func _move_footsteps():
	var id = system.plot_material.get(pos, 'none')
	id = system.plot_type[id]
	Sound.play_random(id)
	step_wait = randi_range(5, 6)



var step_wait: int = 0

## 挤压可推判定：can_push 为 true，或玩家（name == 'player' 始终可被挤压）。
## 挤压链每一环都过这个判定；不可推的物件不移动、也不把挤压传给前方。
func is_squeezable() -> bool:
	return can_push or name == 'player'

## 挤压流动（对齐原版 been_squeezed_when_overlap，像水一样填满空间）：
## 与 move() 完全独立：不触发推击 / 合字 / 融合等副作用，动画自己播。
## 自己不可推（见 is_squeezable）则根本不动——叠起来总比乱推好。
## 不搞"沿 d 一条直线递归、一环失败整链回滚"：优先沿 desire_dir，其余按
## 原版 下→上→右→左，先把整片空间里的空位填上（有空间就流），没有空位
## 再尝试挤开相邻的可推物件（不可推的不传播）；四周都走不通才原地不动。
func squeeze_shift(desire_dir: int = -1, chain = null) -> bool:
	if system == null or not is_squeezable():
		return false
	if chain == null:
		chain = []
	if chain.has(self):
		return false
	chain.append(self)

	var dirs: Array = []
	if desire_dir >= 0 and desire_dir <= 3:
		dirs.append(desire_dir)
	for d in [GameData.direction.down, GameData.direction.up,
			GameData.direction.right, GameData.direction.left]:
		if not dirs.has(d):
			dirs.append(d)

	# 阶段1：有空间就流——任意方向空位（含多格物件中间的空心格）直接落位
	for d in dirs:
		var cell: Vector2i = pos + system.get_direction_vec2i(d)
		if not _squeeze_in_bound(cell):
			continue
		var occ: Item = system.get_item(cell)
		if occ == null or occ == self or not system.get_collider(occ, cell):
			_squeeze_move_to(cell, d)
			return true

	# 阶段2：没有空位，挤开相邻可推物件（递归，不可推的不传播）
	for d in dirs:
		var cell: Vector2i = pos + system.get_direction_vec2i(d)
		if not _squeeze_in_bound(cell):
			continue
		var occ: Item = system.get_item(cell)
		if occ == null or occ == self or not system.get_collider(occ, cell):
			continue
		if not occ.is_squeezable():
			continue
		if occ.squeeze_shift(d, chain):
			_squeeze_move_to(cell, d)
			return true

	# 阶段3：四周都走不通 → 留在原地
	return false

## 格位是否在图内（0..size 含端点，与原版 is_in_bound 对齐）
func _squeeze_in_bound(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 \
			and cell.x <= system.size.x and cell.y <= system.size.y

## 挤压落位：逻辑坐标先更新，视觉从原位滑过去（与 move 的约定一致）
func _squeeze_move_to(cell: Vector2i, d: int) -> void:
	var from: Vector2 = position
	pos = cell
	position = from
	moveing = maxi(moveing, GameData._tick_ + move_ticknum)
	_play_squeeze_anim(Vector2(system.get_direction_vec2i(d)), from)

## 被挤让位：优先沿被推走的方向（priority_dir）继续退；优先方向被堵了
## 再往垂直于它的旁边看（横向轴 下→上，纵向轴 右→左，与原版侧向顺序一致）。
## 只走空格，不去挤别的物件——避免撞回刚拆出的两半。
# priority_dir 传 -1 时退回原版顺序 下→上→右→左
func squeeze_out_of_way(priority_dir: int = -1) -> bool:
	if system == null:
		return false
	var dirs: Array = []
	if priority_dir == GameData.direction.left or priority_dir == GameData.direction.right:
		dirs = [priority_dir, GameData.direction.down, GameData.direction.up]
	elif priority_dir == GameData.direction.up or priority_dir == GameData.direction.down:
		dirs = [priority_dir, GameData.direction.right, GameData.direction.left]
	else:
		dirs = [GameData.direction.down, GameData.direction.up,
				GameData.direction.right, GameData.direction.left]
	for d in dirs:
		if system.get_item(pos + system.get_direction_vec2i(d)) == null:
			return squeeze_shift(d)
	return false

## 挤压动画：沿运动轴压到 0.8、垂直拉到 1.2，边挤边滑，0.2s 回弹。
## 缩放落在 effect_layer 上（pivot 居中），不动 Item.position 以免和滑行打架。
func _play_squeeze_anim(vec: Vector2, from: Vector2) -> void:
	var t = text_scale
	text_scale = Vector2(0.8, 1.2) if vec.x != 0.0 else Vector2(1.2, 0.8)
	var ts := create_tween()
	ts.tween_property(self, 'text_scale', t, 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw := create_tween()
	tw.tween_property(self, 'position', from + vec * Item.block_w, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():pos = pos)

func move(d:GameData.direction):
	if wait or GameData.base_map.wait:
		return
	if is_shaking:
		return true
	if pulled_by != null and not _pull_following:
		return true          # 被拉物件不能自己走，只能被拖着走
	if face != d:
		show_direction(d)
	face = d
	if moveing >= GameData._tick_:
		return true
	# 拉拽约束：被拉物件还在动，必须等它移动完成才可继续移动
	if pull_s and is_instance_valid(pull_s['target']) \
			and pull_s['target'].moveing >= GameData._tick_:
		return true
	packed_this_move = false
	var end_tick = GameData._tick_ + move_ticknum
	# 融合 / 合字：前方命中规则时不再推动，直接播放动画。
	# 融合优先：主动字自己的 fusion_table 命中时不再查全局拼字表。
	if _try_fusion_next(d) or (name != 'player' and _try_pack_next(d)):
		# 保留动画设置的长冷却，避免被本次移动的短冷却覆盖
		moveing = maxi(moveing, end_tick)
		return false
	if push(d):
		moveing = end_tick
		while GameData.is_tick_before(end_tick):
			await GameData.tick_event
		return false
	# 触碰触发：前方格有物件（撞上了）——收集去重后触发【对方】的 on_touch，
	# 语义对齐原版 check_event_trigger_touch：被触碰的物件 start_event。
	# ＿ 空心格不算触碰面；对方脚本运行中（含 next_call 排队）不重入
	var touched_list: Array[Item] = []
	for vec2 in collider:
		if not collider[vec2]:
			continue
		var touched: Item = system.get_item(pos + vec2 + system.get_direction_vec2i(d))
		if touched != null and touched != self \
				and not GameData.interpreter._is_object_running(touched) \
				and not touched_list.has(touched):
			touched_list.append(touched)
	for t in touched_list:
		t.execute('on_touch')
		# 玩家撞到我 → 额外触发玩家专属事件（其他物件挤/推/移动撞到我，只触发 on_touch）
		if self.name == 'player':
			t.execute('on_p_touch')
	pos = pos
	match d:
		GameData.direction.up:
			if not collider_switch or (system.collision_detection(self, d) and system.border_wall(self, d)):
				var p = position
				pos.y -= 1
				position = p
				var time: float = move_ticknum*GameData.tick_interval
				var move_tween: Tween = create_tween()
				_move_tween = move_tween
				move_tween.tween_property(self, "position", Vector2(position.x, position.y-block_w), time*0.95)
				moveing = end_tick
				_moveing(d)
				if footsteps and step_wait <= 0:
					_move_footsteps()
				if pull_s:
					await _pull_after_move(d, move_tween)
			else:
				return true
		GameData.direction.down:
			if not collider_switch or (system.collision_detection(self, d) and system.border_wall(self, d)):
				var p = position
				pos.y += 1
				position = p
				var time: float = move_ticknum*GameData.tick_interval
				var move_tween: Tween = create_tween()
				_move_tween = move_tween
				move_tween.tween_property(self, "position", Vector2(position.x, position.y+block_w), time*0.95)
				moveing = end_tick
				_moveing(d)
				if footsteps and step_wait <= 0:
					_move_footsteps()
				if pull_s:
					await _pull_after_move(d, move_tween)
			else:
				return true
		GameData.direction.left:
			if not collider_switch or (system.collision_detection(self, d) and system.border_wall(self, d)):
				var p = position
				pos.x -= 1
				position = p
				var time: float = move_ticknum*GameData.tick_interval
				var move_tween: Tween = create_tween()
				_move_tween = move_tween
				move_tween.tween_property(self, "position", Vector2(position.x-block_w, position.y), time*0.95)
				moveing = end_tick
				_moveing(d)
				if footsteps and step_wait <= 0:
					_move_footsteps()
				if pull_s:
					await _pull_after_move(d, move_tween)
			else:
				return true
		GameData.direction.right:
			if not collider_switch or (system.collision_detection(self, d) and system.border_wall(self, d)):
				var p = position
				pos.x += 1
				position = p
				var time: float = move_ticknum*GameData.tick_interval
				var move_tween: Tween = create_tween()
				_move_tween = move_tween
				move_tween.tween_property(self, "position", Vector2(position.x+block_w, position.y), time*0.95)
				moveing = end_tick
				_moveing(d)
				if footsteps and step_wait <= 0:
					_move_footsteps()
				if pull_s:
					await _pull_after_move(d, move_tween)
			else:
				return true


func cancel_move():
	moveing = 0
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null


## 跳跃（原版另类移动）：无视碰撞与边界，格坐标直接加上位移——
## 不占中间格、不检查通行，一步落到落点；渲染走抛物线弧。
## 朝向取主轴方向；跳跃期间 moveing 置冷却，落定前不能再动。
## 参数公式沿用原版：jump_peak = 10 + 距离 - 速度，时长 = peak*2 物理帧，
## 顶点高度 = peak²/200 格（speed 换算成重做版的 move_ticknum）。
func jump(delta: Vector2i) -> void:
	unpull()
	if delta == Vector2i.ZERO:
		# 原地跳一下（叮提示用）：不改 pos，只做一次抛物线视觉弹跳
		_jump_in_place()
		return
	if abs(delta.x) >= abs(delta.y):
		var d: GameData.direction = GameData.direction.right if delta.x > 0 \
				else GameData.direction.left
		show_direction(d)
		face = d
	else:
		var d: GameData.direction = GameData.direction.down if delta.y > 0 \
				else GameData.direction.up
		show_direction(d)
		face = d
	var distance: int = int(round(Vector2(delta).length()))
	var peak: float = maxf(2.0, 10.0 + distance - move_ticknum)
	var time: float = peak * 2.0 / 60.0
	var height: float = peak * peak / 200.0 * block_w
	var start := position
	var end := start + Vector2(delta) * block_w
	pos += delta
	moveing = GameData._tick_ + int(ceil(time / GameData.tick_interval))
	var jump_tween := create_tween()
	_move_tween = jump_tween
	jump_tween.tween_method(func(u: float) -> void:
		position = start.lerp(end, u) - Vector2(0.0, 4.0 * height * u * (1.0 - u))
	, 0.0, 1.0, time)


## 原地跳一下（原版 event_end_hint_jump）：不改 pos，字面沿 y 上抛再落回。
## 原版是 0.1s 上 + 0.1s 下、抬 30px；这里沿用 jump 的抛物线公式（高度/时长同量级）。
func _jump_in_place() -> void:
	var start := position
	var height: float = 30.0
	var time: float = 0.2
	moveing = maxi(moveing, GameData._tick_ + int(ceil(time / GameData.tick_interval)))
	var tw := create_tween()
	_move_tween = tw
	tw.tween_method(func(u: float) -> void:
		position = start - Vector2(0.0, 4.0 * height * u * (1.0 - u))
	, 0.0, 1.0, time)


## 跳到指定格（原版 jump_to_point）
func jump_to(target: Vector2i) -> void:
	jump(target - pos)


## 随机方向跳一格（原版 jump_random）
func jump_random() -> void:
	var dirs := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	jump(dirs[randi() % 4])


## 寻路前进（BFS）：从当前位置走到 target 格。
## 行走期间拉起物件自身的 wait 开关挡住其他来源的移动指令，到达后恢复原状；
## 走完可选触发 call_item 的 on_call 事件，可选回调 done（解释器靠它放行阻塞帧）。
## 每步走成后不直接取下一段，而是重新寻路——路上有物件动了也能跟着改道；
## 目标不可达（被永久占住等）时走到离目标最近的可达格收尾（原版式兜底）；
## 单步被挡时等一拍重试（协程内等待，不占解释器时间片）。
func goto(target: Vector2i, call_item: Item = null, done: Callable = Callable()) -> bool:
	var old_wait: bool = self.wait
	self.wait = true
	var dirs: Array = [
		GameData.direction.up, GameData.direction.down,
		GameData.direction.left, GameData.direction.right
	]
	while pos != target:
		var path: Array = _goto_find_path(target, dirs)
		if path.is_empty():
			break                # 连起点都已是最近可达点：无路可走，就地收尾
		var mv: int = moveing          # 走成一步 moveing 必然被刷新，被挡则原值不动
		var w: bool = self.wait
		self.wait = false    # move() 入口检查 wait，临时放行自己（无论参数如何都要放，序列里也靠这个）
		await move(path[0])
		self.wait = w
		if moveing == mv:
			await GameData.tick_event   # 该步被挡：等一拍重新寻路
	self.wait = old_wait
	if call_item != null and is_instance_valid(call_item):
		call_item.execute("on_call")
	goto_frame = null
	if done.is_valid():
		done.call()
	return true

## goto 阻塞解释器帧时挂进来的帧引用；物件被删时在 _exit_tree 里放行，否则帧永远卡住
var goto_frame: Variant = null

func _exit_tree() -> void:
	if goto_frame != null:
		goto_frame['goto_busy'] = false
		goto_frame = null
	# 拉拽清理：任一侧被删都解开对方，避免悬空引用；
	# 锁扣特效与连线是被拉物件的子节点，随其回收
	if pull_s != null:
		var pt: Item = pull_s['target']
		var eff = pull_s.get('eff')
		var line = pull_s.get('line')
		pull_s = null
		if is_instance_valid(eff):
			eff.queue_free()
		if is_instance_valid(line):
			line.queue_free()
		if is_instance_valid(pt):
			pt.pulled_by = null
	if pulled_by != null:
		var pb: Item = pulled_by
		pulled_by = null
		if is_instance_valid(pb) and pb.pull_s != null \
				and pb.pull_s.get('target') == self:
			pb.pull_s = null
	# 注册表清理：物件被删/换图时移出广播事件列表，
	# 否则触发端遍历时访问已释放对象直接报错
	if GameData.interpreter != null:
		GameData.interpreter.on_tick_item_list.erase(self)
		GameData.interpreter.on_player_move_item_list.erase(self)
		GameData.interpreter.on_unpack_item_list.erase(self)
		GameData.interpreter.on_pack_item_list.erase(self)
		GameData.interpreter.on_fusion_item_list.erase(self)
		GameData.interpreter.on_open_esc_item_list.erase(self)
		GameData.interpreter.on_close_esc_item_list.erase(self)
		GameData.interpreter.on_switch_lang_item_list.erase(self)


## BFS 寻路：返回方向数组（GameData.direction）。
## 目标可达则返回到目标的路径；不可达则返回到**离目标最近的可达格**的路径
## （曼哈顿距离最小，同距取 BFS 先发现者）；连起点都已是最近点时返回空数组。
## 通行判定走 base_map.goto_passable（复用现有碰撞规则，模拟占位不真移动）
func _goto_find_path(target: Vector2i, dirs: Array) -> Array:
	var start: Vector2i = pos
	var came: Dictionary = {start: null}
	var queue: Array[Vector2i] = [start]
	var best: Vector2i = start                     # 离目标最近的可达格
	var best_d: int = abs(start.x - target.x) + abs(start.y - target.y)
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for d in dirs:
			var nxt: Vector2i = cur + GameData.base_map.get_direction_vec2i(d)
			if came.has(nxt):
				continue
			if not GameData.base_map.goto_passable(self, cur, d):
				continue
			came[nxt] = [cur, d]
			if nxt == target:
				return _goto_backtrack(start, nxt, came)
			var nd: int = abs(nxt.x - target.x) + abs(nxt.y - target.y)
			if nd < best_d:                        # 同距不更新，保留 BFS 先发现的
				best_d = nd
				best = nxt
			queue.append(nxt)
	if best == start:
		return []
	return _goto_backtrack(start, best, came)

## 沿 came 父指针回溯出 start→dst 的方向数组
func _goto_backtrack(start: Vector2i, dst: Vector2i, came: Dictionary) -> Array:
	var path: Array = []
	var k: Vector2i = dst
	while k != start:
		path.push_front(came[k][1])
		k = came[k][0]
	return path


# ---------------- 移动序列（不依赖脚本，物件自主按队列行走） ----------------
## 队列只给移动序列用（goto 指令走的是独立寻路，不入队）。
## 事件字典格式：{'command': '...', 'args': [...]}
##   move      args: ['up|down|left|right']   走一格（被挡自动等一拍重试）
##   goto      args: [[x, y]] 或 [Vector2i]   寻路到点
##   wait      args: [N]                      停 N 刻
##   rand_move args: []                       随机方向走一格（被挡等一拍换向重试）
##   call      args: [物件对象]               触发指定物件的 on_call 事件

@export_group("移动序列")
@export
var loop: bool = false
@export
var index: int = 0
@export
var running: bool = false

var move_events: Array = []

func _move_dir_from_name(s) -> GameData.direction:
	match s:
		'up':
			return GameData.direction.up
		'down':
			return GameData.direction.down
		'left':
			return GameData.direction.left
		'right':
			return GameData.direction.right
	return GameData.direction.up

func start_move() -> bool:
	if running:
		return false
	running = true
	index = 0
	_run_move_sequence()
	return true

func stop_move():
	running = false   # 当前事件走完即停，等待开关由收尾恢复

func _run_move_sequence() -> void:
	var old_wait: bool = self.wait
	self.wait = true       # 序列期间挡住外部移动，走完恢复
	while running:
		await GameData.tick_event   # 每个事件至少占一刻，保证 stop 能被看到且永不空转
		if not running:
			break
		if index >= move_events.size():
			if loop and not move_events.is_empty():
				index = 0
			else:
				break
		await _run_move_event(move_events[index])
		index += 1
	self.wait = old_wait
	running = false

func _run_move_event(ev) -> void:
	if not ev is Dictionary:
		return
	var args: Array = ev.get('args', [])
	if not args is Array:
		args = []
	match ev.get('command'):
		'move':
			var d = _move_dir_from_name(args[0] if args.size() > 0 else 'up')
			var mv: int = moveing
			var w: bool = self.wait
			self.wait = false      # 临时放行自己的 move()
			await move(d)
			self.wait = w
			if moveing == mv:
				await GameData.tick_event   # 被挡：等一拍，下轮循环重试同一步
		'goto':
			if args.size() > 0:
				var t = args[0]
				if t is Vector2i:
					await goto(t)
				elif t is Array and t.size() >= 2:
					await goto(Vector2i(int(t[0]), int(t[1])))
		'wait':
			var t: int = 1
			if args.size() > 0 and args[0] is int and args[0] >= 1:
				t = args[0]
			for i in t:
				await GameData.tick_event
		'rand_move':
			var dirs: Array = [
				GameData.direction.up, GameData.direction.down,
				GameData.direction.left, GameData.direction.right
			]
			var d = dirs[randi() % dirs.size()]
			var w: bool = self.wait
			self.wait = false
			await move(d)          # 被挡就原地不动，直接进下一个事件（原版语义，不重试）
			self.wait = w
		'call':
			if args.size() > 0 and args[0] is Item and is_instance_valid(args[0]):
				args[0].execute("on_call")
		_:
			pass   # 未知 command 静默跳过


## 物件震动（搬自原版 BaseCharacter.shake：正弦摆动 × 线性衰减包络，逐帧采样）
## 只抖显示层（effect_layer），逻辑坐标 pos 不动；震动期间 move() 入口被 is_shaking 拦截
var is_shaking: bool = false
var shake_tween: Tween = null
var shake_rest: Vector2 = Vector2.ZERO
var total_shake_frame: float = 0.0
var shake_distance: float = 10.0

func shake(tf: int, d) -> void:
	is_shaking = true
	total_shake_frame = float(tf)
	shake_distance = float(d)
	if shake_tween:
		shake_tween.kill()
	shake_rest = effect.position
	shake_tween = create_tween()
	shake_tween.tween_method(_shake_step, 0.0, float(tf), tf / 60.0)
	shake_tween.tween_callback(_shake_end)

func _shake_step(f: float) -> void:
	# 与原版 update_shake 同式：distance * sin(f) * 剩余进度
	effect.position = shake_rest + Vector2(
		shake_distance * sin(f) * (total_shake_frame - f) / total_shake_frame, 0.0)

func _shake_end() -> void:
	effect.position = shake_rest
	is_shaking = false
	shake_tween = null

@export
var tags: PackedStringArray = []

@export
var tilt_effect: bool = false

@export
var wait: bool = false

@export
var level: int = 0:
	set(val):
		level = min(max(val, 0), 2000)
		z_index = layer*2000 + level

@export
var animation: bool = true:
	set(val):
		animation = val
		_reload_anim(text)
		if text_draw:
			text_draw.queue_redraw()

@export
var show_direction_marker: bool = false

func has_tag(tag:String) -> bool:
	return tag in tags

## 无名物件判定：运行时动态生成的产物（拆字/合字 spawn 出来的）没显式赋名，
## 临时节点名只能是引擎自动改名 '@Item@N'。
## 合字/拆字回收源物件时靠它区分：无名=释放，有名=移到 (-10,-10) 保留待 '$' 引用
func is_anonymous() -> bool:
	return String(name).begins_with('@')

var stand: int = 0
var leisure_accumulate_tick: int = 0
var start_stand_tick: int = 20

func _tick(count:int) -> void:
	# 离开融合时的落点：pos 一旦变化就还原字面与颜色
	if _fusion_active and pos != _fusion_anchor:
		leave_fusion_state()
	step_wait -= 1
	if animation_ob:
		if stand > 0 and leisure_accumulate_tick > start_stand_tick:
			animation_ob.play(&'stand'+str(randi_range(1, stand)))
			leisure_accumulate_tick = 0
			start_stand_tick = randi_range(5, 40)
		if not animation_ob.is_playing():
			animation_ob.play(&'default')
			leisure_accumulate_tick += 1
		if animation_ob.animation != 'default' and animation_ob.is_playing():
			leisure_accumulate_tick = 0

func _set_text(val:String):
	return

var speed_table:Array[float] = [100.0 ,1.75, 1.5, 1.25, 1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1]

var tilt_tween: Tween

func _moveing(d:GameData.direction) -> void:
	if tilt_effect:
		if tilt_tween:
			tilt_tween.kill()
		tilt_tween = create_tween()
		var dr = randi_range(0, 1)
		var r = d == GameData.direction.right
		var l = d == GameData.direction.left
		if r:
			tilt_tween.tween_property($SubViewport/offset, "skew", 0.4, 0.1)
		elif l:
			tilt_tween.tween_property($SubViewport/offset, "skew", -0.4, 0.1)
		elif dr:
			tilt_tween.tween_property($SubViewport/offset, "skew", 0.4, 0.1)
		else:
			tilt_tween.tween_property($SubViewport/offset, "skew", -0.4, 0.1)
		tilt_tween.tween_property($SubViewport/offset, "skew", 0.0, 0.1)
	if animation and animation_ob:
		if animation_ob.sprite_frames.has_animation(&'move'):
			animation_ob.play(&'move',speed_table[move_ticknum] if move_ticknum < speed_table.size() else speed_table[-1])

var animation_ob: AnimatedSprite2D = null

var mask = null

func _reload_anim(val:String):
	if not is_inside_tree():
		await child_entered_tree
	if animation:
		if text_draw:
			text_draw.ban_list = []
		if animation_ob:
			animation_ob.queue_free()
			animation_ob = null
		if mask:
			for i in mask:
				i.queue_free()
			mask = null
		stand = 0
		if val == '我':
			animation_ob = GameData.animation_object['me'].instantiate()
			text_draw.ban_list = [Vector2i.ZERO]
		elif val == '人':
			animation_ob = GameData.animation_object['we'].instantiate()
			text_draw.ban_list = [Vector2i.ZERO]
		elif val == '艾':
			animation_ob = GameData.animation_object['ace'].instantiate()
			text_draw.ban_list = [Vector2i.ZERO]
		elif val == '克':
			animation_ob = GameData.animation_object['italic'].instantiate()
			text_draw.ban_list = [Vector2i.ZERO]
		elif val == '诗' or val == '詩':
			animation_ob = GameData.animation_object['poet'].instantiate()
			text_draw.ban_list = [Vector2i.ZERO]
		mask = reset_mask(GameData.animation_object['candle_sprite'], '火')
		mask.append_array(reset_mask(GameData.animation_object['tree'], '树樹'))
		mask.append_array(reset_mask(GameData.animation_object['stream'], '溪', 5))
		mask.append_array(reset_mask(GameData.animation_object['stove'], '炉爐'))
		mask.append_array(reset_mask(GameData.animation_object['clock'], '钟鐘'))
		mask.append_array(reset_mask(GameData.animation_object['laugh'], '笑'))
		mask.append_array(reset_mask(GameData.animation_object['love'], '爱愛'))
		if animation_ob:
			text_draw.add_child(animation_ob)
			if animation_ob.sprite_frames.has_animation(&'stand1'):
				stand += 1
			while animation_ob.sprite_frames.has_animation(&'stand'+str(stand)):
				stand += 1
			if not animation_ob.sprite_frames.has_animation(&'stand'+str(stand)):
				stand -= 1
		if mask:
			for i in mask:
				text_draw.add_child(i)


func reset_mask(node, txt, lev=0):
	var po = Vector2i.ZERO
	var list = []
	for ch in text:
		if ch == '＿':
			po.x += block_w
			continue
		if ch == '&' || ch == '\n':
			po.y += block_w
			po.x = 0
			continue
		if ch in txt:
			text_draw.ban_list.append(po)
			var n = node.instantiate()
			n.position = po + Vector2i(30, 30)
			n.self_modulate = text_color
			list.append(n)
			if lev != 0:
				n.play(str(randi_range(1, lev)))
		po.x += block_w
	return list

## 用户着色器与官方效果共用 effect_layer 的唯一材质槽，新着色器直接顶替旧着色器。
## shader_ref 只记录用户外置 shader；官方 cut / dissolve 接管后必须清掉该记录。
## 返回材质以便调用方继续设置 uniform 参数。
var _shader: Shader = null
var _shader_material: ShaderMaterial = null

func apply_shader(source) -> ShaderMaterial:
	var shader: Shader = null
	if source is ShaderMaterial:
		# .tres 材质可能带预配好的 uniform（如 noise_tex）；load() 返回共享资源，
		# 直接挂会多物件共用同一个 time 参数，必须 duplicate 成物件私有材质
		_shader = null
		_shader_material = source.duplicate()
		$effect_layer.material = _shader_material
		shader_ref = ''
		return _shader_material
	if source is Shader:
		shader = source
	elif source is String:
		if source.strip_edges().is_empty():
			clear_shader()
			return null
		if _shader == null:
			_shader = Shader.new()
		if _shader.code != source:
			_shader.code = source
		shader = _shader
	else:
		printerr('error: apply_shader 需要着色器代码字符串或 Shader 资源')
		return null
	if _shader_material == null:
		_shader_material = ShaderMaterial.new()
		$effect_layer.material = _shader_material
	_shader_material.shader = shader
	shader_ref = ''
	return _shader_material

## 移除 effect_layer 上当前唯一的着色器，不区分其来源。
func clear_shader() -> void:
	_shader = null
	_shader_material = null
	$effect_layer.material = null
	shader_ref = ''

enum delete_eff {
	none = 0,
	sword,
	dissolve,
	fade_out
}

var doomed_object: bool = false
var death_animation_progress: float = 0

@onready
var effect: TextureRect = $effect_layer



## 死亡动画的终局：脱离树 + 释放。由动画完成回调直接调用，
## 不经过 delete_self 的 doomed_object 防重入闸
func _finalize_delete() -> void:
	if get_parent():
		get_parent().remove_child(self)
	queue_free()

## on_kill 钩子是否已跑过（一个物件只跑一次）
var _on_kill_started := false

## 删除物件。有 on_kill 声明时先把钩子脚本排进解释器，**脚本整帧跑完**
## （含 wait / 打字机等阻塞）才真正执行删除动画；没有声明则原样立即删。
## 斩击的 can_delete 失败分支不算死亡，不触发钩子。
func delete_self(eff:delete_eff, args1=0) -> bool:
	if doomed_object:
		return true
	doomed_object = true
	if eff == delete_eff.sword and not can_delete:
		var fail_cut = GameData.animation_object['cut'].instantiate()
		fail_cut.play(&'nop')
		fail_cut.position = collider_rect2.size * block_w / 2.0
		fail_cut.scale += Vector2(collider_rect2.size) * 0.2
		add_child(fail_cut)
		var fail_tween = create_tween()
		fail_tween.tween_callback(fail_cut.queue_free).set_delay(0.8)
		Sound.play_random("sword/fail/")
		return false
	if not _on_kill_started and int(commands_data.get('on_kill_pos', -1)) >= 0:
		_on_kill_started = true
		var interp = GameData.interpreter
		if interp != null and is_instance_valid(interp):
			# 解释器帧结束回调 → 真正删除；帧被错误终止时也会走（不会卡住物件）
			interp.append(self, int(commands_data['on_kill_pos']), 0,
					func(): _perform_delete(eff, args1))
			return true
	_perform_delete(eff, args1)
	return true


## 真正的删除表现（原 delete_self 的 match 主体）
func _perform_delete(eff:delete_eff, args1=0) -> void:
	match eff:
		delete_eff.none:
			_finalize_delete()
		delete_eff.sword:
			var cut_material := apply_shader(GameData.cut)
			if cut_material:
				var rot = randi_range(10, 70)
				var cut = GameData.animation_object['cut'].instantiate()
				cut.rotation = deg_to_rad(rot)
				cut.play(&'cut')
				cut.position = collider_rect2.size * block_w / 2.0
				cut.scale += Vector2(collider_rect2.size) * 0.2
				add_child(cut)
				cut_material.set_shader_parameter("time", 0.0)
				cut_material.set_shader_parameter("degree", rot)
				var tween = create_tween()
				tween.tween_method(
					func(v: float): cut_material.set_shader_parameter("time", v),
					0.0, 1.0, 2.0
				).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
				tween.parallel().tween_property(effect, "position:x", -100.0, 2.0) \
					.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
				tween.parallel().tween_callback(cut.queue_free).set_delay(0.5)
				tween.parallel().tween_callback(_finalize_delete).set_delay(1.0)
				Sound.play_random("sword/swing/")
		delete_eff.dissolve:
			var dissolve_material := apply_shader(GameData.dissolve)
			if dissolve_material == null:
				_finalize_delete()
				return
			# args1 语义与 fade_out 一致：整数 tick，20 tick = 1.0 秒
			var time_sec: float = 0.05 * args1 if (args1 is int and args1 > 0) else 1.0
			dissolve_material.set_shader_parameter("time", 0.0)
			var dissolve_tween = create_tween()
			dissolve_tween.tween_method(
				func(v: float): dissolve_material.set_shader_parameter("time", v),
				0.0, 1.0, time_sec
			).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
			dissolve_tween.tween_callback(_finalize_delete)
		delete_eff.fade_out:
			var tween = create_tween()
			tween.tween_property(self, "opacity", 0.0, 0.05*args1) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
			tween.tween_callback(_finalize_delete)

@onready
var direction_marker = $direction_marker

var direction_tween: Tween = null

const DIR_ROT := {
	GameData.direction.up: deg_to_rad(-90.0),
	GameData.direction.down: deg_to_rad(90.0),
	GameData.direction.left: deg_to_rad(180.0),
	GameData.direction.right: deg_to_rad(0.0),
}

func show_direction(d:GameData.direction):
	if not show_direction_marker:
		return
	var po: Vector2 = Vector2.ZERO
	var si: Vector2 = collider_rect2.size * block_w
	var box: Rect2 = Rect2(po, si)
	var center = box.get_center()
	direction_marker.rotation = DIR_ROT[d]
	match d:
		GameData.direction.up:
			direction_marker.position = Vector2(center.x, box.position.y - block_w)
		GameData.direction.down:
			direction_marker.position = Vector2(center.x, box.end.y + block_w)
		GameData.direction.left:
			direction_marker.position = Vector2(box.position.x - block_w, center.y)
		GameData.direction.right:
			direction_marker.position = Vector2(box.end.x + block_w, center.y)
	direction_marker.modulate.a = 1.0
	if direction_tween:
		direction_tween.kill()
	direction_tween = create_tween()
	direction_tween.set_ease(Tween.EASE_OUT).tween_property(direction_marker, "modulate:a", 0.0, 0.2)


func execute(mode:String, delay:int = 0) -> bool:
	var label = commands_data.get(mode + '_pos')
	if label == null:
		printerr('error: 未定义的调用模式')
		return false
	if label < 0:
		return false
	GameData.interpreter.append(self, label, delay)
	return true


func immediately_execute(mode: String) -> bool:
	var label = commands_data.get(mode + '_pos')
	if label == null:
		printerr('error: 未定义的调用模式')
		return false
	if label < 0:
		return false
	var interpreter = GameData.interpreter
	interpreter.append(self, label, 0)
	interpreter.run_immediate(interpreter.schedule[-1])
	return true


func set_val(valname: String, val):
	var pro = GameData.interpreter
	for p in pro.schedule:
		if p['object'] == self:
			p['vars'][valname] = val

func call_map_method(method_name, args: Array, valname):
	var pro = GameData.interpreter
	for p in pro.schedule:
		if p['object'] == self:
			var retval = GameData.base_map.callv(method_name, args)
			p['vars'][valname] = retval


## —— 拆字（unpack）——

## 能否被拆：沿拆字轴判断（面向侧优先，挡死则反向）。
## 一侧"可拆"= 该侧外沿是空格，或占用者是玩家（可被挤压让位），
## 或占用者可推（实际连锁由 unpack 执行时再判定）。
## 不再要求"四邻必须有空格"——被固定字围住、但身后是玩家时也能拆。
func can_be_split(desire_dir: GameData.direction) -> bool:
	if system == null:
		return false
	return _split_side_available(desire_dir) \
			or _split_side_available(_opposite_dir(desire_dir))

## 某一侧外沿是否有可让位空间（逐字面格判定，不用 AABB）
func _split_side_available(d: GameData.direction) -> bool:
	var off: Vector2i = system.get_direction_vec2i(d)
	for cell: Vector2i in text_dict:
		if text_dict.has(cell + off):
			continue   # 仍是自己的字面格（内部点）
		var occ: Item = system.get_item(pos + cell + off)
		if occ == null or occ == self:
			return true
		if occ.name == 'player':
			return true   # 玩家可被 squeeze_shift 挤开
		if occ.can_push:
			return true   # 可推物件，实际能否连锁挤开交给 unpack
	return false

func _opposite_dir(d: GameData.direction) -> GameData.direction:
	match d:
		GameData.direction.up:
			return GameData.direction.down
		GameData.direction.down:
			return GameData.direction.up
		GameData.direction.left:
			return GameData.direction.right
		_:
			return GameData.direction.left

## 被拆（原版 been_split）：创建两半、动画由 unpack 动画脚本
## （component/script/unpack.gd start()）全权负责，本函数只负责现场交接：
## 挂规则供货值（to_text）、给朝向（desire_dir）、播拆字音。
## 原物件去向由动画脚本决定：无名（动态生成产物）→ 释放；有名 → 移到 (-10,-10) 保留待 '$' 引用。
## data = base_map.get_split_data 的归一化产物（event_name 已折成 '$名字'）
func been_split(desire_dir: GameData.direction, data: Array) -> void:
	if data.size() < 2:
		return
	if GameData.animation_object.has('unpack'):
		var fx = GameData.animation_object['unpack'].instantiate()
		GameData.base_map.add_child(fx)   # 挂地图——本物件马上退场，不能当 fx 的父级
		# fx 不设 position：它的 _draw 直接用物件的地图坐标画矩形，本地空间须与地图重合
		fx.from_target = self
		fx.to_text.assign(data)
		if fx.has_method('start'):
			fx.start(desire_dir)
	Sound.play('pack/unpack')
	# 本物件去向由 unpack.gd 决定：无名（动态生成产物）→ 释放；有名 → pos 移到 (-10,-10) 保留待 '$' 引用


## —— 循环灯（loop_light / de_loop_light 指令后端）——
## 每个实心字面格一盏：loop_light.tscn 实例挂物件身上，格子中心定位。
## 灯表按局部格坐标记，de_loop_light 按表释放；物件被释放时灯随父级一起走
var loop_lights: Dictionary = {}   # Vector2i(局部格) -> 灯实例

## 给每个实心字面格挂一盏循环灯（已有灯的格子跳过，不重复叠）。
## 遍历 text_dict 而非 collider——collider 只在 mid 层构建，
## back/front 层物件没有碰撞体，但 text_dict 恒有每格字面
func loop_light_on() -> void:
	var scene: PackedScene = load('res://component/animation/loop_light.tscn')
	for vec in text_dict:
		if loop_lights.has(vec):
			continue
		var lamp := scene.instantiate()
		lamp.position = Vector2(vec) * block_w + Vector2(30, 30)
		lamp.z_index = 4093   # 相对物件层级，压在字面之上、锁扣特效之下
		add_child(lamp)
		loop_lights[vec] = lamp

## 释放所有循环灯
func loop_light_off() -> void:
	for lamp in loop_lights.values():
		if is_instance_valid(lamp):
			lamp.queue_free()
	loop_lights.clear()

## 当前生效的用户外置 shader 归一化 id（'' = 无用户 shader）。存档持久化用。
var shader_ref: String = ''

## 挂用户着色器。ref 接受六种写法（见 MapLoader.external_resource_id）。
## 空 / 查不到 → 清空 effect_layer；有效路径 → 顶替当前官方或用户着色器。
func set_shader(ref: String) -> void:
	var shader: Shader = null
	var effective := ''
	var id := MapLoader.external_resource_id(ref, 'shaders')
	if id != '':
		var ext = MapLoader.gdshaders.get(id)
		if ext is Shader:
			shader = ext
			effective = id
		else:
			printerr('Item: shader 未登记 "%s"' % [id])
	if shader == null:
		clear_shader()
		return
	apply_shader(shader)
	shader_ref = effective
