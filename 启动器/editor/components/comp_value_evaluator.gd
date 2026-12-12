class_name CompValueEvaluator
extends CompBase
## 一个参数的可切换求值器。value() 始终返回 {mode, value}，由 CommandBlocks 翻译为内核源码。

var _argument: Dictionary = {'mode': 'expression', 'value': ''}
var _modes: Array = []
var _mode_select: OptionButton
var _body: VBoxContainer
var _syncing := false

func _build() -> void:
	_argument = (spec.get('argument', _argument) as Dictionary).duplicate(true)
	_modes = (spec.get('modes', ['expression']) as Array).duplicate()
	var profile := str(spec.get('profile', ''))
	if profile in ['number', 'bool']:
		_modes = _modes.filter(func(mode): return mode in [profile, 'expression'])
	# 没有可用绑定时直接隐藏「变量 / 常量」，避免出现点了没反应的选项。
	var bindings: Array = spec.get('bindings', [])
	_modes = _modes.filter(func(mode):
		if mode == 'variable':
			return bindings.any(func(b): return str(b.get('kind', 'variable')) == 'variable' and not bool(b.get('ambiguous', false)))
		if mode == 'constant':
			return bindings.any(func(b): return str(b.get('kind', 'variable')) == 'constant' and not bool(b.get('ambiguous', false)))
		return true
	)
	# 常量宏只由自定义物件预设编辑器注入，普通高级物件不显示此求值类型。
	if not (spec.get('custom_macros', []) as Array).is_empty() and not _modes.has('macro'):
		_modes.append('macro')
	if _modes.is_empty():
		_modes = ['expression']
	if not _modes.has(str(_argument.get('mode', ''))):
		_argument = {'mode': str(_modes[0]), 'value': _default_value(str(_modes[0]))}
	var head := row()
	var title := CompBase.mk_label(str(spec.get('label', '参数')), CompBase.ui_font(), 10, EditorTheme.C_MUTED)
	title.custom_minimum_size = Vector2(64, 0)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	_mode_select = OptionButton.new()
	_mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_select.custom_minimum_size = Vector2(0, 27)
	_mode_select.add_theme_font_override('font', CompBase.ui_font())
	_mode_select.add_theme_font_size_override('font_size', 10)
	for mode in _modes:
		_mode_select.add_item(str(CommandBlocks.MODE_LABELS.get(str(mode), str(mode))))
		_mode_select.set_item_metadata(_mode_select.item_count - 1, str(mode))
	_mode_select.select(maxi(_modes.find(str(_argument.get('mode', ''))), 0))
	_mode_select.item_selected.connect(_on_mode_selected)
	head.add_child(_mode_select)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override('separation', 5)
	add_child(_body)
	_syncing = true
	_rebuild_editor()
	_syncing = false

func value() -> Variant:
	return _argument.duplicate(true)

func _on_mode_selected(index: int) -> void:
	if _syncing or index < 0:
		return
	var mode := str(_mode_select.get_item_metadata(index))
	if mode in ['variable', 'constant'] and _bindings_for(mode).is_empty():
		_syncing = true
		_mode_select.select(maxi(_modes.find(str(_argument.get('mode', ''))), 0))
		_syncing = false
		return
	_argument = {'mode': mode, 'value': _converted_value(mode, _argument.get('value'))}
	_syncing = true
	_rebuild_editor()
	_syncing = false
	_emit()

func _converted_value(mode: String, old: Variant) -> Variant:
	match mode:
		'number': return float(str(old)) if str(old).is_valid_float() else 0.0
		'bool': return old if old is bool else str(old) == 'true'
		'item': return str(old) if str(old).begins_with('&') else '&self'
		'direction': return str(old) if CommandBlocks.DIRECTIONS.has(str(old)) else 'up'
		'position':
			if old is Array and (old as Array).size() == 2:
				return old
			return (spec.get('position_default', [0, 0]) as Array).duplicate()
		'resource':
			var path := str(old) if old != null else ''
			if path.is_empty() and bool(spec.get('resource_allow_empty', false)):
				return ''
			for entry in _resources():
				if str(entry.get('path', '')) == path:
					return path
			return ''
		'color': return old if old is Array else [1.0, 1.0, 1.0, 1.0]
		'move_event': return old if old is Dictionary else CommandBlocks.default_move_event('wait')
		'json_array': return old if old == null or old is Array else null
		'variable', 'constant':
			var bindings := _bindings_for(mode)
			if str(old) != '' and bindings.any(func(binding): return str(binding.get('name', '')) == str(old)):
				return str(old)
			return str(bindings[0].get('name', '')) if not bindings.is_empty() else ''
		'macro':
			for macro in spec.get('custom_macros', []):
				if str(macro.get('name', '')) == str(old):
					return str(old)
			return _default_value('macro')
		'text', 'multiline', 'single_text': return str(old) if old != null else ''
		'expression':
			if old == null: return ''
			if old is String: return str(old)
			return JSON.stringify(old)
	return _default_value(mode)

