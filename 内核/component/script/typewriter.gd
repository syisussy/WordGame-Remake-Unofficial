class_name TypeWriter
extends Node

const block_w: int = 60


const sounds_type: Dictionary[String, String] = {
	'none': "type/char_type/none_key/",
	'诗人': "type/char_type/poet/",
	'公主': "type/char_type/princess1/",
	'轻柔': "type/char_type/princess2/",
	'蛇妖': "type/char_type/snake/",
	'魔龙': "type/char_type/dragon/",
	'左巨人': "type/char_type/dragon/",
	'右巨人': "type/char_type/dragon/"
}

## 巨人双胞胎复用魔龙音，pitch_scale 变调区分（原版 giant_l=1.3 / giant_r=0.6）
const sounds_pitch: Dictionary[String, float] = {
	'左巨人': 1.3,
	'右巨人': 0.6
}


## 打字机产出物的标记标签（原版 "typed" 组的等价物）：
## 打字机生成 / 挪到打字位的物件都带它，clear('') 靠它找回产出物。
## {物件名} 默认带它，清场时匿名物件释放、具名物件移到界外；:not_typed 才会留下。
const typed_marker: String = '_typed'

## 退出标记：tags 或 {物件名:not_typed} 里写它 = 这件产物不参与 clear_type 回收。
## 只作开关用，本身不会写进物件 tags。
const opt_out_marker: String = 'not_typed'

## clear_type 回收有名物件时的停放格（界外，保留数据待 '$' 引用）
const park_cell: Vector2i = Vector2i(-10, -10)

## '|' 停顿符号的 tick 数; 原版 wait_count = 6 (帧)
const pause_ticks: int = 1

## 开场延迟：新会话开始后先空转这么多 tick 才落第一个字。
## 原版默认是 0（第一拍就落字，无任何延迟）；这里只保留选项覆盖能力，
## 需要留白的流程（如死亡）自己在 option 里传 'start_delay'。
const start_delay_ticks: int = 0

## 打字机只有打字音（sounds_type 音色）与确认音（typerwriter_return），
## 没有开场音 / 收尾音——feedpaper_1/2 是 esc 菜单专用，不进打字机流程。

const anim_floating: StringName = &'continue_cursor'
const anim_solid: StringName = &'end_cursor'

## item_init 全参数表：type 顶层选项 / label_settings 值 / 行内 {} 字典
## 都可以直接携带这些键（原版 "elif option in e: e[option] = ..." 的通例）
const item_param_keys: Array[String] = [
	'text_color', 'backrect_opacity', 'opacity',
	'can_push', 'can_delete', 'can_split',
	'allow_push_ability', 'allow_delete_ability', 'allow_split_ability',
	'command_list', 'fusion_table', 'layer',
	'tilt_effect', 'animation', 'level', 'show_direction_marker',
	'footsteps'
]

# —— 会话状态（显式布尔；'' 只是主对话框的标签值，不当哨兵用）——
var typing := false            # 逐字生成进行中
var waiting := false           # 打完等确认键中
var session_tags: Array = []   # 当前会话标签数组（原版 tags）

var typing_speed := 2          # 每字 tick 数
var accept_enabled := true     # need_accept
var can_skip := true           # 确认键可跳过逐字
var dialog_end := false        # is_dialog_end：打完字游标换成实心静止（不清场）
var has_animation := true      # false = 瞬间成形
var has_se := true             # false = 本会话打字静音（原版 has_se）
var sound_type = null          # 打字音色名（type 选项 sounds_type，null = 默认 none）
var _se_muted := false         # 快进期间静音（瞬间补完剩余字不逐字出声）

## 会话级物件参数（item_init 全参数 + text_color）：
## 分段物件与匿名物件的缺省值来源
var item_opts: Dictionary = {}

## <label> 嵌套栈（原版 now_labels）与行内 {} 待应用的片段参数
var labels: Array = []
var pending_opts: Dictionary = {}
var label_settings: Dictionary = {}

## '|' 停顿计数
var pause_count := 0

