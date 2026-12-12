class_name ItemTypes
## 编辑器 = 翻译官（用户定案）：内核怎么实现，编辑器就怎么做。
## 内核只有一种物件（地图组 items_init_table 条目），编辑器把它拆成
## 多个"受限物件"预设降低上手门槛——但预设只是预填字段的模板，
## 落格产物 100% 是内核合法物件条目，编辑器不发明任何游戏逻辑字段。
##
## 物件条目字段全集与缺省值 = component/script/base_map.gd init_item()
## 的 ob.get(...) 逐条对照（内核权威，勿在编辑器里另立字段）。
## 打字机指令出处 = command_interpreter.gd：
##   type    —— 接字典参数，text/texts 必填（'打字机' 中文别名）
##   clear_type —— 接字符串参数（目标 tag）（'清除打字机' 中文别名）
## 预填指令均核实过内核中文别名表：循环灯→loop_light、变量→var、
## 拆字器→unpack、淡出删除→fade_out、溶解删除→dissolve、删除物件→del_item。

const C_CYAN := Color(0.15, 0.75, 0.85, 1)
const C_RED := Color(1.0, 0.35, 0.35, 1)
const C_YELLOW := Color(1, 1, 0, 1)
const C_WHITE := Color(1, 1, 1, 1)
const C_AQUA := Color(0, 1, 1, 1)

## 内核物件缺省条目（init_item 的 ob.get 缺省值 + 必填项）
static func item_defaults() -> Dictionary:
	return {
		'name': '',
		'text': '',
		'pos': [0, 0],
		'text_color': '#FFFFFFFF',
		'backrect_opacity': 1.0,
		'opacity': 1.0,
		'can_push': false,
		'can_delete': false,
		'can_split': false,
		'allow_push_ability': false,
		'allow_delete_ability': false,
		'allow_split_ability': false,
		'command_list': '',
		'fusion_table': '',
		'layer': 'mid',
		'tags': [],
		'tilt_effect': false,
		'animation': false,
		'level': 0,
		'show_direction_marker': false,
		'footsteps': false,
	}

# ---------------- 自定义物件（地图包/编辑器文件/自定义物件/<预设名>.json） ----------------
## 自定义物件 = 一份"预设"，放出来的实例仍是普通高级/汇编物件（多一个编辑器才认识的
## custom 字段指向预设名）。预设里的属性默认全部只读；只有在这里勾选为「可写」的
## 分组，实例才能单独改，并且改过之后不再跟随预设同步（可还原回预设值）。
##
## 一组可以覆盖多个内核字段：字面外观 = text + text_color + animation —— 检查器里
## 这三个值由同一个 text_appearance 组件编辑，拆开会出现"改了字却顺手改了颜色"的
## 半覆盖状态，所以按组件分组。
const CUSTOM_WRITABLE_GROUPS: Array = [
	{'id': 'text', 'label': '字面外观（字面 / 颜色 / 动画）', 'fields': ['text', 'text_color', 'animation'],
	 'spec': {'type': 'text_appearance', 'label': '字面', 'min_height': 82}},
	{'id': 'opacity', 'label': '字面不透明度', 'fields': ['opacity'],
	 'spec': {'type': 'slider', 'key': 'opacity', 'label': '字面不透明度', 'tooltip': '内核字段：opacity'}},
	{'id': 'backrect_opacity', 'label': '背景块不透明度', 'fields': ['backrect_opacity'],
	 'spec': {'type': 'slider', 'key': 'backrect_opacity', 'label': '背景块不透明度', 'tooltip': '内核字段：backrect_opacity'}},
	{'id': 'tilt_effect', 'label': '倾斜效果', 'fields': ['tilt_effect'],
	 'spec': {'type': 'switch_group', 'key': 'tilt_effect', 'group': [false], 'labels': ['倾斜效果']}},
	{'id': 'show_direction_marker', 'label': '显示方向标记', 'fields': ['show_direction_marker'],
	 'spec': {'type': 'switch_group', 'key': 'show_direction_marker', 'group': [false], 'labels': ['显示方向标记']}},
	{'id': 'footsteps', 'label': '脚步声', 'fields': ['footsteps'],
	 'spec': {'type': 'switch_group', 'key': 'footsteps', 'group': [false], 'labels': ['脚步声']}},
	{'id': 'layer', 'label': '图层', 'fields': ['layer'],
	 'spec': {'type': 'mode_input', 'key': 'layer', 'option': ['back', 'mid', 'front'], 'labels': ['背景', '主景', '前景'], 'selected': 1, 'label': '图层'}},
	{'id': 'level', 'label': '层级', 'fields': ['level'],
	 'spec': {'type': 'short_text', 'key': 'level', 'label': '层级', 'numeric': true}},
	{'id': 'can_push', 'label': '可被推动', 'fields': ['can_push'],
	 'spec': {'type': 'switch_group', 'key': 'can_push', 'group': [false], 'labels': ['可被推动']}},
	{'id': 'can_delete', 'label': '可被删除', 'fields': ['can_delete'],
	 'spec': {'type': 'switch_group', 'key': 'can_delete', 'group': [false], 'labels': ['可被删除']}},
	{'id': 'can_split', 'label': '可被拆分', 'fields': ['can_split'],
	 'spec': {'type': 'switch_group', 'key': 'can_split', 'group': [false], 'labels': ['可被拆分']}},
	{'id': 'allow_push_ability', 'label': '赋予推动能力', 'fields': ['allow_push_ability'],
	 'spec': {'type': 'switch_group', 'key': 'allow_push_ability', 'group': [false], 'labels': ['赋予推动能力']}},
	{'id': 'allow_delete_ability', 'label': '赋予删除能力', 'fields': ['allow_delete_ability'],
	 'spec': {'type': 'switch_group', 'key': 'allow_delete_ability', 'group': [false], 'labels': ['赋予删除能力']}},
	{'id': 'allow_split_ability', 'label': '赋予拆分能力', 'fields': ['allow_split_ability'],
	 'spec': {'type': 'switch_group', 'key': 'allow_split_ability', 'group': [false], 'labels': ['赋予拆分能力']}},
	{'id': 'tags', 'label': '标签', 'fields': ['tags'],
	 'spec': {'type': 'short_text', 'key': 'tags', 'label': '标签', 'placeholder_text': 'tag1, tag2'}},
	{'id': 'fusion_table', 'label': '组合表', 'fields': ['fusion_table'],
	 'spec': {'type': 'text_input', 'key': 'fusion_table', 'label': '组合表', 'min_height': 92}},
]

