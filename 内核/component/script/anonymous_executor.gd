class_name AnonymousExecutor
extends Node2D



func _ready() -> void:
	if commands_data['code'].is_empty() and not command_list.strip_edges().is_empty():
		compile(command_list)


@export_multiline()
var command_list: String = ''
# 该物件承载的指令序列

# 匿名程序只有函数表与指令数组，执行入口固定为地址 0。
var commands_data: Dictionary = {
	'funcs': {},
	'code': []
}

func import_program(commands: Array[Dictionary]):
	commands_data['code'] = commands


func execute(delay: int = 0) -> bool:
	GameData.interpreter.append_anonymous(self, 0, delay)
	return true


func compile(code: String) -> Array:
	# 编译产物：只包含真指令，伪指令在编译期展开
	var result: Array = []
	# 块栈：if / while / for
	var blocks: Array = []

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