## 等待中的调度帧引用（引用语义，直接改它的 type_busy 键即回调）
var wait_frame: Dictionary = {}

## 打字锁：解释器阻塞期间把玩家 wait 拉起（不让动，只能确认或跳过）。
## 只在会话结束/等待放行时还原；_locked_player 记录的是"被我们锁住的玩家"，
## 玩家本来就在 wait 中（被别的系统锁着）时不登记，还原时不误清别人的锁
var _locked_player: Item = null

## 会话解析出的令牌流与进度：
## {'t':'char','ch':..} / {'t':'pause'} / {'t':'newline'} /
## {'t':'label_open'|'label_close','name':..} /
## {'t':'item_ref','name':..} / {'t':'inline','spec':..}
var tokens: Array = []
var token_index := 0

## 打字位（格坐标）与起始 x（换行回位用）
var cursor := Vector2i.ZERO
var origin_x := 0

## 当前正在打的片段物件与文本缓冲（持续修改字面即持续 item.text = buffer）
var current_item: Item = null
var buffer := ''

## 游标动画物件：独特声明，'null' 动画场景由动画目录注册后自动可用
var anim = GameData.animation_object['null'].instantiate() \
		if GameData.animation_object.has('null') else null


func bind_wait(frame: Dictionary) -> void:
	if not typing and not waiting:
		# 没有进行中的会话（如瞬间打完），直接放行
		return
	_release_wait()   # 新等待者顶掉旧的，旧帧直接放行
	wait_frame = frame
	frame['type_busy'] = true
	_lock_player()    # 打字阻塞期间定住玩家

func _release_wait() -> void:
	if not wait_frame.is_empty():
		wait_frame['type_busy'] = false
		wait_frame = {}
	_unlock_player()

## 打字锁：拉起玩家 wait（me._tick 早退，方向键/确认交互全停，
## 确认键由打字机 _unhandled_input 独占——跳过或确认）
func _lock_player() -> void:
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return
	var p = GameData.base_map.Items.get_node_or_null('player')
	if p is Item and not p.wait:
		p.wait = true
		_locked_player = p

func _unlock_player() -> void:
	if _locked_player != null and is_instance_valid(_locked_player):
		_locked_player.wait = false
	_locked_player = null

func _ready() -> void:
	GameData.tick_event.connect(_tick)

func _exit_tree() -> void:
	if GameData.typewriter == self:
		GameData.typewriter = null
	_release_wait()   # 地图卸载时放行还挂着的等待帧，否则永远卡住

## ------------------------------------------------------------------
## 解析层
## ------------------------------------------------------------------

## 把 text 解析成令牌流。花括号/尖括号配对扫描（引号内的不计数）。
## {} 内容以引号开头 -> 行内字典（行内参数/匿名物件）；否则物件名。
## 全角 Ｍ 是 {player:not_typed} 的缩写：传送玩家且不被 clear_type 连带回收。
func _parse_tokens(raw: String) -> Array:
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
			if inner.begins_with('\'') or inner.begins_with('"'):
				var spec = _parse_inline_dict(inner)
				if spec is Dictionary:
					result.append({'t': 'inline', 'spec': spec})
				else:
					# 解析失败也不能静默吞字：整段（含花括号）按普通字符落地
					printerr('[打字机] 行内字典解析失败，按字面处理: ' + inner)
					for k in range(i, close + 1):
						result.append({'t': 'char', 'ch': raw[k]})
			else:
				# {player} 默认补 _typed；{player:not_typed} 仅这次引用不补，
				# 后缀本身是控制开关，不参与节点名查找，也不会落入 tags。
				var colon := inner.rfind(':')
				var opt_out := colon > 0 and inner.substr(colon + 1).strip_edges() == opt_out_marker
				var ref_name := inner.substr(0, colon).strip_edges() if opt_out else inner
				result.append({'t': 'item_ref', 'name': ref_name, 'not_typed': opt_out})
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
				result.append({'t': 'label_close', 'name': inner.substr(1)})
			elif inner != '':
				result.append({'t': 'label_open', 'name': inner})
			else:
				result.append({'t': 'char', 'ch': ch})
			i = close + 1
			continue
		if ch == 'Ｍ':
			result.append({'t': 'item_ref', 'name': 'player', 'not_typed': true})
			i += 1
			continue
		if ch == '\n' or ch == '&':
			result.append({'t': 'newline'})
			i += 1
			continue
		if ch == '|':
			result.append({'t': 'pause'})
			i += 1
			continue
		result.append({'t': 'char', 'ch': ch})
		i += 1
	return result