## 预设注册表（预设名 → {base, writable, macros, item}）。编辑器加载地图包时灌入。
static var CUSTOM_PRESETS: Dictionary = {}

## 用当前地图包的自定义预设重建 PRESETS / TOOL_STYLES 里的 dynamic 条目。
## 标准预设原样保留；自定义条目的 key 是 "custom:<预设名>"。
static func set_custom_presets(presets: Dictionary) -> void:
	for key in PRESETS.keys():
		if str(key).begins_with('custom:'):
			PRESETS.erase(key)
			TOOL_STYLES.erase(key)
	CUSTOM_PRESETS = presets
	for raw_name in presets:
		var name := str(raw_name)
		var cp: Dictionary = presets[raw_name]
		var item: Dictionary = cp.get('item', {})
		var glyph := palette_glyph(str(item.get('text', '物')))
		var col := Color.WHITE
		var html := str(item.get('text_color', '#FFFFFFFF'))
		if Color.html_is_valid(html):
			col = Color.html(html)
		PRESETS['custom:' + name] = {
			'label': name,
			'char': glyph,
			'color': col,
			'item': item,
			'fields': _basic_fields(),
			'advanced': true,
			'custom': name,
		}
		TOOL_STYLES['custom:' + name] = {'text': glyph, 'color': col}

## 物件栏显示用字面：实际换行、&、字面 \n 与 /n 全部去掉，保留前两个字。
## 物件栏是单行按钮，长字面/换行会把按钮撑坏。
static func palette_glyph(text: String) -> String:
	var s := text.replace('\r', '').replace('\n', '')
	s = s.replace('\\n', '').replace('/n', '')
	s = s.replace('&', '')
	s = s.strip_edges()
	if s.is_empty():
		return '物'
	return s.substr(0, 2)

static func custom_preset_of(it: Dictionary) -> Dictionary:
	return CUSTOM_PRESETS.get(str(it.get('custom', '')), {})

static func custom_group_of_key(key: String) -> Dictionary:
	for g in CUSTOM_WRITABLE_GROUPS:
		if (g['fields'] as Array).has(key):
			return g
	return {}

static func _custom_group_by_id(gid: String) -> Dictionary:
	for g in CUSTOM_WRITABLE_GROUPS:
		if str(g['id']) == gid:
			return g
	return {}

## 预设编辑器的字段表：高级/汇编全字段，去掉名称与坐标（预设只管默认属性与内容）
static func preset_editor_specs(item: Dictionary, base: String, resources: Dictionary = {}, macros: Array = []) -> Array:
	var out: Array = []
	for s in _full_fields(base == 'program'):
		var t := str(s.get('type', ''))
		var k := str(s.get('key', ''))
		if k in ['name', 'pos'] or t in ['item_name_field', 'item_name_input', 'pos_input', 'button', 'convert_advanced_item']:
			continue
		out.append(s)
	return _fill(out, item, {'items': [], 'bindings': [], 'resources': resources,
			'current_item_id': -1, 'custom_macros': macros})

## 自定义实例的检查器：名称（永远可改）+ 预设开放的可写分组 + 删除
static func custom_specs(it: Dictionary, resources: Dictionary = {}) -> Array:
	var cname := str(it.get('custom', ''))
	var cp: Dictionary = CUSTOM_PRESETS.get(cname, {})
	var base := str(cp.get('base', it.get('preset', 'advanced')))
	var writable: Array = cp.get('writable', [])
	var specs: Array = [
		{'type': 'label', 'text': '自定义物件 · ' + cname, 'header': true,
		 'subtext': '基础：' + ('汇编物件' if base == 'program' else '高级物件') + ' · 修改预设会同步所有此类物件'},
	]
	specs.append_array(_fill(_name_fields(), it))
	var macros: Array = cp.get('macros', [])
	if not macros.is_empty():
		specs.append({'type': 'label', 'text': '常量宏参数', 'section': true})
		var values := custom_macro_values(it, cp)
		for macro in macros:
			var macro_name := str(macro.get('name', ''))
			if macro_name.is_empty():
				continue
			specs.append({'type': 'short_text', 'key': 'custom_macro:' + macro_name,
				'label': macro_name, 'text': str(values.get(macro_name, '')),
				'tooltip': '直接替换源码中的 ${' + macro_name + '} · 默认值：' + str(macro.get('value', ''))})
			specs.append({'type': 'button', 'text': '还原默认宏值 · ' + macro_name,
				'call_func_name': 'revert_custom_macro', 'group': macro_name, 'kind': 'ghost'})
	specs.append({'type': 'label', 'text': '可改属性', 'section': true})
	var any := false
	for g in CUSTOM_WRITABLE_GROUPS:
		var gid := str(g['id'])
		if not writable.has(gid):
			continue
		any = true
		specs.append_array(_fill([g['spec']], it))
		# 还原按钮常驻：改值时不重建面板（拖滑块/打字会断），按钮留着随时可点
		specs.append({
			'type': 'button',
			'text': '还原预设值 · ' + str(g['label']),
			'call_func_name': 'revert_custom_group',
			'group': gid,
			'kind': 'ghost',
		})
	if not any:
		specs.append({'type': 'label', 'text': '这个预设没有开放任何可写属性，全部跟随预设。', 'size': 10})
	specs.append({'type': 'label', 'text': '物件操作', 'section': true})
	specs.append({'type': 'button', 'text': '删除物件', 'call_func_name': 'delete_item', 'kind': 'danger'})
	return specs