func _default_value(mode: String) -> Variant:
	match mode:
		'number': return 0.0
		'bool': return false
		'item': return '&self'
		'direction': return 'up'
		'position': return (spec.get('position_default', [0, 0]) as Array).duplicate()
		'resource': return ''
		'color': return [1.0, 1.0, 1.0, 1.0]
		'move_event': return CommandBlocks.default_move_event('wait')
		'json_array': return null
		'macro':
			var macros: Array = spec.get('custom_macros', [])
			return str(macros[0].get('name', '')) if not macros.is_empty() else ''
	return ''

func _rebuild_editor() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var mode := str(_argument.get('mode', 'expression'))
	match mode:
		'number': _build_number()
		'bool': _build_bool()
		'text', 'single_text': _build_line(str(_argument.get('value', '')), _on_text)
		'multiline': _build_multiline()
		'item': _build_item()
		'resource': _build_resource()
		'macro': _build_macro()
		'variable', 'constant': _build_binding(mode)
		'direction': _build_direction()
		'position': _build_position()
		'color': _build_color()
		'move_event': _build_move_event()
		'json_array': _build_json_array()
		_: _build_expression()

func _build_number() -> void:
	var spin := SpinBox.new()
	spin.min_value = float(spec.get('min', -999999.0))
	spin.max_value = float(spec.get('max', 999999.0))
	spin.step = float(spec.get('step', 1.0 if str(spec.get('codec', '')) == 'int' else 0.1))
	spin.value = float(_argument.get('value', 0))
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size = Vector2(0, 28)
	spin.add_theme_font_override('font', CompBase.ui_font())
	spin.add_theme_font_size_override('font_size', 11)
	spin.value_changed.connect(func(value: float):
		if not _syncing:
			_argument['value'] = int(value) if str(spec.get('codec', '')) == 'int' else value
			_emit()
	)
	_body.add_child(spin)

func _build_bool() -> void:
	var toggle := CheckButton.new()
	toggle.text = '开启' if bool(_argument.get('value', false)) else '关闭'
	toggle.button_pressed = bool(_argument.get('value', false))
	toggle.add_theme_font_override('font', CompBase.ui_font())
	toggle.add_theme_font_size_override('font_size', 11)
	toggle.toggled.connect(func(pressed: bool):
		if not _syncing:
			_argument['value'] = pressed
			toggle.text = '开启' if pressed else '关闭'
			_emit()
	)
	_body.add_child(toggle)

func _build_line(value: String, callback: Callable) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = value
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(0, 28)
	edit.add_theme_font_override('font', CompBase.ui_font())
	edit.add_theme_font_size_override('font_size', 11)
	edit.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 4, 6))
	edit.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_TEAL, 1, 4, 6))
	edit.text_changed.connect(callback.bind(edit))
	_body.add_child(edit)
	return edit

func _build_multiline() -> void:
	var edit := TextEdit.new()
	edit.text = str(_argument.get('value', ''))
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.custom_minimum_size = Vector2(0, 76)
	edit.add_theme_font_override('font', CompBase.zpix_font())
	edit.add_theme_font_size_override('font_size', 15)
	edit.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 4, 6))
	edit.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_TEAL, 1, 4, 6))
	edit.text_changed.connect(func():
		if not _syncing:
			_argument['value'] = edit.text
			_emit()
	)
	_body.add_child(edit)

func _build_expression() -> void:
	var edit := _build_line(str(_argument.get('value', '')), _on_expression)
	edit.placeholder_text = '输入内核表达式'
	if str(edit.text).begins_with('&'):
		var warning := CompBase.mk_label('未找到这个物件引用，已按原始表达式保留。', CompBase.ui_font(), 10, EditorTheme.C_YELLOW)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(warning)

func _build_item() -> void:
	var option := _option()
	option.add_item('当前物件 · &self')
	option.set_item_metadata(0, '&self')
	for item in spec.get('items', []):
		var name := str(item.get('name', ''))
		if name.is_empty():
			continue
		option.add_item('%s · &%s' % [name, name])
		option.set_item_metadata(option.item_count - 1, '&' + name)
	_select_metadata(option, str(_argument.get('value', '&self')))
	option.item_selected.connect(func(index: int):
		if not _syncing:
			_argument['value'] = str(option.get_item_metadata(index))
			_emit()
	)
	_body.add_child(option)

