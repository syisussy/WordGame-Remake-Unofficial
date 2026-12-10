class_name TypewriterPreview
extends RefCounted
const VariantLenientParser = preload('res://editor/variant_lenient.gd')
## 代码编辑器断点检查：把一条指令解析成「它造成的结果」。
## 目前实现 type（打字机）预览，语义逐条对齐内核 typewriter.gd：
##   & / 换行 = 另起一行；＿ = 空位（不落字，占一格）；` = 实心块；
##   | = 停顿；<标签> / </标签> = 换标签；{物件名} = 把已有物件挪到打字位；
##   {"text": ...} = 行内匿名物件；普通字符逐格落字。
## 其他指令返回 generic 结果，由调用方显示通用提示（机制可扩展）。

const MAX_CELLS := 4000
const MAX_STATEMENT_LINES := 80

## 从源码的 line 行起取一条逻辑语句：括号 / 引号未闭合时继续吞下一行。
## 这样多行 type 字典也能完整解析；单行指令只取本行。
static func statement_at(source: String, line: int) -> String:
	var lines := source.split('\n')
	if line < 0 or line >= lines.size():
		return ''
	var parts: Array = [lines[line]]
	var state := {'depth': 0, 'quote': '', 'escape': false}
	_scan_text(lines[line], state)
	var n := 1
	while (int(state['depth']) > 0 or str(state['quote']) != '') \
			and line + n < lines.size() and n < MAX_STATEMENT_LINES:
		parts.append(lines[line + n])
		_scan_text(lines[line + n], state)
		n += 1
	return '\n'.join(PackedStringArray(parts))

## 分析一条指令。op 必须已归一成英文操作码（中文别名由调用方转换）。
## vars 是有限上下文变量表（只含断点之前同一段源码里的字面量赋值），
## 用于解析参数里的变量引用；未知变量不猜测，直接报错。
## 返回 {ok, kind:'typewriter'|'create_item'|'move_to'|'generic'|'error', ...}。
static func analyze(op: String, statement: String, items: Array, line_number := 0,
		vars: Dictionary = {}, current_item_id := -1) -> Dictionary:
	if op.is_empty():
		return {'ok': false, 'kind': 'generic', 'op': '', 'line': line_number}
	match op:
		'type':
			return _analyze_type(statement, items, line_number, vars)
		'create_item':
			return _analyze_create_item(statement, items, line_number, vars)
		'tp', 'jump_to':
			return _analyze_move(op, statement, items, line_number, vars, current_item_id)
	return {'ok': false, 'kind': 'generic', 'op': op, 'line': line_number}

## 打字机：显示整段文字虚影。
static func _analyze_type(statement: String, items: Array, line_number: int, vars: Dictionary) -> Dictionary:
	var used: Array = []
	var raw = _dict_argument(statement, vars, used)
	var option: Dictionary = {}
	if raw is Dictionary:
		option = raw
	elif raw is String:
		option = {'text': raw}
	if option.is_empty():
		return {'ok': false, 'kind': 'error', 'op': 'type', 'line': line_number,
				'error': '未能解析 type 的参数字典（花括号未闭合，或值不是字面量 / 已知变量）'}
	var text_value = option.get('text', option.get('texts', ''))
	# 内核要求 text/texts 必须是字符串；变量解析出来不是字符串时同样按缺失处理。
	if not (text_value is String) or str(text_value).is_empty():
		return {'ok': false, 'kind': 'error', 'op': 'type', 'line': line_number,
				'error': 'type 字典缺少 text（或变量值不是字符串）'}
	var preview := _layout(str(text_value), option, items)
	preview['ok'] = true
	preview['kind'] = 'typewriter'
	preview['op'] = 'type'
	preview['line'] = line_number
	if not used.is_empty():
		preview['summary'] = str(preview.get('summary', '')) + ' · 变量引用 ' \
				+ '、'.join(PackedStringArray(used))
	return preview