## 解析行内字典。Godot 的 str_to_var 只认双引号字符串，而原版 .world 的
## 数据是 Python repr（单引号，如 {'text': '哩', 'tags':['cn_text:哩喱']}），
## 直接喂会返回 null 并把整段内容丢掉。所以先走 str_to_var 快路径，
## 失败再用手写的宽松解析器兜底（单/双引号、裸键、嵌套数组字典、True/False/None）。
func _parse_inline_dict(inner: String) -> Variant:
	var strict = str_to_var('{' + inner + '}')
	if strict is Dictionary:
		return strict
	if not inner.contains(':'):
		return null   # 不像字典（如 {'broken'}），别当空字典静默吃掉
	var p := {'src': '{' + inner + '}', 'i': 0}
	var v = _lenient_value(p)
	return v if v is Dictionary else null

func _lenient_skip_ws(p: Dictionary) -> void:
	var src: String = p['src']
	var i: int = p['i']
	while i < src.length():
		var c := src[i]
		if c != ' ' and c != '\t' and c != '\n' and c != '\r':
			break
		i += 1
	p['i'] = i

func _lenient_value(p: Dictionary) -> Variant:
	_lenient_skip_ws(p)
	var src: String = p['src']
	var i: int = p['i']
	if i >= src.length():
		return null
	var c := src[i]
	if c == '{':
		return _lenient_dict(p)
	if c == '[':
		return _lenient_array(p)
	if c == '\'' or c == '"':
		return _lenient_string(p)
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

func _lenient_string(p: Dictionary) -> String:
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

func _lenient_dict(p: Dictionary) -> Dictionary:
	var out := {}
	var src: String = p['src']
	p['i'] = int(p['i']) + 1   # 跳过 '{'
	_lenient_skip_ws(p)
	var i: int = p['i']
	if i < src.length() and src[i] == '}':
		p['i'] = i + 1
		return out
	while i < src.length():
		var key = _lenient_value(p)
		_lenient_skip_ws(p)
		i = p['i']
		if i >= src.length() or src[i] != ':':
			break
		p['i'] = i + 1
		var val = _lenient_value(p)
		out[str(key)] = val
		_lenient_skip_ws(p)
		i = p['i']
		if i < src.length() and src[i] == ',':
			p['i'] = i + 1
			continue
		break
	_lenient_skip_ws(p)
	i = p['i']
	if i < src.length() and src[i] == '}':
		p['i'] = i + 1
	return out

func _lenient_array(p: Dictionary) -> Array:
	var out: Array = []
	var src: String = p['src']
	p['i'] = int(p['i']) + 1   # 跳过 '['
	_lenient_skip_ws(p)
	var i: int = p['i']
	if i < src.length() and src[i] == ']':
		p['i'] = i + 1
		return out
	while i < src.length():
		out.append(_lenient_value(p))
		_lenient_skip_ws(p)
		i = p['i']
		if i < src.length() and src[i] == ',':
			p['i'] = i + 1
			continue
		break
	_lenient_skip_ws(p)
	i = p['i']
	if i < src.length() and src[i] == ']':
		p['i'] = i + 1
	return out

## 从 start 起找与 open 配对的 close（引号内不计数），找不到返回 -1
func _scan_pair(raw: String, start: int, open_ch: String, close_ch: String) -> int:
	var depth := 1
	var j := start + 1
	var quote := ''
	while j < raw.length() and depth > 0:
		var c := raw[j]
		if quote != '':
			if c == quote:
				quote = ''
		elif c == '\'' or c == '"':
			quote = c
		elif c == open_ch:
			depth += 1
		elif c == close_ch:
			depth -= 1
		j += 1
	return j - 1 if depth == 0 else -1

