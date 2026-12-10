class_name ExprProgram
extends RefCounted

## 预编译表达式：编译期把表达式文本解析成栈式指令序列 code，运行期用 eval 以栈式 VM 执行，
## 避免每次求值都重复词法/语法分析。source 保留原始表达式字面，
## 供需要"原始名字"的指令（如 var 的变量名、move 的方向字面量）读取。

# ---------------- 指令集（数字枚举） ----------------
enum {
	PUSH,         # 压入字面值：arg = 值
	VAL,          # 压入变量值：arg = 变量名（局部 vars 优先，其次 GameData.vars）
	GET_NODE,     # 压入 &节点：arg = 节点名，运行期才查找（编译期节点可能尚未创建）
	GET_SELF,     # 压入 &self：当前帧 object
	ADD, SUB, MUL, DIV, MOD,          # 算术
	LT, GT, LE, GE, EQ, NE,           # 比较
	AND, OR, NOT,                     # 逻辑（与旧实现一致，不短路）
	NEG, POS,                         # 一元负 / 一元正
	INDEX,        # 下标：弹 idx、container，压 container[idx]
	BUILD_ARRAY,  # arg = 元素个数 n：弹 n 个值组成数组
	BUILD_DICT,   # arg = 键名数组：弹 n 个值，按键名组成字典
}

var source: String = ''
var code: Array = []   # 每项 [op:int, arg:Variant]

# ---------------- 编译状态（仅编译期使用） ----------------
var _tokens: Array = []
var _pos: int = 0
var _text: String = ''

# ---------------- 编译入口 ----------------

static func compile(value: Variant) -> ExprProgram:
	var prog := ExprProgram.new()
	prog._build(value)
	return prog

func _emit(op: int, arg: Variant = null) -> void:
	code.append([op, arg])

func _build(value: Variant) -> void:
	if not (value is String):
		source = str(value)
		_emit(PUSH, value)
		return
	source = value
	var trimmed: String = value.strip_edges()
	# 纯 JSON 字面量快速路径：编译期直接折叠成一个 PUSH（含变量的字面量 JSON 解析必失败，走词法路径）
	if trimmed.begins_with('[') or trimmed.begins_with('{'):
		if trimmed.find('][') == -1 and trimmed.find('}[') == -1:
			var json := JSON.new()
			if json.parse(trimmed) == OK and (json.data is Array or json.data is Dictionary):
				_emit(PUSH, json.data)
				return
	_text = value
	_tokens = _tokenize(value)
	_pos = 0
	_parse_or()
	if not _at_end():
		printerr("表达式解析失败: 多余内容 -> " + value)

# ---------------- 运行期：栈式 VM ----------------

func eval(frame: Dictionary) -> Variant:
	var stack: Array = []
	for ins in code:
		var op: int = ins[0]
		var arg: Variant = ins[1]
		match op:
			PUSH:
				stack.append(arg)
			VAL:
				stack.append(_lookup_var(arg, frame))
			GET_NODE:
				stack.append(_find_item(arg))
			GET_SELF:
				stack.append(frame.get('object'))
			ADD:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_op_add(a, b))
			SUB:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_op_sub(a, b))
			MUL:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_op_mul('*', a, b))
			DIV:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_op_mul('/', a, b))
			MOD:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_op_mul('%', a, b))
			LT:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_compare('<', a, b))
			GT:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_compare('>', a, b))
			LE:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_compare('<=', a, b))
			GE:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_compare('>=', a, b))
			EQ:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(a == b)
			NE:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(a != b)
			AND:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_truthy(a) and _truthy(b))
			OR:
				var b = stack.pop_back()
				var a = stack.pop_back()
				stack.append(_truthy(a) or _truthy(b))
			NOT:
				stack.append(not _truthy(stack.pop_back()))
			NEG:
				var x = stack.pop_back()
				if x is int or x is float:
					stack.append(-x)
				else:
					stack.append(null)
			POS:
				var x = stack.pop_back()
				if x is int or x is float:
					stack.append(x)
				else:
					stack.append(null)
			INDEX:
				var idx = stack.pop_back()
				var container = stack.pop_back()
				stack.append(_index_value(container, idx))
			BUILD_ARRAY:
				var n: int = arg
				var arr: Array = []
				arr.resize(n)
				for i in range(n - 1, -1, -1):
					arr[i] = stack.pop_back()
				stack.append(arr)
			BUILD_DICT:
				var keys: Array = arg
				var d: Dictionary = {}
				for i in range(keys.size() - 1, -1, -1):
					d[keys[i]] = stack.pop_back()
				stack.append(d)
	if stack.is_empty():
		return null
	return stack.back()