func _build_resource() -> void:
	var resources := _resources()
	var current := str(_argument.get('value', ''))
	var option := _option()
	if bool(spec.get('resource_allow_empty', false)):
		var empty_label := '基础着色 · 空路径' if str(spec.get('resource_kind', '')) == 'shaders' else '停止当前音乐 · 空路径'
		option.add_item(empty_label)
		option.set_item_metadata(option.item_count - 1, '')
	elif current.is_empty():
		option.add_item('请选择已导入资源')
		option.set_item_metadata(option.item_count - 1, '')
	var found := false
	for entry in resources:
		var path := str(entry.get('path', ''))
		var label := str(entry.get('name', path))
		if str(entry.get('kind', '')) == 'sequence':
			label = '序列帧 · %s（%d 帧）' % [label, int(entry.get('frames', 0))]
		elif str(entry.get('kind', '')) == 'image':
			label = '单张图片 · ' + label
		option.add_item(label)
		option.set_item_metadata(option.item_count - 1, path)
		if path == current:
			found = true
	if not current.is_empty() and not found:
		option.add_item('未找到资源 · ' + current)
		option.set_item_metadata(option.item_count - 1, current)
	_select_metadata(option, current)
	option.item_selected.connect(func(index: int):
		if not _syncing:
			_argument['value'] = str(option.get_item_metadata(index))
			_emit()
	)
	_body.add_child(option)
	if resources.is_empty():
		var hint := CompBase.mk_label('暂无此类资源。请在地图控制台的「外置资源」中导入，或切换为单行文本填写路径。', CompBase.ui_font(), 10, EditorTheme.C_YELLOW)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(hint)

func _resources() -> Array:
	var all: Dictionary = spec.get('resources', {})
	return all.get(str(spec.get('resource_kind', '')), [])

func _build_macro() -> void:
	var option := _option()
	var names: Array = []
	for macro in spec.get('custom_macros', []):
		var name := str(macro.get('name', ''))
		if name.is_empty():
			continue
		names.append(name)
		var content := str(macro.get('value', ''))
		if content.length() > 24:
			content = content.substr(0, 24) + '…'
		option.add_item(name + (' · ' + content if not content.is_empty() else ''))
		option.set_item_metadata(option.item_count - 1, name)
	if names.is_empty():
		option.add_item('请先在预设中定义宏')
		option.disabled = true
	else:
		if not names.has(str(_argument.get('value', ''))):
			_argument['value'] = names[0]
		_select_metadata(option, str(_argument.get('value', names[0])))
	option.item_selected.connect(func(index: int):
		if not _syncing and index >= 0 and index < names.size():
			_argument['value'] = str(option.get_item_metadata(index))
			_emit()
	)
	_body.add_child(option)

func _build_binding(kind: String) -> void:
	var bindings := _bindings_for(kind)
	var option := _option()
	for binding in bindings:
		option.add_item('%s · %s' % [str(binding.get('item_name', '物件')), str(binding.get('name', ''))])
		option.set_item_metadata(option.item_count - 1, str(binding.get('name', '')))
	if bindings.is_empty():
		option.add_item('暂无可用绑定，请使用表达式')
		option.set_item_disabled(0, true)
		option.disabled = true
	else:
		_select_metadata(option, str(_argument.get('value', '')))
	option.item_selected.connect(func(index: int):
		if not _syncing and index < bindings.size():
			_argument['value'] = str(option.get_item_metadata(index))
			_emit()
	)
	_body.add_child(option)

func _bindings_for(kind: String) -> Array:
	var out: Array = []
	for binding in spec.get('bindings', []):
		if str(binding.get('kind', 'variable')) == kind and not bool(binding.get('ambiguous', false)):
			out.append(binding)
	return out

func _build_direction() -> void:
	var option := _option()
	for direction in CommandBlocks.DIRECTIONS:
		option.add_item(str(CommandBlocks.DIRECTION_LABELS[direction]))
		option.set_item_metadata(option.item_count - 1, str(direction))
	_select_metadata(option, str(_argument.get('value', 'up')))
	option.item_selected.connect(func(index: int):
		if not _syncing:
			_argument['value'] = CommandBlocks.DIRECTIONS[index]
			_emit()
	)
	_body.add_child(option)

func _build_position() -> void:
	var values: Array = _argument.get('value', [0, 0])
	var integral := bool(spec.get('integer', true))
	var prefixes: Array = spec.get('prefixes', ['X ', 'Y '])
	var h := HBoxContainer.new()
	h.add_theme_constant_override('separation', 5)
	_body.add_child(h)
	for i in 2:
		var spin := SpinBox.new()
		spin.min_value = float(spec.get('min', -9999.0))
		spin.max_value = float(spec.get('max', 9999.0))
		spin.step = float(spec.get('step', 1.0 if integral else 0.5))
		spin.value = (int(values[i]) if integral else float(values[i])) if i < values.size() else 0
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.prefix = str(prefixes[i]) if i < prefixes.size() else ''
		spin.value_changed.connect(func(value: float):
			if not _syncing:
				var next: Array = _argument.get('value', [0, 0]).duplicate()
				next[i] = int(value) if integral else value
				_argument['value'] = next
				_emit()
		)
		h.add_child(spin)