## ------------------------------------------------------------------
## 会话参数
## ------------------------------------------------------------------

## 颜色参数：Color / 'red' 颜色名 / '#RRGGBBAA' 串 -> html 串
func _color_html(v) -> String:
	if v is Color:
		return (v as Color).to_html(true)
	if v is String and (v as String) != '':
		var s := v as String
		if Color.html_is_valid(s):
			return s
		return Color.from_string(s, Color.WHITE).to_html(true)
	return GameData.default_text_color.to_html(true)

## 原版 get_layer 映射：'back'/'mid'/'front' 或 0/1/2 -> 重做版层字符串
func _layer_value(v) -> String:
	match v:
		0:
			return 'back'
		1:
			return 'mid'
		2:
			return 'front'
	return str(v) if v != null else 'mid'

## 从字典里挑出 item_init 全参数（'color' 归一到 'text_color'，layer 归一）
func _filter_item_params(d: Dictionary) -> Dictionary:
	var out := {}
	for k in item_param_keys:
		if d.has(k):
			out[k] = d[k]
	if d.has('color') and not d.has('text_color'):
		out['text_color'] = d['color']
	if out.has('layer'):
		out['layer'] = _layer_value(out['layer'])
	return out

## 会话级物件默认参数：type 顶层选项里挑 item_init 参数
func _item_opts_from(option: Dictionary) -> Dictionary:
	var opts := _filter_item_params(option)
	if not opts.has('text_color'):
		opts['text_color'] = option.get('text_color', option.get('color',
				GameData.default_text_color))
	return opts

## 会话标签数组（原版 tags，默认 ['']）
func _tags_from(option: Dictionary) -> Array:
	var t = option.get('tags', [''])
	var arr: Array = []
	if t is Array:
		for v in t:
			arr.append(str(v))
	else:
		arr.append(str(t))
	return arr

## 产出物件的 tags 归一：默认补 typed_marker，让 clear_type 能找回它。
## not_typed 插入物不挂任何打字机 tag。
func _normalize_typed_tags(tags_in) -> Array:
	var out: Array = []
	var opt_out := false
	if tags_in is Array or tags_in is PackedStringArray:
		for t in tags_in:
			var s := str(t)
			if s.is_empty():
				continue
			if s == opt_out_marker:
				opt_out = true
				continue
			if not out.has(s):
				out.append(s)
	if opt_out:
		return []
	if not out.has(typed_marker):
		out.push_front(typed_marker)
	return out

## 产出物件的 tags：marker + 会话标签（去重、去空串）
func _session_item_tags() -> Array:
	return _normalize_typed_tags(session_tags)

## ------------------------------------------------------------------
## 物件生成
## ------------------------------------------------------------------

## 动态创建一个物件并挂进地图（走标准 create_item 同款初始化），
## 参数全部来自 opts（item_init 全参数）
func _spawn_item(txt: String, cell: Vector2i, opts: Dictionary,
		tags_v: Array, item_name: String) -> Item:
	var item: Item = GameData.item_object.instantiate()
	GameData.base_map.Items.add_child(item)
	item.system = GameData.base_map
	if item_name != '':
		item.name = item_name
	item.init_item_data(
		txt, cell,
		_color_html(opts.get('text_color', GameData.default_text_color)),
		opts.get('backrect_opacity', 1.0),
		opts.get('opacity', 1.0),
		opts.get('can_push', false),
		opts.get('can_delete', false),
		opts.get('can_split', false),
		opts.get('allow_push_ability', false),
		opts.get('allow_delete_ability', false),
		opts.get('allow_split_ability', false),
		str(opts.get('command_list', '')),
		str(opts.get('fusion_table', '')),
		opts.get('layer', 'mid'),
		tags_v,
		opts.get('tilt_effect', false),
		opts.get('animation', false),
		int(opts.get('level', 0)),
		opts.get('show_direction_marker', false),
		opts.get('footsteps', false)
	)
	var cmd := str(opts.get('command_list', ''))
	if cmd != '':
		item.compile(cmd)
	return item