## 让 str()/print()/format() 直接显示原始表达式字面，保证各指令日志可读
func _to_string() -> String:
	return source

# ---------------- 词法 ----------------

func _tokenize(text: String) -> Array:
	var tokens: Array = []
	var i: int = 0
	var length: int = text.length()
	while i < length:
		var ch: String = text[i]
		if ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n':
			i += 1
			continue

		# 双字符运算符（&& 必须在 & 节点查找之前判断）
		var two: String = text.substr(i, 2)
		if two == '==' or two == '!=' or two == '<=' or two == '>=' or two == '&&' or two == '||':
			tokens.append({'type': 'op', 'value': two})
			i += 2
			continue

		# &节点名：编译期只记录名字，运行期才查找节点
		if ch == '&':
			i += 1
			var start_name: int = i
			while i < length and not _is_expr_delimiter(text[i]):
				i += 1
			var target_name: String = text.substr(start_name, i - start_name)
			if target_name.is_empty():
				printerr("表达式解析失败: & 后缺少节点名 -> " + text)
				tokens.append({'type': 'value', 'value': null})
			elif target_name == 'self':
				tokens.append({'type': 'self'})
			else:
				tokens.append({'type': 'node', 'value': target_name})
			continue

		# 字符串
		if ch == '"' or ch == "'":
			var quote: String = ch
			i += 1
			var body: String = ''
			while i < length:
				if text[i] == '\\':
					body += text[i]
					if i + 1 < length:
						body += text[i + 1]
						i += 2
					else:
						i += 1
					continue
				if text[i] == quote:
					i += 1
					break
				body += text[i]
				i += 1
			tokens.append({'type': 'value', 'value': _unescape_string(body)})
			continue

		# 数字
		if ch >= '0' and ch <= '9':
			var start_num: int = i
			var is_float: bool = false
			while i < length and text[i] >= '0' and text[i] <= '9':
				i += 1
			if i < length and text[i] == '.':
				is_float = true
				i += 1
				while i < length and text[i] >= '0' and text[i] <= '9':
					i += 1
			if i < length and (text[i] == 'e' or text[i] == 'E'):
				is_float = true
				i += 1
				if i < length and (text[i] == '+' or text[i] == '-'):
					i += 1
				while i < length and text[i] >= '0' and text[i] <= '9':
					i += 1
			var num_text: String = text.substr(start_num, i - start_num)
			var num_value: Variant = float(num_text) if is_float else int(num_text)
			tokens.append({'type': 'value', 'value': num_value})
			continue

		# 标识符与逻辑关键字
		if _is_ident_start(ch):
			var start_id: int = i
			i += 1
			while i < length and _is_ident_char(text[i]):
				i += 1
			var word: String = text.substr(start_id, i - start_id)
			if word == 'and' or word == 'or' or word == 'not':
				tokens.append({'type': 'op', 'value': word})
			else:
				tokens.append({'type': 'ident', 'value': word})
			continue

		# 单字符运算符和括号（含复合字面量的 [] {} , :）
		if ch in '+-*/%<>!()[]{},:':
			tokens.append({'type': 'op', 'value': ch})
			i += 1
			continue

		printerr("表达式解析失败: 无法识别的字符 " + ch + " -> " + text)
		i += 1
	return tokens

# ---------------- 语法（发射指令而非求值） ----------------

func _parse_or() -> void:
	_parse_and()
	while _match_op('or') or _match_op('||'):
		_parse_and()
		_emit(OR)

func _parse_and() -> void:
	_parse_not()
	while _match_op('and') or _match_op('&&'):
		_parse_not()
		_emit(AND)

func _parse_not() -> void:
	if _match_op('not') or _match_op('!'):
		_parse_not()
		_emit(NOT)
		return
	_parse_equality()

func _parse_equality() -> void:
	_parse_comparison()
	while true:
		if _match_op('=='):
			_parse_comparison()
			_emit(EQ)
		elif _match_op('!='):
			_parse_comparison()
			_emit(NE)
		else:
			break

func _parse_comparison() -> void:
	_parse_additive()
	while true:
		var op: String = _peek_op()
		if op == '<' or op == '>' or op == '<=' or op == '>=':
			_advance()
			_parse_additive()
			match op:
				'<':
					_emit(LT)
				'>':
					_emit(GT)
				'<=':
					_emit(LE)
				'>=':
					_emit(GE)
		else:
			break

func _parse_additive() -> void:
	_parse_multiplicative()
	while true:
		if _match_op('+'):
			_parse_multiplicative()
			_emit(ADD)
		elif _match_op('-'):
			_parse_multiplicative()
			_emit(SUB)
		else:
			break