## 预设 → 实例同步：可写且已被实例覆盖的分组跳过，其余字段全部盖成预设值。
## 位置/名称/内部编辑器字段永远保留实例自己的。
static func apply_custom_preset(it: Dictionary, preset: Dictionary) -> void:
	var src: Dictionary = preset.get('item', {})
	var writable: Array = preset.get('writable', [])
	var overrides: Dictionary = it.get('custom_overrides', {})
	var grouped: Dictionary = {}
	for g in CUSTOM_WRITABLE_GROUPS:
		var gid := str(g['id'])
		var fields: Array = g['fields']
		for k in fields:
			grouped[k] = true
		if bool(overrides.get(gid, false)) and writable.has(gid):
			continue
		for k in fields:
			if src.has(k):
				it[k] = _copy_value(src[k])
	# 不归任何分组的字段（命令、组合表之外的其它内核字段）一律跟随预设
	for k in src:
		if k in ['name', 'pos', 'id', 'preset', 'custom', 'custom_overrides', 'custom_macros'] or grouped.has(k):
			continue
		it[k] = _copy_value(src[k])
	# 预设不再开放的覆盖标记清掉（值已经被上面的同步盖回）
	for gid in overrides.keys():
		var g := _custom_group_by_id(str(gid))
		if g.is_empty() or not writable.has(str(gid)):
			overrides.erase(gid)
	it['custom_overrides'] = overrides
	it['preset'] = str(preset.get('base', it.get('preset', 'advanced')))
	materialize_custom_macros(it, preset)

## 宏默认值 + 实例覆盖值。只有预设仍声明的宏会被采用，删除的宏不会残留覆盖。
static func custom_macro_values(it: Dictionary, preset: Dictionary) -> Dictionary:
	var values: Dictionary = {}
	for macro in preset.get('macros', []):
		var name := str(macro.get('name', ''))
		if not name.is_empty():
			values[name] = str(macro.get('value', ''))
	var overrides: Dictionary = it.get('custom_macros', {})
	for name in values.keys():
		if overrides.has(name):
			values[name] = str(overrides[name])
	return values

## 在预设原始源码上进行一次性 ${宏名} 替换；插入内容里的 ${...} 不会递归展开。
static func materialize_custom_macros(it: Dictionary, preset: Dictionary) -> void:
	var source := str((preset.get('item', {}) as Dictionary).get('command_list', it.get('command_list', '')))
	var values := custom_macro_values(it, preset)
	var regex := RegEx.new()
	regex.compile('\\$\\{([^{}]*)\\}')
	var output := ''
	var cursor := 0
	for found in regex.search_all(source):
		output += source.substr(cursor, found.get_start() - cursor)
		var name := found.get_string(1)
		output += str(values.get(name, found.get_string()))
		cursor = found.get_end()
	output += source.substr(cursor)
	it['command_list'] = output
	var overrides: Dictionary = (it.get('custom_macros', {}) as Dictionary).duplicate(true)
	for name in overrides.keys():
		if not values.has(name):
			overrides.erase(name)
	it['custom_macros'] = overrides

static func set_custom_macro(it: Dictionary, name: String, value: String) -> void:
	var preset := custom_preset_of(it)
	var default_value := ''
	for macro in preset.get('macros', []):
		if str(macro.get('name', '')) == name:
			default_value = str(macro.get('value', ''))
			break
	var overrides: Dictionary = it.get('custom_macros', {})
	if value == default_value:
		overrides.erase(name)
	else:
		overrides[name] = value
	it['custom_macros'] = overrides
	materialize_custom_macros(it, preset)

static func revert_custom_macro(it: Dictionary, name: String) -> void:
	var overrides: Dictionary = it.get('custom_macros', {})
	overrides.erase(name)
	it['custom_macros'] = overrides
	materialize_custom_macros(it, custom_preset_of(it))

## 实例把某个分组还原成预设值并去掉覆盖标记
static func revert_custom_group(it: Dictionary, gid: String) -> void:
	var g := _custom_group_by_id(gid)
	var cp := custom_preset_of(it)
	var src: Dictionary = cp.get('item', {})
	for k in (g.get('fields', []) as Array):
		if src.has(k):
			it[k] = _copy_value(src[k])
	var overrides: Dictionary = it.get('custom_overrides', {})
	overrides.erase(gid)
	it['custom_overrides'] = overrides

static func _copy_value(v: Variant) -> Variant:
	if v is Array:
		return (v as Array).duplicate(true)
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return v

## 玩家 = 内核 player_init_data，名称固定 player，编辑器里不可删除。
## 注意与普通物件缺省值的差别来自内核本身：init_player 的
## animation / show_direction_marker / footsteps 缺省都是 true
## （allow_*_ability 三项在 player_init_data 里也是 true），这里逐条对齐，
## 不跟随普通物件的 false。
static func player_defaults() -> Dictionary:
	return {
		'text': '我',
		'pos': [1, 1],
		'command_list': '',
		'fusion_table': '',
		'text_color': '#FFFFFFFF',
		'backrect_opacity': 1.0,
		'opacity': 1.0,
		'can_push': false,
		'can_delete': false,
		'can_split': false,
		'allow_push_ability': true,
		'allow_delete_ability': true,
		'allow_split_ability': true,
		'layer': 'mid',
		'tags': [],
		'tilt_effect': false,
		'animation': true,
		'level': 1,
		'show_direction_marker': true,
		'footsteps': true,
	}