## 创建物件：按物件字典的 text + pos 画出将生成物件的虚影。
static func _analyze_create_item(statement: String, items: Array, line_number: int, vars: Dictionary) -> Dictionary:
	var used: Array = []
	var raw = _dict_argument(statement, vars, used)
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return {'ok': false, 'kind': 'error', 'op': 'create_item', 'line': line_number,
				'error': '未能解析 create_item 的物件字典（或值不是字面量 / 已知变量）'}
	var data: Dictionary = raw
	var pos := _vec(data.get('pos', [0, 0]))
	var text := str(data.get('text', ''))
	var option := {'pos': [pos.x, pos.y], 'text_color': data.get('text_color', '#FFFFFFFF')}
	var preview := _layout(text, option, items)
	preview['ok'] = true
	preview['kind'] = 'create_item'
	preview['op'] = 'create_item'
	preview['line'] = line_number
	preview['pos'] = [pos.x, pos.y]
	preview['name'] = str(data.get('name', ''))
	var title := str(data.get('name', ''))
	if title.is_empty():
		title = _clip_text(text)
	if title.is_empty():
		title = '空字面'
	var summary := '生成物件「%s」 @ (%d, %d)' % [title, pos.x, pos.y]
	if not used.is_empty():
		summary += ' · 变量引用 ' + '、'.join(PackedStringArray(used))
	preview['summary'] = summary
	return preview

## 传送器 / 定点跳：画出从物件当前位置到目标格的路径与目标框。
## tp 目标, [x, y]；jump_to [x, y]（目标默认是当前物件），也兼容 jump_to 目标, [x, y]。
static func _analyze_move(op: String, statement: String, items: Array, line_number: int,
		vars: Dictionary, current_item_id: int) -> Dictionary:
	var args := _args_of(statement, vars)
	var target_ref := ''
	var raw_pos = null
	if op == 'jump_to' and args.size() == 1:
		# 定点跳只给坐标时，目标是当前物件。
		raw_pos = args[0]
	elif args.size() >= 2:
		target_ref = str(args[0]) if args[0] is String else ''
		raw_pos = args[1]
	if op == 'jump_to' and target_ref.is_empty():
		# 定点跳省略目标时，移动的就是当前正在编辑的物件。
		target_ref = '&self'
	if raw_pos == null:
		return {'ok': false, 'kind': 'error', 'op': op, 'line': line_number,
				'error': '%s 需要「%s」参数' % [op, '坐标' if op == 'jump_to' else '目标, 坐标']}
	if not (raw_pos is Array) or (raw_pos as Array).size() < 2:
		return {'ok': false, 'kind': 'error', 'op': op, 'line': line_number,
				'error': '%s 的目标坐标不是 [x, y] 数组' % op}
	var target := _find_item_ref(items, target_ref, current_item_id)
	var to := Vector2i(int(raw_pos[0]), int(raw_pos[1]))
	var from = null
	if not target.is_empty():
		var current = target.get('pos', null)
		if current is Array and (current as Array).size() >= 2:
			from = [int(current[0]), int(current[1])]
	var label := '跳到' if op == 'jump_to' else '传送'
	var target_label := _target_label(target_ref, target)
	return {
		'ok': true, 'kind': 'move_to', 'op': op, 'line': line_number,
		'from': from, 'to': [to.x, to.y], 'target': target_label,
		'target_id': int(target.get('id', -1)),
		'summary': '%s %s (%s) → (%d, %d)' % [
			label, target_label,
			'(%d, %d)' % [int(from[0]), int(from[1])] if from != null else '位置未知',
			to.x, to.y],
	}

## 取语句「操作码之后」的参数，按顶层逗号切分并尝试解析字面量 / 已知变量。
## &self / &name 这类物件引用保留原文，其余无法解析的值保留为 null 由调用方报错。
static func _args_of(statement: String, vars: Dictionary) -> Array:
	var rest := statement.strip_edges()
	var split := rest.find(' ')
	if split < 0:
		split = rest.find('\t')
	if split < 0:
		return []
	rest = rest.substr(split + 1).strip_edges()
	var result: Array = []
	for part in _split_top_level(rest, ','):
		var raw := str(part).strip_edges()
		if raw.is_empty():
			continue
		var value = VariantLenientParser.parse(raw)
		if value == null and _is_identifier(raw) and vars.has(raw):
			value = vars[raw]
		elif value == null and raw.begins_with('&'):
			value = raw
		result.append(value)
	return result

## 按物件引用找物件；&self / self / 当前 / 自己 解析为断点所在物件（current_item_id）。
static func _find_item_ref(items: Array, ref: String, current_item_id: int) -> Dictionary:
	if ref.is_empty():
		return {}
	if ref == '&self' or ref == 'self' or ref == '当前' or ref == '自己':
		for item in items:
			if item is Dictionary and int((item as Dictionary).get('id', -1)) == current_item_id:
				return item
		return {}
	return _find_item(items, ref.trim_prefix('&'))