func _parse_multiplicative() -> void:
	_parse_unary()
	while true:
		var op: String = _peek_op()
		if op == '*' or op == '/' or op == '%':
			_advance()
			_parse_unary()
			match op:
				'*':
					_emit(MUL)
				'/':
					_emit(DIV)
				'%':
					_emit(MOD)
		else:
			break

func _parse_unary() -> void:
	if _match_op('-'):
		_parse_unary()
		_emit(NEG)
		return
	if _match_op('+'):
		_parse_unary()
		_emit(POS)
		return
	_parse_primary()

func _parse_primary() -> void:
	_parse_primary_base()
	# 后缀下标：a[1]、d["key"]，支持链式 m[0][1]、d['a']['b']
	while _peek_op() == '[':
		_advance()
		_parse_or()
		if not _match_op(']'):
			printerr("表达式解析失败: 下标缺少 ] -> " + _text)
		_emit(INDEX)

func _parse_primary_base() -> void:
	if _at_end():
		printerr("表达式解析失败: 意外的结尾 -> " + _text)
		_emit(PUSH, null)
		return
	var token: Dictionary = _tokens[_pos]
	_pos += 1
	match token['type']:
		'value':
			_emit(PUSH, token['value'])
		'ident':
			match token['value']:
				'true':
					_emit(PUSH, true)
				'false':
					_emit(PUSH, false)
				'null':
					_emit(PUSH, null)
				_:
					_emit(VAL, token['value'])
		'node':
			_emit(GET_NODE, token['value'])
		'self':
			_emit(GET_SELF)
		'op':
			if token['value'] == '(':
				_parse_or()
				if not _match_op(')'):
					printerr("表达式解析失败: 缺少右括号 -> " + _text)
			elif token['value'] == '[':
				_parse_array_literal()
			elif token['value'] == '{':
				_parse_dict_literal()
			else:
				printerr("表达式解析失败: 意外的符号 " + str(token['value']) + " -> " + _text)
				_emit(PUSH, null)

# ---------------- 复合字面量 ----------------

## 数组字面量：每个元素都是完整表达式
func _parse_array_literal() -> void:
	if _match_op(']'):
		_emit(BUILD_ARRAY, 0)
		return
	var count: int = 0
	while true:
		_parse_or()
		count += 1
		if _match_op(','):
			if _match_op(']'):   # 容忍尾逗号
				break
			continue
		if _match_op(']'):
			break
		printerr("表达式解析失败: 数组缺少 ] -> " + _text)
		break
	_emit(BUILD_ARRAY, count)

## 字典字面量：键为字符串字面量或裸标识符（ident 键按其字面作字符串键），值为完整表达式
func _parse_dict_literal() -> void:
	if _match_op('}'):
		_emit(BUILD_DICT, [])
		return
	var keys: Array = []
	while true:
		var token: Variant = _peek_token()
		if token == null:
			printerr("表达式解析失败: 字典意外的结尾 -> " + _text)
			break
		if token is Dictionary and token['type'] == 'value' and token['value'] is String:
			keys.append(token['value'])
			_advance()
		elif token is Dictionary and token['type'] == 'ident':
			keys.append(token['value'])
			_advance()
		else:
			printerr("表达式解析失败: 字典键必须是字符串或标识符 -> " + _text)
			break
		if not _match_op(':'):
			printerr("表达式解析失败: 字典键后缺少冒号 -> " + _text)
			break
		_parse_or()
		if _match_op(','):
			if _match_op('}'):   # 容忍尾逗号
				break
			continue
		if _match_op('}'):
			break
		printerr("表达式解析失败: 字典缺少 } -> " + _text)
		break
	_emit(BUILD_DICT, keys)

# ---------------- 下标取值 ----------------

func _index_value(container: Variant, idx: Variant) -> Variant:
	if container == null or idx == null:
		return null
	if container is Array:
		if idx is float and float(int(idx)) == idx:
			idx = int(idx)
		if not idx is int:
			printerr("表达式解析失败: 数组下标必须是整数 -> " + _text)
			return null
		if idx < 0:
			idx += container.size()
		if idx < 0 or idx >= container.size():
			printerr("表达式解析失败: 数组下标越界 -> " + _text)
			return null
		return container[idx]
	if container is Dictionary:
		if not container.has(idx):
			printerr("表达式解析失败: 字典没有键 {0} -> {1}".format([str(idx), _text]))
			return null
		return container[idx]
	if container is String:
		if not idx is int:
			printerr("表达式解析失败: 字符串下标必须是整数 -> " + _text)
			return null
		if idx < 0 or idx >= container.length():
			printerr("表达式解析失败: 字符串下标越界 -> " + _text)
			return null
		return container.substr(idx, 1)
	printerr("表达式解析失败: 类型 {0} 不支持下标 -> {1}".format([type_string(typeof(container)), _text]))
	return null