## 玩家检查器：名称固定 player，不提供改名与删除。
static func player_specs(player: Dictionary, items: Array = [], resources: Dictionary = {}) -> Array:
	var context := {'items': items, 'bindings': variable_bindings(items), 'resources': resources, 'current_item_id': 0}
	return _fill([
		{'type': 'label', 'text': '玩家', 'header': true, 'subtext': '内核保留名称 player · 默认存在且不可删除'},
		{'type': 'label', 'text': '字面外观', 'section': true},
		{'type': 'text_appearance', 'label': '字面', 'min_height': 82},
		{'type': 'slider', 'key': 'opacity', 'label': '字面不透明度', 'tooltip': '内核字段：opacity'},
		{'type': 'slider', 'key': 'backrect_opacity', 'label': '背景块不透明度', 'tooltip': '内核字段：backrect_opacity'},
		{'type': 'switch_group', 'key': 'tilt_effect', 'group': [false], 'labels': ['倾斜效果'], 'tooltip': '内核字段：tilt_effect'},
		{'type': 'switch_group', 'key': 'show_direction_marker', 'group': [false], 'labels': ['显示方向标记'], 'tooltip': '内核字段：show_direction_marker'},
		{'type': 'switch_group', 'key': 'footsteps', 'group': [false], 'labels': ['脚步声'], 'tooltip': '内核字段：footsteps'},
		{'type': 'label', 'text': '位置与图层', 'section': true},
		{'type': 'pos_input', 'key': 'pos', 'label': '坐标', 'tooltip': '与画布拖动同步'},
		{'type': 'mode_input', 'key': 'layer', 'option': ['back', 'mid', 'front'], 'labels': ['背景', '主景', '前景'], 'selected': 1, 'label': '图层'},
		{'type': 'short_text', 'key': 'level', 'label': '层级', 'placeholder_text': '0', 'numeric': true},
		{'type': 'label', 'text': '能力与组合', 'section': true},
		{'type': 'switch_group', 'key': 'allow_push_ability', 'group': [false], 'labels': ['拥有推动能力']},
		{'type': 'switch_group', 'key': 'allow_delete_ability', 'group': [false], 'labels': ['拥有删除能力']},
		{'type': 'switch_group', 'key': 'allow_split_ability', 'group': [false], 'labels': ['拥有拆分能力']},
		{'type': 'text_input', 'key': 'fusion_table', 'label': '融合表', 'min_height': 92, 'tooltip': '内核字段：fusion_table'},
		{'type': 'label', 'text': '行为', 'section': true},
		{'type': 'behavior_blocks', 'key': 'command_list', 'allow_trigger': true, 'allow_asm': true, 'allowed_ops': CommandBlocks.COMMAND_ORDER, 'title': '玩家行为', 'description': '四种基础触发可独立多选或全不选，已选触发共享同一组积木。'},
	], player, context)

## 普通预设只暴露外观与位置；行为由专用积木卡负责，不显示原始事件段。
static func _basic_fields() -> Array:
	return [
		{'type': 'label', 'text': '字面外观', 'section': true},
		{'type': 'text_appearance', 'label': '字面', 'min_height': 82},
		{'type': 'label', 'text': '位置与图层', 'section': true},
		{'type': 'pos_input', 'key': 'pos', 'label': '坐标'},
		{'type': 'mode_input', 'key': 'layer', 'option': ['back', 'mid', 'front'], 'labels': ['背景', '主景', '前景'], 'selected': 1, 'label': '图层', 'tooltip': '内核字段：layer'},
	]

## 20 种物件预设（对应物件栏 20 个按钮）。
## 每项：t=类型id / label=显示名 / char=物字 / col=工具色 / html=物字色 /
##       cmd=预填事件段(可空) / attr=内核物件字段覆盖(如 can_push) / advanced=全字段页
## 只有已核实语义的预设才预填行为；其余保留内核缺省字段。
## 所有预填事件头都独占一行，普通页不直接暴露 command_list。
static func _build_presets() -> Dictionary:
	var defs := [
		{'t':'citizen', 'label':'平民', 'char':'民', 'col':C_WHITE, 'html':'#FFFFFFFF', 'cmd':'on_start:\n\tadd_move_event &self, {"command":"wait","args":[20]}\n\tadd_move_event &self, {"command":"rand_move","args":[]}\n\tloop_move &self, true\n\tstart_move &self'},
		{'t':'stone', 'label':'石头', 'char':'石', 'col':C_WHITE, 'html':'#FFFFFFFF'},
		{'t':'typewriter', 'label':'打字机', 'char':'打', 'col':C_CYAN, 'html':'#26C0D9', 'cmd':'on_call:\n\ttype {"text":""}'},
		{'t':'clear_typewriter', 'label':'清除打字机', 'char':'打', 'col':C_RED, 'html':'#FF5959', 'cmd':'on_call:\n\tclear_type ""'},
		{'t':'split', 'label':'拆字物件', 'char':'拆', 'col':C_YELLOW, 'html':'#FFFF00FF', 'attr':{'can_split':true}},
		{'t':'group', 'label':'组字物件', 'char':'组', 'col':C_YELLOW, 'html':'#FFFF00FF'},
		{'t':'sentence', 'label':'成句物件', 'char':'句', 'col':C_YELLOW, 'html':'#FFFF00FF'},
		{'t':'sentence_bad', 'label':'红句物件', 'char':'句', 'col':C_RED, 'html':'#FF0000FF'},
		{'t':'pushable', 'label':'可推物件', 'char':'推', 'col':C_WHITE, 'html':'#FFFFFFFF', 'attr':{'can_push':true}},
		{'t':'deletable', 'label':'可删物件', 'char':'删', 'col':C_WHITE, 'html':'#FFFFFFFF', 'attr':{'can_delete':true}},
		{'t':'loop_light', 'label':'循环灯', 'char':'灯', 'col':C_WHITE, 'html':'#FFFFFFFF', 'cmd':'on_start:\n\tloop_light &self'},
		{'t':'audio', 'label':'音效物件', 'char':'音', 'col':C_AQUA, 'html':'#00FFFFFF'},
		{'t':'effect', 'label':'特效物件', 'char':'效', 'col':C_AQUA, 'html':'#00FFFFFF'},
		{'t':'dissolve', 'label':'溶解删除', 'char':'溶', 'col':C_YELLOW, 'html':'#FFFF00FF', 'cmd':'on_call:\n\tdissolve &self, 20'},
		{'t':'del_item', 'label':'删除物件', 'char':'删', 'col':C_YELLOW, 'html':'#FFFF00FF', 'cmd':'on_call:\n\tdel_item &self'},
		{'t':'fade_out', 'label':'淡出', 'char':'淡', 'col':C_YELLOW, 'html':'#FFFF00FF', 'cmd':'on_call:\n\tfade_out &self, 20'},
		{'t':'advanced', 'label':'高级物件', 'char':'物', 'col':C_WHITE, 'html':'#FFFFFFFF', 'advanced':true},
		{'t':'program', 'label':'汇编物件', 'char':'编', 'col':C_WHITE, 'html':'#FFFFFFFF', 'advanced':true},
		{'t':'var_number', 'label':'变量', 'char':'变量', 'col':C_YELLOW, 'html':'#FFFF00FF', 'cmd':'on_start:\n\tgvar var_1, 0'},
		{'t':'var_bool', 'label':'开关', 'char':'开关', 'col':C_YELLOW, 'html':'#FFFF00FF', 'cmd':'on_start:\n\tgvar switch_1, true'},
		{'t':'var_const', 'label':'常量', 'char':'常量', 'col':C_YELLOW, 'html':'#FFFF00FF', 'cmd':'on_start:\n\tgvar const_1, 0'},
	]
	var out := {}
	for d in defs:
		var tid := str(d['t'])
		var it: Dictionary = item_defaults()
		it['text'] = str(d['char'])
		it['text_color'] = str(d['html'])
		if d.has('cmd'):
			it['command_list'] = str(d['cmd'])
		if d.has('attr'):
			for k in (d['attr'] as Dictionary):
				it[k] = d['attr'][k]
		out[tid] = {
			'label': str(d['label']),
			'char': str(d['char']),
			'color': d['col'],
			'item': it,
			'fields': _basic_fields(),
			'advanced': bool(d.get('advanced', false)),
		}
	return out