## 打字落字时把目标格的占用者挤开。
## squeeze_shift 内部已按原版顺序（下→上→右→左）像水一样找空间，这里只调一次。
func _squeeze_overlap(cell: Vector2i, except: Item) -> void:
	var occ: Item = GameData.base_map.get_item(cell)
	if occ == null or occ == except:
		return
	occ.squeeze_shift()

## 把已有物件瞬移到打字位（{物件名} 令牌）。
## 这是"接管"不是"走过去"：先断开拉拽、停掉进行中的移动/跳跃补间，
## 目标格有别的物件就挤开。不接管补间的话，旧 tween 会在下一帧
## 把刚摆好的物件拽回原处——表现就是插入物件时"卡一下"。
func _teleport_item(it: Item, cell: Vector2i, mark_typed: bool = true) -> void:
	it.unpull()
	it.cancel_move()
	_squeeze_overlap(cell, it)
	it.pos = cell
	# 挪到打字位的已有物件同样算打字机产出；{名字:not_typed} 或物件 tags 里的
	# not_typed 都会跳过本次补标，且不会把 not_typed 本身写进物件。
	if mark_typed:
		it.tags.append_array(_session_item_tags())

## 字面第一行的宽度（格数）：'\n'/'&' 之前每个字符占一格。
## 空字面的物件也占一格——否则打字位不前进，后面的字会和它叠在同格里。
func _first_line_width(txt: String) -> int:
	var w := 0
	for ch in txt:
		if ch == '\n' or ch == '&':
			break
		w += 1
	return maxi(w, 1)

## 结束当前片段：之后打出的字会另起新物件
func _end_segment() -> void:
	current_item = null
	buffer = ''

## 开始一个新片段。参数 = 会话默认 ⊕ 各层 label_settings（栈序）⊕ 行内 {}；
## 物件带 typed_marker + 会话标签，供 clear_type 按标签清除
func _begin_segment() -> void:
	var opts := item_opts.duplicate()
	for lbl in labels:
		if label_settings.has(lbl) and label_settings[lbl] is Dictionary:
			opts.merge(_filter_item_params(label_settings[lbl]), true)
	if not pending_opts.is_empty():
		opts.merge(pending_opts, true)
		pending_opts = {}
	current_item = _spawn_item('', cursor, opts, _session_item_tags(), '')
	buffer = ''

## ------------------------------------------------------------------
## 令牌消费
## ------------------------------------------------------------------

## 吸收内联 tags 里的 'cn_text:AB' 声明（原版用词替换，如 空白→空格 / 咖哩→咖喱）。
## 仅当 tags 全部是这类声明时返回 true —— 此时整个 {} 是零宽标记：不切段、不落字。
func _absorb_cn_tags(tags) -> bool:
	if not (tags is Array) or tags.is_empty():
		return false
	var all_meta := true
	var added := false
	for t in tags:
		var s := str(t)
		if s.begins_with('cn_text:'):
			if GameData.register_cn_text(s):
				added = true
		else:
			all_meta = false
	if added:
		GameData.refresh_translation()
	return all_meta

