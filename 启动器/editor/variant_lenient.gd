class_name VariantLenient
extends RefCounted
## 宽松 Variant 字面量解析。
##
## Godot 自带的 str_to_var / JSON.parse_string 都只认双引号字符串，而原版
## .world 的数据是 Python repr（单引号，如 {'text': '哩', 'tags':['cn_text:哩喱']}）。
## 直接喂进去会得到 null，调用方往往还把整段内容吞掉。这里先走原生快路径，
## 失败再用宽松解析兜底：单/双引号字符串、裸键、嵌套数组字典、True/False/None。

## 解析完整字面量（如 "{'a':1}"、"['x']"）。失败返回 null。
static func parse(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) == OK:
		return json.data
	var strict = str_to_var(text)
	if strict != null:
		return strict
	var p := {'src': text, 'i': 0}
	return _value(p)

## 解析花括号内的内容（不含外层 { }），返回字典；失败返回空字典。
static func parse_dict(inner: String) -> Dictionary:
	if not inner.contains(':'):
		return {}   # 不像字典（如 {'broken'}），别当空字典混过去
	var v = parse('{' + inner + '}')
	return v if v is Dictionary else {}

## 内联标记 {...} 要显示的文字：有 text 取 text，纯标记（只有 tags 等）返回空串。
static func inline_text(inner: String) -> String:
	var spec := parse_dict(inner)
	return str(spec.get('text', '')) if spec.has('text') else ''

static func _skip_ws(p: Dictionary) -> void:
	var src: String = p['src']
	var i: int = p['i']
	while i < src.length():
		var c := src[i]
		if c != ' ' and c != '\t' and c != '\n' and c != '\r':
			break
		i += 1
	p['i'] = i

static func _value(p: Dictionary) -> Variant:
	_skip_ws(p)
	var src: String = p['src']
	var i: int = p['i']
	if i >= src.length():
		return null
	var c := src[i]
	if c == '{':
		return _dict(p)
	if c == '[':
		return _array(p)
	if c == '\'' or c == '"':
		return _string(p)
	var start: int = i
	while i < src.length():
		var d := src[i]
		if d == ',' or d == '}' or d == ']' or d == ':' or d == ' ' or d == '\t' or d == '\n' or d == '\r':
			break
		i += 1
	var raw := src.substr(start, i - start)
	p['i'] = i
	match raw:
		'true', 'True':
			return true
		'false', 'False':
			return false
		'None', 'null', '':
			return null
	if raw.is_valid_int():
		return int(raw)
	if raw.is_valid_float():
		return float(raw)
	return raw

static func _string(p: Dictionary) -> String:
	var src: String = p['src']
	var i: int = p['i']
	var quote := src[i]
	i += 1
	var out := ''
	while i < src.length():
		var c := src[i]
		if c == '\\' and i + 1 < src.length():
			var nxt := src[i + 1]
			match nxt:
				'n':
					out += '\n'
				't':
					out += '\t'
				'r':
					out += '\r'
				_:
					out += nxt
			i += 2
			continue
		if c == quote:
			i += 1
			break
		out += c
		i += 1
	p['i'] = i
	return out

static func _dict(p: Dictionary) -> Dictionary:
	var out := {}
	var src: String = p['src']
	p['i'] = int(p['i']) + 1
	_skip_ws(p)
	var i: int = p['i']
	if i < src.length() and src[i] == '}':
		p['i'] = i + 1
		return out
	while i < src.length():
		var key = _value(p)
		_skip_ws(p)
		i = p['i']
		if i >= src.length() or src[i] != ':':
			break
		p['i'] = i + 1
		var val = _value(p)
		out[str(key)] = val
		_skip_ws(p)
		i = p['i']
		if i < src.length() and src[i] == ',':
			p['i'] = i + 1
			continue
		break
	_skip_ws(p)
	i = p['i']
	if i < src.length() and src[i] == '}':
		p['i'] = i + 1
	return out

static func _array(p: Dictionary) -> Array:
	var out: Array = []
	var src: String = p['src']
	p['i'] = int(p['i']) + 1
	_skip_ws(p)
	var i: int = p['i']
	if i < src.length() and src[i] == ']':
		p['i'] = i + 1
		return out
	while i < src.length():
		out.append(_value(p))
		_skip_ws(p)
		i = p['i']
		if i < src.length() and src[i] == ',':
			p['i'] = i + 1
			continue
		break
	_skip_ws(p)
	i = p['i']
	if i < src.length() and src[i] == ']':
		p['i'] = i + 1
	return out