## 加载时构建：预设表 + 物件栏按钮/拖拽预览/舞台虚影共用的外观表
static var PRESETS := _build_presets()
static var TOOL_STYLES := _build_tool_styles()

static func _build_tool_styles() -> Dictionary:
	var out := {}
	for pid in PRESETS:
		var p: Dictionary = PRESETS[pid]
		out[pid] = {'text': str(p['char']), 'color': p['color']}
	return out

static func has_type(t: String) -> bool:
	return PRESETS.has(t)

## 名称是内核节点名：放置、粘贴和改名共用同一套查重规则。
static func unique_name(requested: String, items: Array, exclude_id: int = -1) -> String:
	var desired := requested.strip_edges()
	if desired.is_empty():
		return ''
	var editing_player := false
	for it in items:
		if int(it.get('id', -1)) == exclude_id and str(it.get('name', '')) == 'player':
			editing_player = true
			break
	if desired == 'player':
		return 'player' if editing_player else ''
	if not _name_taken(desired, items, exclude_id):
		return desired
	var base := desired
	var re := RegEx.new()
	if re.compile('^(.+)（\\d+）$') == OK:
		var match := re.search(desired)
		if match != null:
			base = match.get_string(1).strip_edges()
	if base.is_empty() or base == 'player':
		base = '物件'
	var index := 2
	while _name_taken('%s（%d）' % [base, index], items, exclude_id):
		index += 1
	return '%s（%d）' % [base, index]

static func _name_taken(candidate: String, items: Array, exclude_id: int) -> bool:
	for it in items:
		if int(it.get('id', -1)) != exclude_id and str(it.get('name', '')) == candidate:
			return true
	return false

## 落格：产内核合法条目；同名时追加全角编号。
static func place_item(preset_id: String, x: int, y: int, items: Array = []) -> Dictionary:
	# 自定义物件：实例是普通高级/汇编物件 + custom 指向预设 + 独立覆盖表
	if preset_id.begins_with('custom:'):
		var cname := preset_id.substr(7)
		var cp: Dictionary = CUSTOM_PRESETS.get(cname, {})
		if cp.is_empty():
			return {}
		var cit: Dictionary = (cp.get('item', {}) as Dictionary).duplicate(true)
		cit['pos'] = [x, y]
		cit['name'] = unique_name(cname, items)
		cit['preset'] = str(cp.get('base', 'advanced'))
		cit['custom'] = cname
		cit['custom_overrides'] = {}
		cit['custom_macros'] = {}
		materialize_custom_macros(cit, cp)
		ensure_unique_binding(cit, items)
		return cit
	var p: Dictionary = PRESETS.get(preset_id, {})
	if p.is_empty():
		return {}
	var it: Dictionary = (p.get('item', {}) as Dictionary).duplicate(true)
	it['pos'] = [x, y]
	it['name'] = unique_name(str(p.get('label', '物件')), items)
	it['preset'] = preset_id
	ensure_unique_binding(it, items)
	return it

static func _name_fields() -> Array:
	return [{'type': 'item_name_input', 'key': 'name', 'label': '物件名', 'commit': true, 'placeholder_text': '可被指令引用的唯一名称', 'tooltip': '回车或失焦提交 · 重名自动追加全角编号'}]