func _build_color() -> void:
	var values: Array = _argument.get('value', [1.0, 1.0, 1.0, 1.0])
	while values.size() < 4:
		values.append(1.0)
	_argument['value'] = values
	var h := HBoxContainer.new()
	h.add_theme_constant_override('separation', 3)
	_body.add_child(h)
	for i in 4:
		var spin := SpinBox.new()
		spin.min_value = 0.0
		spin.max_value = 1.0
		spin.step = 0.05
		spin.value = float(values[i])
		spin.prefix = ['R ', 'G ', 'B ', 'A '][i]
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.value_changed.connect(func(value: float):
			if not _syncing:
				var next: Array = _argument.get('value', [1.0, 1.0, 1.0, 1.0]).duplicate()
				next[i] = value
				_argument['value'] = next
				_emit()
		)
		h.add_child(spin)

func _build_move_event() -> void:
	var event: Dictionary = _argument.get('value', CommandBlocks.default_move_event('wait'))
	var option := _option()
	var commands := ['wait', 'move', 'rand_move']
	for i in commands.size():
		option.add_item(['等待', '方向移动', '随机移动'][i])
	option.select(maxi(commands.find(str(event.get('command', 'wait'))), 0))
	option.item_selected.connect(func(index: int):
		if not _syncing:
			_argument['value'] = CommandBlocks.default_move_event(commands[index])
			_syncing = true
			_rebuild_editor()
			_syncing = false
			_emit()
	)
	_body.add_child(option)
	var args: Array = event.get('args', [])
	match str(event.get('command', 'wait')):
		'wait':
			var spin := SpinBox.new()
			spin.min_value = 0
			spin.max_value = 999999
			spin.step = 1
			spin.value = int(args[0]) if not args.is_empty() else 20
			spin.value_changed.connect(func(value: float):
				if not _syncing:
					_argument['value']['args'] = [int(value)]
					_emit()
			)
			_body.add_child(spin)
		'move':
			var direction := _option()
			for d in CommandBlocks.DIRECTIONS:
				direction.add_item(str(CommandBlocks.DIRECTION_LABELS[d]))
			direction.select(maxi(CommandBlocks.DIRECTIONS.find(str(args[0]) if not args.is_empty() else 'up'), 0))
			direction.item_selected.connect(func(index: int):
				if not _syncing:
					_argument['value']['args'] = [CommandBlocks.DIRECTIONS[index]]
					_emit()
			)
			_body.add_child(direction)

func _build_json_array() -> void:
	var value = _argument.get('value')
	var edit := _build_line('' if value == null else JSON.stringify(value), _on_json_array)
	edit.placeholder_text = '可留空；例如 [1, "文字"]'

func _on_json_array(text: String, edit: LineEdit) -> void:
	if _syncing:
		return
	if text.strip_edges().is_empty():
		_argument['value'] = null
		_mark_valid(edit, true)
		_emit()
		return
	var json := JSON.new()
	var value = json.data if json.parse(text) == OK else null
	_mark_valid(edit, value is Array)
	if value is Array:
		_argument['value'] = value
		_emit()

func _on_text(text: String, edit: LineEdit) -> void:
	if _syncing:
		return
	if str(spec.get('codec', '')) == 'var_name':
		var re := RegEx.new()
		re.compile('^[A-Za-z_][A-Za-z0-9_]*$')
		var valid := re.search(text) != null
		_mark_valid(edit, valid)
		if not valid:
			return
	_argument['value'] = text
	_emit()

func _on_expression(text: String, edit: LineEdit) -> void:
	if _syncing:
		return
	var valid := not text.strip_edges().is_empty()
	_mark_valid(edit, valid)
	if valid:
		_argument['value'] = text
		_emit()

func _option() -> OptionButton:
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size = Vector2(0, 28)
	option.add_theme_font_override('font', CompBase.ui_font())
	option.add_theme_font_size_override('font_size', 10)
	return option

func _select_metadata(option: OptionButton, value: String) -> void:
	for i in option.item_count:
		if str(option.get_item_metadata(i)) == value:
			option.select(i)
			return
	if option.item_count > 0:
		option.select(0)
		_argument['value'] = str(option.get_item_metadata(0))

func _mark_valid(edit: LineEdit, valid: bool) -> void:
	edit.add_theme_color_override('font_color', EditorTheme.C_TEXT if valid else EditorTheme.C_DANGER)

func _emit() -> void:
	value_changed.emit(key, value())