# ---------------- 运算规则（与旧实现逐条一致） ----------------

## 字符串加数字返回字符串；对象加字符串返回对象名+字符串；对象加数字返回 null
func _op_add(a: Variant, b: Variant) -> Variant:
	if a == null or b == null:
		return null
	if a is Object:
		if b is String:
			return str(a.name) + b
		return null
	if a is String:
		if b is Object:
			return a + str(b.name)
		if b is String:
			return a + b
		if b is int or b is float:
			return a + str(b)
		return null
	if (a is int or a is float) and (b is int or b is float):
		return a + b
	if b is String and (a is int or a is float):
		return str(a) + b
	return null

## 只有数字之间能相减，字符串/对象参与时返回 null
func _op_sub(a: Variant, b: Variant) -> Variant:
	if (a is int or a is float) and (b is int or b is float):
		return a - b
	return null

func _op_mul(op: String, a: Variant, b: Variant) -> Variant:
	if not ((a is int or a is float) and (b is int or b is float)):
		return null
	match op:
		'*':
			return a * b
		'/':
			if b == 0:
				return null
			return a / b
		'%':
			if b == 0:
				return null
			return a % b
	return null

func _compare(op: String, a: Variant, b: Variant) -> Variant:
	var both_number: bool = (a is int or a is float) and (b is int or b is float)
	var both_string: bool = a is String and b is String
	if not both_number and not both_string:
		return null
	match op:
		'<':
			return a < b
		'>':
			return a > b
		'<=':
			return a <= b
		'>=':
			return a >= b
	return null

func _truthy(value: Variant) -> bool:
	if value == null:
		return false
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	if value is String:
		return not value.is_empty()
	if value is Array or value is Dictionary or value is PackedStringArray:
		return not value.is_empty()
	if value is Object:
		return is_instance_valid(value)
	return true

# ---------------- 辅助 ----------------

func _at_end() -> bool:
	return _pos >= _tokens.size()

func _advance() -> void:
	_pos += 1

func _peek_op() -> String:
	if _at_end():
		return ''
	var token: Variant = _tokens[_pos]
	if not (token is Dictionary) or token['type'] != 'op':
		return ''
	return token['value']

func _match_op(op: String) -> bool:
	if _peek_op() == op:
		_pos += 1
		return true
	return false

func _peek_token() -> Variant:
	if _at_end():
		return null
	return _tokens[_pos]

## 在 BaseMap/Items 的直接子节点里按 name 查找
func _find_item(target_name: String) -> Node:
	var base_map: Variant = GameData.base_map
	if base_map == null or not is_instance_valid(base_map):
		printerr("表达式对象查找失败: BaseMap 不存在")
		return null
	var items: Node = base_map.get_node_or_null("Items")
	if items == null:
		printerr("表达式对象查找失败: Items 不存在")
		return null
	var found: Node = items.find_child(target_name, false, false)
	if found == null:
		printerr("表达式对象未找到: &" + target_name)
	return found

func _is_expr_delimiter(ch: String) -> bool:
	return ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n' or ch in '()+-*/%<>=!&|,[]{}:'

func _is_ident_start(ch: String) -> bool:
	return ch == '_' or (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or \
		(ord(ch) >= 0x4E00 and ord(ch) <= 0x9FFF) or \
		(ord(ch) >= 0x3400 and ord(ch) <= 0x4DBF) or \
		(ord(ch) >= 0xF900 and ord(ch) <= 0xFAFF)

func _is_ident_char(ch: String) -> bool:
	return _is_ident_start(ch) or (ch >= '0' and ch <= '9')

func _unescape_string(body: String) -> String:
	var out: String = ''
	var i: int = 0
	while i < body.length():
		var ch: String = body[i]
		if ch == '\\' and i + 1 < body.length():
			match body[i + 1]:
				'n':
					out += '\n'
				't':
					out += '\t'
				'r':
					out += '\r'
				'"':
					out += '"'
				"'":
					out += "'"
				'\\':
					out += '\\'
				_:
					out += body[i + 1]
			i += 2
		else:
			out += ch
			i += 1
	return out

## 当前帧的局部 vars 优先于 GameData.vars
func _lookup_var(var_name: String, frame: Dictionary) -> Variant:
	var local_vars: Variant = frame.get('vars', {})
	if local_vars is Dictionary and local_vars.has(var_name):
		return local_vars[var_name]
	if GameData.vars.has(var_name):
		return GameData.vars[var_name]
	printerr("表达式变量未定义: " + var_name)
	return 0