## 普通 = 专用行为卡；高级 = 共享多触发积木；汇编 = 完整内核源码。
static func specs_for(it: Dictionary, items: Array = [], resources: Dictionary = {}) -> Array:
	# 自定义物件优先：它同时带 preset=advanced/program，但检查器只暴露预设开放的可写项
	var cname := str(it.get('custom', ''))
	if cname != '' and CUSTOM_PRESETS.has(cname):
		return custom_specs(it, resources)
	var context := {'items': items, 'bindings': variable_bindings(items), 'resources': resources, 'current_item_id': int(it.get('id', -1))}
	var pid := str(it.get('preset', ''))
	var p: Dictionary = PRESETS.get(pid, {})
	var specs: Array = []
	var is_full := pid in ['advanced', 'program'] or p.is_empty()
	if pid == 'advanced':
		specs.append_array(advanced_specs(it, items, resources))
	elif pid == 'program' or p.is_empty():
		# 没有 preset 的旧物件可能含自由代码，按汇编页保护。
		specs.append_array(assembler_specs(it, items, resources))
	else:
		specs.append({'type': 'label', 'text': str(p.get('label', '')), 'header': true, 'subtext': '专用物件 · 修改即时应用到画布'})
		specs.append_array(_fill(_name_fields(), it))
		specs.append_array(_fill(p.get('fields', []), it))
		specs.append_array(_fill(_preset_attribute_fields(pid), it))
		var locked_note := _locked_sequence_note(pid)
		if locked_note != '':
			specs.append({'type': 'label', 'text': '行为', 'section': true})
			specs.append({'type': 'label', 'text': locked_note, 'size': 10})
		else:
			var behavior := _behavior_spec(pid)
			if not behavior.is_empty():
				specs.append({'type': 'label', 'text': '行为', 'section': true})
				specs.append_array(_fill([behavior], it, context))
	specs.append({'type': 'label', 'text': '物件操作', 'section': true})
	if not is_full:
		specs.append({'type': 'convert_advanced_item', 'text': '转换为高级物件'})
	specs.append({'type': 'button', 'text': '删除物件', 'call_func_name': 'delete_item', 'kind': 'danger'})
	return specs

static func _preset_attribute_fields(pid: String) -> Array:
	var fields: Array = []
	match pid:
		'pushable':
			fields.append({'type': 'switch_group', 'key': 'can_push', 'group': [false], 'labels': ['可被推动'], 'tooltip': '内核字段：can_push'})
		'deletable':
			fields.append({'type': 'switch_group', 'key': 'can_delete', 'group': [false], 'labels': ['可被删除'], 'tooltip': '内核字段：can_delete'})
		'split':
			fields.append({'type': 'switch_group', 'key': 'can_split', 'group': [false], 'labels': ['可被拆分'], 'tooltip': '内核字段：can_split'})
	if not fields.is_empty():
		fields.push_front({'type': 'label', 'text': '互动能力', 'section': true})
	return fields

## 基础物件与规则型物件的 command_list 不开放编辑，避免误删后物件失效。
static func _locked_sequence_note(pid: String) -> String:
	match pid:
		'citizen', 'stone':
			return '基础物件的事件序列已锁定，防止误删；需要修改请点击下方「转换为高级物件」。'
		'split':
			return '拆字物件代表「添加拆字规则」的指令，没有可编辑的事件序列；需要自定义行为请转换为高级物件。'
		'group':
			return '组字物件代表「添加组字规则」的指令，没有可编辑的事件序列；需要自定义行为请转换为高级物件。'
		'sentence', 'sentence_bad':
			return '成句物件代表「添加成句规则」的指令，没有可编辑的事件序列；需要自定义行为请转换为高级物件。'
		_:
			return ''

static func _behavior_spec(pid: String) -> Dictionary:
	var behavior := {'type': 'behavior_blocks', 'key': 'command_list', 'single': true, 'allow_asm': false}
	match pid:
		'citizen':
			behavior.merge({'fixed_trigger': 'on_start', 'single': false, 'allowed_ops': ['add_move_event', 'loop_move', 'start_move'], 'title': '循环移动', 'description': '按顺序配置移动序列。默认等待 20 tick，再随机方向移动一格。'}, true)
		'typewriter':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['type'], 'title': '打字内容', 'description': '被其他物件调用时显示文字。'}, true)
		'clear_typewriter':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['clear_type'], 'title': '清除打字机', 'description': '按标签清除文字；空标签对应默认文字。'}, true)
		'loop_light':
			behavior.merge({'fixed_trigger': 'on_start', 'allowed_ops': ['loop_light'], 'title': '循环灯', 'description': '游戏开始时为指定物件开启循环灯。'}, true)
		'dissolve':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['dissolve'], 'title': '溶解删除', 'description': '设置目标与溶解所需 tick。'}, true)
		'del_item':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['del_item'], 'title': '删除物件', 'description': '被调用时立即删除指定物件。'}, true)
		'fade_out':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['fade_out'], 'title': '淡出删除', 'description': '设置目标与淡出所需 tick。'}, true)
		'audio':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['play_user_se', 'play_user_bgm'], 'title': '外置音频', 'description': '从地图包已导入的音频中选择，也可切换为文本填写路径。'}, true)
		'effect':
			behavior.merge({'fixed_trigger': 'on_call', 'allowed_ops': ['play_user_animation'], 'title': '外置动画', 'description': '选择单张图片或序列帧目录；更多参数可设置大小、位置、旋转、帧率与循环。'}, true)
		'var_number':
			behavior.merge({'fixed_trigger': 'on_start', 'allowed_ops': ['var', 'gvar'], 'profile': 'number', 'legacy_var_read_only': true, 'title': '初始化数值变量', 'description': '游戏开始时写入 GameData.vars；变量选择器显示物件名，内部 ASCII 名不会因中文改名而改变。'}, true)
		'var_bool':
			behavior.merge({'fixed_trigger': 'on_start', 'allowed_ops': ['var', 'gvar'], 'profile': 'bool', 'legacy_var_read_only': true, 'title': '初始化开关', 'description': '游戏开始时写入全局 true 或 false，可供其他物件的开关求值器读取。'}, true)
		'var_const':
			behavior.merge({'fixed_trigger': 'on_start', 'allowed_ops': ['var', 'gvar'], 'legacy_var_read_only': true, 'title': '初始化常量', 'description': '初始化后不应改写是编辑器约定；常量选择器输出稳定的内部变量名。'}, true)
		_:
			return {}
	return behavior

static func advanced_specs(it: Dictionary, items: Array = [], resources: Dictionary = {}) -> Array:
	var context := {'items': items, 'bindings': variable_bindings(items), 'resources': resources, 'current_item_id': int(it.get('id', -1))}
	return _fill(_full_fields(false), it, context)