## 结果面板里给目标物件一个可读标签。
static func _target_label(ref: String, target: Dictionary) -> String:
	if ref == '&self' or ref == 'self' or ref == '当前' or ref == '自己':
		return '自身'
	if not target.is_empty():
		var item_name := str(target.get('name', ''))
		if not item_name.is_empty():
			return '「%s」' % item_name
	if ref.is_empty():
		return '当前物件'
	return '「%s」' % ref.trim_prefix('&')

## 把物件字面压成单行短标题，供 create_item 的结果摘要使用。
static func _clip_text(text: String, limit := 16) -> String:
	var flat := text.replace('\n', ' ').replace('&', ' ').strip_edges()
	if flat.length() <= limit:
		return flat
	return flat.substr(0, limit) + '…'

# ---------- 语句扫描 ----------

static func _scan_text(text: String, state: Dictionary) -> void:
	for ch in text:
		var quote := str(state['quote'])
		if quote != '':
			if bool(state['escape']):
				state['escape'] = false
			elif ch == '\\':
				state['escape'] = true
			elif ch == quote:
				state['quote'] = ''
			continue
		if ch == '"' or ch == "'":
			state['quote'] = ch
		elif ch == '{' or ch == '[' or ch == '(':
			state['depth'] = int(state['depth']) + 1
		elif ch == '}' or ch == ']' or ch == ')':
			state['depth'] = maxi(int(state['depth']) - 1, 0)

## 参数字典：优先取花括号字典；也支持直接写变量名（内核表达式会把它求值成字典 / 字符串）。
## used 记录从变量解析出来的名字，供结果面板提示变量来源。
static func _dict_argument(statement: String, vars: Dictionary, used: Array) -> Variant:
	var start := statement.find('{')
	if start >= 0:
		return _extract_dict(statement, vars, used)
	var rest := statement.strip_edges()
	var split := rest.find(' ')
	if split < 0:
		split = rest.find('\t')
	if split < 0:
		return {}
	rest = rest.substr(split + 1).strip_edges()
	if _is_identifier(rest) and vars.has(rest):
		if not used.has(rest):
			used.append(rest)
		return vars[rest]
	return {}

## 从语句里抠出第一个完整字典（type 的参数字典）。
## 整体先走宽松解析（兼容内核/原版数据的单引号）；失败（含变量名）时逐字段解析：
## 值位置上的裸标识符按 vars 里的字面值替换，支持 {"text": msg} 这种内核合法写法。
static func _extract_dict(statement: String, vars: Dictionary, used: Array) -> Dictionary:
	var start := statement.find('{')
	if start < 0:
		return {}
	var close := _scan_pair(statement, start, '{', '}')
	if close < 0:
		return {}
	var parsed = VariantLenientParser.parse(statement.substr(start, close - start + 1))
	if parsed is Dictionary:
		return parsed
	var body := statement.substr(start + 1, close - start - 1)
	var result := {}
	for pair in _split_top_level(body, ','):
		if pair.strip_edges().is_empty():
			continue
		var colon := _find_top_level(pair, ':')
		if colon < 0:
			continue
		var key := _parse_key(pair.substr(0, colon).strip_edges())
		if key.is_empty():
			continue
		var raw_value := str(pair).substr(colon + 1).strip_edges()
		var value = VariantLenientParser.parse(raw_value)
		if value == null and _is_identifier(raw_value) and vars.has(raw_value):
			value = vars[raw_value]
			if not used.has(raw_value):
				used.append(raw_value)
		result[key] = value
	return result

## 按顶层逗号切分参数（供编辑器解析 var / gvar 的「名字, 值」）。
static func split_args(text: String) -> Array:
	return _split_top_level(text, ',')

## 按顶层分隔符切分（忽略字符串内与括号内的分隔符）。
static func _split_top_level(text: String, delimiter: String) -> Array:
	var parts: Array = []
	var depth := 0
	var quote := ''
	var start := 0
	var i := 0
	while i < text.length():
		var ch := text[i]
		if quote != '':
			if ch == '\\':
				i += 2
				continue
			if ch == quote:
				quote = ''
		elif ch == '"' or ch == "'":
			quote = ch
		elif ch == '{' or ch == '[' or ch == '(':
			depth += 1
		elif ch == '}' or ch == ']' or ch == ')':
			depth -= 1
		elif ch == delimiter and depth == 0:
			parts.append(text.substr(start, i - start))
			start = i + 1
		i += 1
	parts.append(text.substr(start))
	return parts