func _consume(token: Dictionary) -> void:
	match token['t']:
		'char':
			if current_item == null:
				_begin_segment()
			# 落字前先把这一格的占用者挤开。
			# 但 ＿（全角下划线）是空位：rebuild_collider 会跳过它、不写 collider，
			# 落下后该格无碰撞也不占位，占用者本可留在原地。对它挤压反而会把
			# 本无需让位的物件挤走（还会连锁递归），所以单独跳过。
			if token['ch'] != '＿':
				_squeeze_overlap(cursor, current_item)
			buffer += token['ch']
			current_item.text = buffer   # setter 触发 rebuild_collider + redraw
			_play_typing_se()
			cursor.x += 1
		'pause':
			pause_count = pause_ticks
		'newline':
			_end_segment()               # 停止当前物件，下一行另起新对象
			cursor = Vector2i(origin_x, cursor.y + 1)
		'label_open':
			_end_segment()
			labels.append(token['name'])
		'label_close':
			_end_segment()
			labels.erase(token['name'])  # 原版 now_labels.erase 同款
		'item_ref':
			_end_segment()
			var it: Item = GameData.base_map.Items.get_node_or_null(NodePath(token['name']))
			if it == null:
				printerr('[打字机] 插入物件未找到: ' + token['name'])
				return
			_teleport_item(it, cursor, not bool(token.get('not_typed', false)))
			cursor.x += _first_line_width(it.text)
			_play_typing_se()
		'inline':
			var spec: Dictionary = token['spec']
			# 'cn_text:AB' 声明：零宽标记（不切段、不落字），只登记用词替换规则
			if not spec.has('text') and _absorb_cn_tags(spec.get('tags', [])):
				return
			_end_segment()
			if spec.has('text'):
				# 匿名物件：参数 = 会话默认 ⊕ 行内待应用 ⊕ spec
				var opts := item_opts.duplicate()
				opts.merge(pending_opts, true)
				opts.merge(_filter_item_params(spec), true)
				pending_opts = {}
				var txt := str(spec.get('text', ''))
				var own_tags = spec.get('tags', []) if spec.get('tags', []) is Array else []
				# 行内写了 tags 就**整份替换**会话标签，不做合并（原版语义，勿改）。
				# 这是原版做「驻留」的手段：{'name':'出','text':'出','tags':['出']}
				# 这类物件拿不到外层 type 的 tags，于是 clear_type "a" 按 a 扫不到它，
				# 字就留在场上（第一章「也應該要出去」就是靠这个）。
				# 代价是行内写了 tags 却忘了带上外层标签的物件会漏清
				# （咖哩那个「哩」就是原版自己漏写的），这属于数据侧问题，由写法解决。
				var tags_v: Array = _normalize_typed_tags(own_tags) if not (own_tags as Array).is_empty() else _session_item_tags()
				_squeeze_overlap(cursor, null)
				_absorb_cn_tags(tags_v)   # 带 text 的内联写法也顺带登记用词替换
				_spawn_item(txt, cursor, opts, tags_v, str(spec.get('name', '')))
				cursor.x += _first_line_width(txt)
				_play_typing_se()
			else:
				# 片段参数切换：无 text 键的字典 = 之后的新片段应用这些参数
				pending_opts = _filter_item_params(spec)

## ------------------------------------------------------------------
## 会话流程
## ------------------------------------------------------------------

## 开始一次打字会话（全参数见文件头注释）
func type(option: Dictionary) -> void:
	_free_anim()   # 上一会话可能留着实心游标（dialog_end），新会话一律重开浮动游标
	if typing:
		# 新会话顶掉旧会话：旧片段快进定格完整文本留场（原版语义：
		# 文字留在场上，回收靠 clear_type），旧等待帧放行
		_fast_forward()
		typing = false
		_release_wait()
	session_tags = _tags_from(option)
	item_opts = _item_opts_from(option)
	raw_tokens_reset(option)