static func assembler_specs(it: Dictionary, items: Array = [], resources: Dictionary = {}) -> Array:
	var context := {'items': items, 'bindings': variable_bindings(items), 'resources': resources, 'current_item_id': int(it.get('id', -1))}
	return _fill(_full_fields(true), it, context)

## 高级与汇编共享内核字段全集，只有行为编辑方式不同。
static func _full_fields(assembly: bool) -> Array:
	var title := '汇编物件' if assembly else '高级物件'
	var subtitle := '多触发独立代码 · 直接对应内核 Item' if assembly else '多选或零选触发 · 分类积木与类型化求值器'
	var fields: Array = [
		{'type': 'label', 'text': title, 'header': true, 'subtext': subtitle},
	]
	fields.append_array(_name_fields())
	fields.append_array([
		{'type': 'label', 'text': '字面外观', 'section': true},
		{'type': 'text_appearance', 'label': '字面', 'min_height': 82},
		{'type': 'slider', 'key': 'opacity', 'label': '字面不透明度', 'tooltip': '内核字段：opacity'},
		{'type': 'slider', 'key': 'backrect_opacity', 'label': '背景块不透明度', 'tooltip': '内核字段：backrect_opacity'},
		{'type': 'switch_group', 'key': 'tilt_effect', 'group': [false], 'labels': ['倾斜效果'], 'tooltip': '内核字段：tilt_effect'},
		{'type': 'switch_group', 'key': 'show_direction_marker', 'group': [false], 'labels': ['显示方向标记'], 'tooltip': '内核字段：show_direction_marker'},
		{'type': 'switch_group', 'key': 'footsteps', 'group': [false], 'labels': ['脚步声'], 'tooltip': '内核字段：footsteps'},
		{'type': 'label', 'text': '位置与图层', 'section': true},
		{'type': 'pos_input', 'key': 'pos', 'label': '坐标', 'tooltip': '内核字段：pos · 列 / 栏'},
		{'type': 'mode_input', 'key': 'layer', 'option': ['back', 'mid', 'front'], 'labels': ['背景', '主景', '前景'], 'selected': 1, 'label': '图层', 'tooltip': '内核字段：layer'},
		{'type': 'short_text', 'key': 'level', 'label': '层级', 'placeholder_text': '0', 'numeric': true, 'tooltip': '内核字段：level · 同图层内数值越大越靠上'},
		{'type': 'label', 'text': '互动能力', 'section': true},
		{'type': 'switch_group', 'key': 'can_push', 'group': [false], 'labels': ['可被推动'], 'tooltip': '内核字段：can_push'},
		{'type': 'switch_group', 'key': 'can_delete', 'group': [false], 'labels': ['可被删除'], 'tooltip': '内核字段：can_delete'},
		{'type': 'switch_group', 'key': 'can_split', 'group': [false], 'labels': ['可被拆分'], 'tooltip': '内核字段：can_split'},
		{'type': 'switch_group', 'key': 'allow_push_ability', 'group': [false], 'labels': ['赋予推动能力'], 'tooltip': '内核字段：allow_push_ability'},
		{'type': 'switch_group', 'key': 'allow_delete_ability', 'group': [false], 'labels': ['赋予删除能力'], 'tooltip': '内核字段：allow_delete_ability'},
		{'type': 'switch_group', 'key': 'allow_split_ability', 'group': [false], 'labels': ['赋予拆分能力'], 'tooltip': '内核字段：allow_split_ability'},
	])
	if assembly:
		fields.append({'type': 'label', 'text': '多触发代码', 'section': true})
		fields.append({'type': 'label', 'text': '事件头必须独占一行，多段共用指令流，需要独立结束时使用 return。行首输入自动补全操作码与 on_ 段名，Ctrl+Space 手动补全；括号自动配对，缩进为一个制表符。', 'size': 10})
		fields.append({'type': 'code_editor', 'key': 'command_list', 'mode': 'full', 'min_height': 280, 'placeholder_text': 'on_start:\n\t...\n\non_touch:\n\t...\n\treturn', 'tooltip': '保留完整内核 command_list，不限制触发段数量'})
	else:
		fields.append({'type': 'label', 'text': '行为积木', 'section': true})
		fields.append({'type': 'behavior_blocks', 'key': 'command_list', 'allow_trigger': true, 'allow_asm': true, 'allowed_ops': CommandBlocks.COMMAND_ORDER, 'title': '顺序行为', 'description': '四种基础触发可独立多选或全不选，已选触发共享同一组积木；每段自动 return，避免串段执行。'})
	fields.append({'type': 'label', 'text': '组合与标签', 'section': true})
	fields.append({'type': 'text_input', 'key': 'fusion_table', 'label': '组合表', 'min_height': 92, 'tooltip': '内核字段：fusion_table'})
	fields.append({'type': 'short_text', 'key': 'tags', 'label': '标签', 'placeholder_text': 'tag1, tag2', 'tooltip': '内核字段：tags · 使用逗号分隔'})
	return fields

## 把物件当前值预填进组件规格（内核字段值 → 组件初始参数）
static func _fill(fields: Array, it: Dictionary, context: Dictionary = {}) -> Array:
	var out: Array = []
	for s in fields:
		var c: Dictionary = s.duplicate(true)
		if str(c.get('type', '')) == 'text_appearance':
			c['text'] = str(it.get('text', ''))
			c['color'] = str(it.get('text_color', '#FFFFFFFF'))
			c['animation'] = bool(it.get('animation', false))
			out.append(c)
			continue
		var k := str(c.get('key', ''))
		if k != '' and it.has(k):
			var v = it[k]
			match str(c.get('type', '')):
				'behavior_blocks':
					c['source'] = str(v)
					c.merge(context, true)
				'code_editor':
					c['source'] = str(v)
					c.merge(context, true)
				'text_input', 'short_text', 'item_name_input':
					c['text'] = str(v)
				'pos_input':
					var pv: Array = v
					c['x'] = int(pv[0])
					c['y'] = int(pv[1])
				'mode_input':
					var opts: Array = c.get('option', [])
					c['selected'] = opts.find(str(v))
				'switch_group':
					c['group'] = [bool(v)] if v is bool else [false]
				'slider':
					c['value'] = clampf(float(v), 0.0, 1.0)
				_:
					pass
		out.append(c)
	return out