## 找顶层字符位置（忽略字符串内与括号内的字符），找不到返回 -1。
static func _find_top_level(text: String, needle: String) -> int:
	var depth := 0
	var quote := ''
	var i := 0
	while i < text.length():
		var ch := text[i]
		if quote != '':
			if ch == '\\':
				i += 2
				continue
			if ch == quote:
				quote = ''
		elif ch == '"' or ch == "'":
			quote = ch
		elif ch == '{' or ch == '[' or ch == '(':
			depth += 1
		elif ch == '}' or ch == ']' or ch == ')':
			depth -= 1
		elif ch == needle and depth == 0:
			return i
		i += 1
	return -1

static func _parse_key(raw: String) -> String:
	var parsed = VariantLenientParser.parse(raw)
	if parsed is String:
		return parsed
	return raw.trim_prefix('"').trim_suffix('"').trim_prefix("'").trim_suffix("'")

static func _is_identifier(text: String) -> bool:
	if text.is_empty():
		return false
	for i in text.length():
		var ch := text[i]
		var is_alpha := (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or ch == '_'
		var is_digit := ch >= '0' and ch <= '9'
		if i == 0 and not is_alpha:
			return false
		if not (is_alpha or is_digit):
			return false
	return true

## 从 start 起找与 open 配对的 close（引号内不计数），找不到返回 -1（同内核实现）。
static func _scan_pair(raw: String, start: int, open_ch: String, close_ch: String) -> int:
	var depth := 1
	var j := start + 1
	var quote := ''
	while j < raw.length() and depth > 0:
		var c := raw[j]
		if quote != '':
			if c == quote:
				quote = ''
		elif c == '"' or c == "'":
			quote = c
		elif c == open_ch:
			depth += 1
		elif c == close_ch:
			depth -= 1
		j += 1
	return j - 1 if depth == 0 else -1

# ---------- 令牌与排版 ----------

## 与内核 _parse_tokens 一致：{...} 以引号开头 = 行内字典，否则物件名；
## <...> = 标签；& / 换行 = 换行；| = 停顿；Ｍ = {player:not_typed}；其余逐字。
static func _parse_tokens(raw: String) -> Array:
	var result: Array = []
	var i := 0
	while i < raw.length():
		var ch := raw[i]
		if ch == '{':
			var close := _scan_pair(raw, i, '{', '}')
			if close < 0:
				result.append({'t': 'char', 'ch': ch})
				i += 1
				continue
			var inner := raw.substr(i + 1, close - i - 1).strip_edges()
			if inner.begins_with('"') or inner.begins_with("'"):
				var spec := VariantLenientParser.parse_dict(inner)
				if not spec.is_empty():
					result.append({'t': 'inline', 'spec': spec})
			else:
				# 与内核一致：{player:not_typed} 的后缀只控制 _typed，节点名仍是 player。
				var colon := inner.rfind(':')
				var opt_out := colon > 0 and inner.substr(colon + 1).strip_edges() == 'not_typed'
				var ref_name := inner.substr(0, colon).strip_edges() if opt_out else inner
				result.append({'t': 'item_ref', 'name': ref_name})
			i = close + 1
			continue
		if ch == '<':
			var close := _scan_pair(raw, i, '<', '>')
			if close < 0:
				result.append({'t': 'char', 'ch': ch})
				i += 1
				continue
			var inner := raw.substr(i + 1, close - i - 1).strip_edges()
			if inner.begins_with('/'):
				result.append({'t': 'label_close'})
			elif inner != '':
				result.append({'t': 'label_open'})
			i = close + 1
			continue
		if ch == 'Ｍ':
			result.append({'t': 'item_ref', 'name': 'player'})
		elif ch == '\n' or ch == '&':
			result.append({'t': 'newline'})
		elif ch == '|':
			result.append({'t': 'pause'})
		else:
			result.append({'t': 'char', 'ch': ch})
		i += 1
	return result

static func _layout(text: String, option: Dictionary, items: Array) -> Dictionary:
	var origin := _vec(option.get('pos', [0, 0])) + _vec(option.get('offset', [0, 0]))
	var cursor := origin
	var origin_x := origin.x
	var cells: Array = []
	var ref_ids: Array = []
	var ref_names: Array = []
	var missing: Array = []
	var clipped := false
	for token in _parse_tokens(text):
		var kind := str(token.get('t', ''))
		if kind == 'char':
			var ch := str(token.get('ch', ''))
			cells.append(_cell(cursor, ch))
			cursor.x += 1
		elif kind == 'newline':
			cursor = Vector2i(origin_x, cursor.y + 1)
		elif kind == 'item_ref':
			var name := str(token.get('name', ''))
			var item := _find_item(items, name)
			if item.is_empty():
				if not missing.has(name):
					missing.append(name)
				continue
			var item_text := str(item.get('text', ''))
			_emit_text(item_text, cursor, cells, 'ref')
			cursor.x += _first_line_width(item_text)
			var id := int(item.get('id', -1))
			if not ref_ids.has(id):
				ref_ids.append(id)
			if not ref_names.has(name):
				ref_names.append(name)
		elif kind == 'inline':
			var spec = token.get('spec', {})
			if spec is Dictionary and (spec as Dictionary).has('text'):
				var inline_text := str(spec['text'])
				_emit_text(inline_text, cursor, cells, 'ref')
				cursor.x += _first_line_width(inline_text)
		if cells.size() > MAX_CELLS:
			clipped = true
			break
	var bounds := _bounds(cells, origin)
	var summary := '%d 格 · %d 行' % [cells.size(), maxi(bounds.y, 1)]
	var blanks := 0
	var blocks := 0
	for entry in cells:
		if str(entry.get('kind', '')) == 'blank':
			blanks += 1
		elif str(entry.get('kind', '')) == 'block':
			blocks += 1
	if blanks > 0:
		summary += ' · 空位 %d' % blanks
	if blocks > 0:
		summary += ' · 实心块 %d' % blocks
	if not ref_names.is_empty():
		summary += ' · 物件引用 ' + '、'.join(PackedStringArray(ref_names))
	if not missing.is_empty():
		summary += ' · 找不到物件：' + '、'.join(PackedStringArray(missing))
	if clipped:
		summary += ' · 内容过长，仅预览前 %d 格' % MAX_CELLS
	return {
		'cells': cells,
		'origin': [origin.x, origin.y],
		'ref_ids': ref_ids,
		'ref_names': ref_names,
		'missing': missing,
		'color': _color_html(option),
		'summary': summary,
		'clipped': clipped,
	}

## 渲染一段物件字面（行内匿名物件 / 被挪来的已有物件）：& 与换行换行，
## ＿ 为空位，` 为实心块；kind='ref' 只替换普通字的类型标记，保留空位/实心块。
static func _emit_text(src: String, start: Vector2i, cells: Array, kind: String) -> void:
	var cursor := start
	var origin_x := start.x
	for ch in src:
		if ch == '&' or ch == '\n':
			cursor = Vector2i(origin_x, cursor.y + 1)
			continue
		var cell := _cell(cursor, ch)
		if str(cell['kind']) == 'text':
			cell['kind'] = kind
		cells.append(cell)
		cursor.x += 1

static func _cell(cursor: Vector2i, ch: String) -> Dictionary:
	if ch == '＿':
		return {'pos': cursor, 'kind': 'blank', 'ch': ''}
	if ch == '`':
		return {'pos': cursor, 'kind': 'block', 'ch': ''}
	return {'pos': cursor, 'kind': 'text', 'ch': ch}

static func _vec(raw) -> Vector2i:
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	return Vector2i.ZERO

## 第一行宽度（内核 _first_line_width：空字面也占一格，避免后续字重叠）。
static func _first_line_width(text: String) -> int:
	var w := 0
	for ch in text:
		if ch == '\n' or ch == '&':
			break
		w += 1
	return maxi(w, 1)

static func _find_item(items: Array, item_name: String) -> Dictionary:
	for item in items:
		if item is Dictionary and str((item as Dictionary).get('name', '')) == item_name:
			return item
	return {}

static func _bounds(cells: Array, origin: Vector2i) -> Vector2i:
	var max_x := origin.x
	var max_y := origin.y
	for entry in cells:
		var p: Vector2i = entry.get('pos', origin)
		max_x = maxi(max_x, p.x)
		max_y = maxi(max_y, p.y)
	return Vector2i(max_x - origin.x + 1, max_y - origin.y + 1)

static func _color_html(option: Dictionary) -> String:
	var raw := str(option.get('text_color', option.get('color', '#FFFFFFFF')))
	if raw.is_empty():
		return '#FFFFFFFF'
	if Color.html_is_valid(raw):
		return raw
	return Color.from_string(raw, Color.WHITE).to_html(true)