## 会话参数落位（type 内部第二步，拆出来避免太长）
func raw_tokens_reset(option: Dictionary) -> void:
	var raw := str(option.get('text', option.get('texts', '')))
	tokens = _parse_tokens(raw)
	token_index = 0
	labels = []
	pending_opts = {}
	pause_count = 0
	accept_enabled = bool(option.get('need_accept', true))
	can_skip = bool(option.get('can_skip', true))
	dialog_end = bool(option.get('is_dialog_end', false))
	has_animation = bool(option.get('has_animation', true))
	has_se = bool(option.get('has_se', true))
	sound_type = option.get('sounds_type', null)
	var ls = option.get('label_settings', {})
	label_settings = ls if ls is Dictionary else {}
	# fixed：原版走 fixed_map 屏幕层，重做版暂无对应容器，参数预留
	var p: Array = option.get('pos', [0, 0]) if option.get('pos', [0, 0]) is Array else [0, 0]
	var o: Array = option.get('offset', [0, 0]) if option.get('offset', [0, 0]) is Array else [0, 0]
	var px: int = int(p[0]) if p.size() >= 1 else 0
	var py: int = int(p[1]) if p.size() >= 2 else 0
	var ox: int = int(o[0]) if o.size() >= 1 else 0
	var oy: int = int(o[1]) if o.size() >= 2 else 0
	cursor = Vector2i(px + ox, py + oy)   # offset 加到 pos 上作起始游标
	origin_x = cursor.x
	current_item = null
	buffer = ''
	typing = true
	var spd := int(option.get('speed', option.get('type_speed', 2)))
	if not has_animation or spd <= 0 or tokens.is_empty():
		# 不打逐字 / 速度 <=0 / 空文本：快进一次性成形（无开场延迟）
		_fast_forward()
		_finish_typing()
		return
	typing_speed = spd
	# 开场延迟：先空转若干拍再落第一字（原版行为），
	# 复用 pause_count 的逐拍递减通道（skip 快进会整体跳过，无副作用）。
	# 'start_delay' 可覆盖（死亡流程用它单独调高）；缺省仍是全局 start_delay_ticks
	pause_count = int(option.get('start_delay', start_delay_ticks))

## 一拍消费一个令牌——{物件名} 也算一个令牌，独占它自己那一拍（原版语义）。
## 物件在自己的拍点开头就位（pos 赋值同步生效，同帧可见），
## 和普通字一样"一拍一个变化"，节奏均匀：既不多吞一个字，也不并拍。
func _tick(tick_count: int) -> void:
	if not typing:
		return
	if pause_count > 0:
		pause_count -= 1
		return
	if token_index >= tokens.size():
		return
	if tick_count % typing_speed != 0:
		return
	# 换行是零宽令牌：不占打字间隔，同一拍内连续消费，
	# 直到消费到一个"占拍"的令牌（字 / 停顿 / 物件插入 / 内联生成）为止。
	# 旧实现每个令牌都占一拍，换行后下一行首字要多等 typing_speed 个 tick，
	# 表现为换行处"卡一下"、整段节奏被拖慢。
	while token_index < tokens.size():
		var tk: Dictionary = tokens[token_index]
		_consume(tk)
		token_index += 1
		if tk['t'] != 'newline':
			break
		if pause_count > 0:
			break
	if token_index >= tokens.size():
		_finish_typing()

## 快进：瞬间打完剩余令牌（切会话/跳过用），物件全部成形留在场上；
## 快进期间打字音静音（不逐字出声）
func _fast_forward() -> void:
	_se_muted = true
	while token_index < tokens.size():
		_consume(tokens[token_index])
		token_index += 1
	_se_muted = false

## 打字完毕（原版 execute_command 尾段对齐）：要确认键就挂图标等
## （dialog_end → ▼ 实心静止，否则 → ▽ 浮动），不等确认就直接放行且无图标。
## 打字机不清文字，确认只收图标。无收尾音——打字机只有打字音 + 确认音。
func _finish_typing() -> void:
	typing = false
	if accept_enabled:
		waiting = true
		_swap_anim(anim_solid if dialog_end else anim_floating)
	else:
		_free_anim()
		_release_wait()

func _unhandled_input(event: InputEvent) -> void:
	if not typing and not waiting:
		return
	if event.is_action_pressed('确认|交互'):
		get_viewport().set_input_as_handled()
		if typing:
			if not can_skip:
				return           # can_skip=false：确认键跳不动逐字
			_fast_forward()
			_finish_typing()
		elif waiting:
			waiting = false
			_free_anim()         # 确认后收掉 ▽/▼ 图标（原版 delete_text_by_tag("dialog-end-icon")）
			_release_wait()      # 文字留在场上——打字机从不自己清场
			Sound.play("system/typerwriter_return")

## ------------------------------------------------------------------
## 游标与清理
## ------------------------------------------------------------------

## 图标动画实例补造（浮动 ▽ / 实心 ▼，缺场景时为 null）
func _ensure_anim() -> void:
	if anim == null or not is_instance_valid(anim):
		if GameData.animation_object.has('null'):
			anim = GameData.animation_object['null'].instantiate()
		else:
			anim = null