## 扫描真实 gvar 指令，选择器显示物件中文名并输出内部 ASCII 名。
static func variable_bindings(items: Array) -> Array:
	var out: Array = []
	var counts: Dictionary = {}
	var re := _gvar_regex()
	for it in items:
		for raw_line in str(it.get('command_list', '')).replace('\r\n', '\n').replace('\r', '\n').split('\n', false):
			var found := re.search(raw_line)
			if found == null:
				continue
			var internal_name := found.get_string(1)
			out.append({
				'name': internal_name,
				'kind': 'constant' if str(it.get('preset', '')) == 'var_const' else 'variable',
				'item_id': int(it.get('id', -1)),
				'item_name': str(it.get('name', '未命名物件')),
				'ambiguous': false,
			})
			counts[internal_name] = int(counts.get(internal_name, 0)) + 1
	for binding in out:
		binding['ambiguous'] = int(counts.get(str(binding['name']), 0)) > 1
	return out

static func _gvar_regex() -> RegEx:
	var re := RegEx.new()
	re.compile('^[\\t ]*(?:gvar|全局变量)[\\t ]+([A-Za-z_][A-Za-z0-9_]*)[\\t ]*,')
	return re

static func binding_name(it: Dictionary) -> String:
	var re := _gvar_regex()
	for raw_line in str(it.get('command_list', '')).replace('\r\n', '\n').replace('\r', '\n').split('\n', false):
		var found := re.search(raw_line)
		if found != null:
			return found.get_string(1)
	return ''

static func ensure_unique_binding(it: Dictionary, items: Array, exclude_id: int = -1) -> bool:
	var pid := str(it.get('preset', ''))
	if pid not in ['var_number', 'var_bool', 'var_const']:
		return false
	var current := binding_name(it)
	if current.is_empty() or not _binding_taken(current, items, exclude_id):
		return false
	var base: String = {'var_number': 'var', 'var_bool': 'switch', 'var_const': 'const'}[pid]
	var next := _available_binding_name(str(base), items, exclude_id)
	it['command_list'] = _replace_binding_name(str(it.get('command_list', '')), next)
	return true

static func _available_binding_name(base: String, items: Array, exclude_id: int = -1) -> String:
	var index := 1
	while _binding_taken('%s_%d' % [base, index], items, exclude_id):
		index += 1
	return '%s_%d' % [base, index]

static func _binding_taken(internal_name: String, items: Array, exclude_id: int) -> bool:
	var re := _gvar_regex()
	for it in items:
		if int(it.get('id', -1)) == exclude_id:
			continue
		for raw_line in str(it.get('command_list', '')).replace('\r\n', '\n').replace('\r', '\n').split('\n', false):
			var found := re.search(raw_line)
			if found != null and found.get_string(1) == internal_name:
				return true
	return false

static func _replace_binding_name(source: String, internal_name: String) -> String:
	var re := _gvar_regex()
	var lines := source.replace('\r\n', '\n').replace('\r', '\n').split('\n', true)
	for i in lines.size():
		var found := re.search(lines[i])
		if found != null:
			lines[i] = lines[i].substr(0, found.get_start(1)) + internal_name + lines[i].substr(found.get_end(1))
			break
	return '\n'.join(lines)

## 旧 var 只在用户明确点击迁移后改写；帧局部语义不会被静默替换。
static func migrate_global_variable(it: Dictionary, items: Array) -> bool:
	var pid := str(it.get('preset', ''))
	if pid not in ['var_number', 'var_bool', 'var_const']:
		return false
	var profile := 'number' if pid == 'var_number' else ('bool' if pid == 'var_bool' else '')
	var parsed := CommandBlocks.parse(str(it.get('command_list', '')), 'on_start', ['var'], profile, true, false)
	if not bool(parsed.get('ok', false)) or (parsed.get('blocks', []) as Array).size() != 1:
		return false
	var base: String = {'var_number': 'var', 'var_bool': 'switch', 'var_const': 'const'}[pid]
	var internal_name := _available_binding_name(str(base), items, int(it.get('id', -1)))
	var migrated := CommandBlocks.default_block('gvar')
	migrated['args'][0] = {'mode': 'single_text', 'value': internal_name}
	migrated['args'][1] = (parsed['blocks'][0]['args'][1] as Dictionary).duplicate(true)
	it['command_list'] = CommandBlocks.serialize({'triggers': ['on_start'], 'blocks': [migrated]})
	return true

## 检查器改值 → 内核物件条目（组件 value() → 内核字段类型）
static func apply_value(it: Dictionary, key: String, value: Variant) -> void:
	if key == 'pos' and value is Array and (value as Array).size() == 2:
		var pv: Array = value
		it['pos'] = [int(pv[0]), int(pv[1])]
		return
	match key:
		'can_push', 'can_delete', 'can_split', 'allow_push_ability', \
		'allow_delete_ability', 'allow_split_ability', 'tilt_effect', \
		'animation', 'show_direction_marker', 'footsteps':
			if value is bool:
				it[key] = value
			elif value is Array and (value as Array).size() > 0:
				it[key] = bool((value as Array)[0])
		'backrect_opacity', 'opacity':
			var f := float(str(value))
			it[key] = f if not is_nan(f) else 1.0
		'level':
			it[key] = int(str(value))
		'tags':
			var s := str(value).strip_edges()
			var arr: Array = []
			if s != '':
				for part in s.split(',', false):
					arr.append(part.strip_edges())
			it['tags'] = arr
		_:
			it[key] = value