## 图标落位：优先挂最后片段物件（局部坐标换算），无片段时挂地图本体；
## 打字位 cursor 此时停在最后一个字的下一格——原版图标正是生成在
## start_pos + offset（打完后的打字位）
func _place_anim() -> void:
	_ensure_anim()
	if anim == null or not is_instance_valid(anim):
		return
	var parent: Node = GameData.base_map
	var local := Vector2(cursor) * block_w + Vector2(30, 30)
	if current_item != null and is_instance_valid(current_item):
		parent = current_item
		local = Vector2(cursor - current_item.pos) * block_w + Vector2(30, 30)
	if anim.get_parent() != parent:
		if anim.get_parent() != null:
			anim.get_parent().remove_child(anim)
		parent.add_child(anim)
	anim.position = local

func _free_anim() -> void:
	if anim != null and is_instance_valid(anim):
		anim.queue_free()
	anim = null

## 换游标动画（浮动 <-> 实心）：目标场景还没进动画目录时游标直接消失
## （动画空位——文件补上即自动生效）
func _swap_anim(kind: StringName) -> void:
	_free_anim()
	if GameData.animation_object.has(kind):
		anim = GameData.animation_object[kind].instantiate()
		_place_anim()

## 打字音效（原版 Sound.play_typing_se 等价）：每字从音色文件夹随机挑一个。
## 音色名表外时回落 none（原版 match 的 _ 分支）；
## label_settings 的 sounds_type 键按标签覆盖会话值；
## 跳字（按住确认）与快进不发声，has_se/has_animation=false 整场静音
func _play_typing_se() -> void:
	if _se_muted or not has_se or not has_animation:
		return
	if can_skip and Input.is_action_pressed('确认|交互'):
		return
	var st = sound_type
	for lbl in labels:
		if label_settings.has(lbl) and label_settings[lbl] is Dictionary \
				and label_settings[lbl].has('sounds_type'):
			st = label_settings[lbl]['sounds_type']
	var folder: String = sounds_type.get(str(st), sounds_type['none'])
	# 默认打字音比角色音低 6dB（原版 typer_key -6 / 角色音 0）
	var db := -6.0 if folder == sounds_type['none'] else 0.0
	var p := Sound.play_random(folder, db)
	if p != null and sounds_pitch.has(str(st)):
		p.pitch_scale = sounds_pitch[str(st)]

## 清除打字文本（原版 clear_typed / delete_text_by_tag 等价）。
## tag 空串清全部产出物；非空按标签扫场上物件回收——
## 用户手工打的同名标签物件也会被扫到（标签即清除范围）
func clear(tag: String) -> void:
	if tag == '':
		_free_items_by_tag(typed_marker)
	else:
		_free_items_by_tag(tag)
	typing = false
	waiting = false
	current_item = null
	buffer = ''
	labels = []
	_free_anim()
	_release_wait()

## 按标签扫场上物件并回收：
## 无名（引擎自动命名 '@Item@N'）= 动态产物 → 移出视野后释放；
## 有名 = 关卡里指定的实物 → 只停到界外，不释放（数据保留，可被 '$' 再引用）。
func _free_items_by_tag(tag: String) -> void:
	if GameData.base_map == null or not is_instance_valid(GameData.base_map):
		return
	for it in GameData.base_map.Items.get_children():
		if it is Item and it.tags.has(tag):
			it.pos = park_cell   # 先移出视野（queue_free 帧末才生效）
			# 回收即脱离打字机：摘掉 _typed，否则有名物件被 '&' 引用回场后
			# 仍算产出物，会被下一次 clear('') 误清。
			it.tags.erase(typed_marker)
			if it.is_anonymous():
				it.queue_free()

## is_dialog_end 确认清场：原版无此机制（打字机从不自己清场），
## 清场一律走 clear()/clear_type 指令

## zh_cn 切换后的全局刷新：物件字面走 draw 渲染口自动转换，无需操作
func refresh_translation() -> void:
	pass
