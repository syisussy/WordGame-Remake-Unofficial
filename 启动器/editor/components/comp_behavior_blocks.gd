class_name CompBehaviorBlocks
extends CompBase
## 分类积木、共享多触发与内联汇编。只通过 CommandBlocks 的严格表示写回 command_list。

var _source := ''
var _triggers: Array = []
var _blocks: Array = []
var _allowed_ops: Array = []
var _profile := ''
var _single := false
var _allow_asm := true
var _read_only := false
var _block_box: VBoxContainer
var _trigger_buttons: Dictionary = {}
var _fold_buttons: Dictionary = {}
var _optional_toggles: Dictionary = {}
var _optional_boxes: Dictionary = {}
var _folded: Array = []
var _context: Dictionary = {}
var _asm_dialog: ConfirmationDialog
var _asm_code
var _asm_error: Label
var _asm_dialog_index := -1

func _build() -> void:
	_source = str(spec.get('source', ''))
	_allowed_ops = spec.get('allowed_ops', CommandBlocks.COMMAND_ORDER).duplicate()
	_profile = str(spec.get('profile', ''))
	_single = bool(spec.get('single', false))
	_allow_asm = bool(spec.get('allow_asm', not _single))
	_context = {
		'items': spec.get('items', []),
		'bindings': spec.get('bindings', []),
		'resources': spec.get('resources', {}),
		'custom_macros': spec.get('custom_macros', []),
		'current_item_id': int(spec.get('current_item_id', -1)),
	}
	var expected := str(spec.get('fixed_trigger', ''))
	var parsed := CommandBlocks.parse(_source, expected, _allowed_ops, _profile, _single, _allow_asm, _context)
	if not bool(parsed.get('ok', false)):
		_read_only = true
		_build_read_only(str(parsed.get('error', '源码无法由积木完整表示')))
		return
	_triggers = (parsed.get('triggers', []) as Array).duplicate()
	_blocks = (parsed.get('blocks', []) as Array).duplicate(true)
	if _single and _blocks.is_empty() and not _allowed_ops.is_empty():
		_blocks.append(CommandBlocks.default_block(str(_allowed_ops[0])))
	if bool(spec.get('legacy_var_read_only', false)) and _has_legacy_var():
		_read_only = true
		_build_legacy_var()
		return
	# 多块默认折叠成摘要行，一眼总览整个事件序列；专用单块卡直接展开。
	_folded.resize(_blocks.size())
	_folded.fill(not _single)
	_build_editable()

func _has_legacy_var() -> bool:
	for block in _blocks:
		if str(block.get('op', '')) == 'var':
			return true
	return false

func _build_read_only(message: String) -> void:
	var warning := PanelContainer.new()
	warning.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_DANGER_DARK, EditorTheme.C_DANGER, 1, 5, 9))
	add_child(warning)
	var text := CompBase.mk_label('源码保护：' + message + '\n原代码尚未修改。', CompBase.ui_font(), 11, Color('ffd0d0'))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.add_child(text)
	_add_source_view()
	var convert := Button.new()
	convert.text = '转为汇编物件（保留原代码）'
	convert.custom_minimum_size = Vector2(0, 34)
	EditorTheme.style_button(convert, 'ghost')
	convert.add_theme_color_override('font_color', EditorTheme.C_YELLOW)
	convert.pressed.connect(func(): action_triggered.emit('convert_program_item', self))
	add_child(convert)

func _build_legacy_var() -> void:
	var warning := PanelContainer.new()
	warning.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_TEAL_DARK, EditorTheme.C_YELLOW, 1, 5, 9))
	add_child(warning)
	var text := CompBase.mk_label('这是旧版帧局部 var，不能供其他物件稳定读取。为避免改变游戏语义，旧代码保持只读；确认后可迁移为全局 gvar。', CompBase.ui_font(), 11, EditorTheme.C_YELLOW)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.add_child(text)
	_add_source_view()
	var migrate := Button.new()
	migrate.text = '迁移为全局变量（生成唯一内部名）'
	migrate.custom_minimum_size = Vector2(0, 34)
	EditorTheme.style_button(migrate, 'accent')
	migrate.pressed.connect(func(): action_triggered.emit('migrate_global_variable', self))
	add_child(migrate)

func _add_source_view() -> void:
	var edit := TextEdit.new()
	edit.text = _source
	edit.editable = false
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.custom_minimum_size = Vector2(0, 130)
	edit.add_theme_font_override('font', CompBase.zpix_font())
	edit.add_theme_font_size_override('font_size', 15)
	edit.add_theme_color_override('font_color', EditorTheme.C_MUTED)
	edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER, 1, 5, 8))
	add_child(edit)

func _build_editable() -> void:
	var title := str(spec.get('title', ''))
	if not title.is_empty():
		add_child(field_label(title))
	var description := str(spec.get('description', ''))
	if not description.is_empty():
		var desc := CompBase.mk_label(description, CompBase.ui_font(), 10, EditorTheme.C_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(desc)
	if bool(spec.get('allow_trigger', false)):
		var trigger_label := field_label('触发方式（可多选，也可不选；所有已选触发共享下列积木）')
		trigger_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(trigger_label)
		var modes := row()
		modes.add_theme_constant_override('separation', 4)
		for trigger in CommandBlocks.TRIGGERS:
			var b := Button.new()
			b.text = str(CommandBlocks.TRIGGER_LABELS[trigger])
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 29)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_override('font', CompBase.ui_font())
			b.add_theme_font_size_override('font_size', 10)
			b.tooltip_text = trigger
			b.toggled.connect(_on_trigger_toggled.bind(trigger))
			_trigger_buttons[trigger] = b
			modes.add_child(b)
		_refresh_trigger_buttons()
		var draft_hint := CompBase.mk_label('零触发时保存为内核忽略的单行草稿，不会执行；重新勾选即可恢复。', CompBase.ui_font(), 10, EditorTheme.C_FAINT)
		draft_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(draft_hint)
	else:
		var fixed := CompBase.mk_label('触发：' + str(CommandBlocks.TRIGGER_LABELS.get(_triggers[0] if not _triggers.is_empty() else '', '')), CompBase.ui_font(), 11, EditorTheme.C_TEAL)
		add_child(fixed)
	_block_box = VBoxContainer.new()
	_block_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block_box.add_theme_constant_override('separation', 5)
	add_child(_block_box)
	_rebuild_blocks()
	if not _single and (not _allowed_ops.is_empty() or _allow_asm):
		_build_add_menu()

func _refresh_trigger_buttons() -> void:
	for trigger in _trigger_buttons:
		var b: Button = _trigger_buttons[trigger]
		var selected := _triggers.has(trigger)
		b.set_pressed_no_signal(selected)
		var bg := EditorTheme.C_TEAL_DARK if selected else EditorTheme.C_INPUT
		var border := EditorTheme.C_TEAL if selected else EditorTheme.C_BORDER
		b.add_theme_stylebox_override('normal', EditorTheme.sb(bg, border, 1, 4, 5))
		b.add_theme_stylebox_override('pressed', EditorTheme.sb(bg, border, 1, 4, 5))
		b.add_theme_stylebox_override('hover', EditorTheme.sb(EditorTheme.C_TEAL_HOVER, EditorTheme.C_TEAL, 1, 4, 5))
		b.add_theme_color_override('font_color', EditorTheme.C_YELLOW if selected else EditorTheme.C_MUTED)
		b.add_theme_color_override('font_pressed_color', EditorTheme.C_YELLOW if selected else EditorTheme.C_MUTED)

func _on_trigger_toggled(pressed: bool, trigger: String) -> void:
	if pressed and not _triggers.has(trigger):
		_triggers.append(trigger)
	elif not pressed:
		_triggers.erase(trigger)
	_triggers.sort_custom(func(a, b): return CommandBlocks.TRIGGERS.find(a) < CommandBlocks.TRIGGERS.find(b))
	_refresh_trigger_buttons()
	_emit_change()

func _build_add_menu() -> void:
	var menu := MenuButton.new()
	menu.text = '＋ 添加积木'
	menu.custom_minimum_size = Vector2(0, 33)
	menu.add_theme_font_override('font', CompBase.ui_font())
	menu.add_theme_font_size_override('font_size', 11)
	EditorTheme.style_button(menu, 'accent')
	var root := menu.get_popup()
	for category in CommandBlocks.CATEGORY_ORDER:
		var ops: Array = []
		for op in _allowed_ops:
			if str(CommandBlocks.COMMANDS.get(str(op), {}).get('category', '')) == category:
				ops.append(str(op))
		if ops.is_empty():
			continue
		var submenu := PopupMenu.new()
		submenu.name = 'Category_' + category
		for op in ops:
			submenu.add_item(CommandBlocks.command_label(op))
			submenu.set_item_metadata(submenu.item_count - 1, op)
		submenu.index_pressed.connect(_add_from_menu.bind(submenu))
		root.add_child(submenu)
		root.add_submenu_item(str(CommandBlocks.CATEGORY_LABELS.get(category, category)), submenu.name)
	if _allow_asm:
		if root.item_count > 0:
			root.add_separator()
		root.add_item('内联汇编 · 直接插入内核指令组')
		root.set_item_metadata(root.item_count - 1, 'asm')
	root.index_pressed.connect(_add_from_menu.bind(root))
	add_child(menu)

func _add_from_menu(index: int, menu: PopupMenu) -> void:
	var op := str(menu.get_item_metadata(index))
	if op != 'asm' and not _allowed_ops.has(op):
		return
	_blocks.append(CommandBlocks.default_block(op))
	_folded.append(false)
	_rebuild_blocks()
	_emit_change()

func _rebuild_blocks() -> void:
	if _block_box == null:
		return
	_fold_buttons.clear()
	_optional_toggles.clear()
	_optional_boxes.clear()
	while _folded.size() < _blocks.size():
		_folded.append(false)
	for child in _block_box.get_children():
		_block_box.remove_child(child)
		child.queue_free()
	if _blocks.is_empty():
		var empty := CompBase.mk_label('还没有行为，点下方「＋ 添加积木」。', CompBase.ui_font(), 11, EditorTheme.C_FAINT)
		_block_box.add_child(empty)
		return
	for i in _blocks.size():
		_block_box.add_child(_make_block_card(i))

func _make_block_card(index: int) -> PanelContainer:
	var block: Dictionary = _blocks[index]
	var is_asm := str(block.get('kind', 'cmd')) == 'asm'
	var op := str(block.get('op', ''))
	var category := 'advanced' if is_asm else str(CommandBlocks.COMMANDS.get(op, {}).get('category', 'system'))
	var accent: Color = CommandBlocks.CATEGORY_COLORS.get(category, EditorTheme.C_MUTED)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := EditorTheme.sb(EditorTheme.C_INPUT, accent.darkened(0.55), 1, 5, 6)
	style.border_width_left = 3
	panel.add_theme_stylebox_override('panel', style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override('separation', 4)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override('separation', 3)
	box.add_child(head)
	# 块头即摘要：折叠时也能读懂这一步在做什么，点击展开参数。
	var fold := Button.new()
	fold.tooltip_text = '点击折叠 / 展开参数'
	fold.alignment = HORIZONTAL_ALIGNMENT_LEFT
	fold.clip_text = true
	fold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fold.focus_mode = Control.FOCUS_NONE
	EditorTheme.style_button(fold, 'ghost')
	fold.add_theme_font_size_override('font_size', 11)
	fold.add_theme_color_override('font_color', accent)
	fold.add_theme_color_override('font_hover_color', accent)
	fold.add_theme_color_override('font_pressed_color', accent)
	head.add_child(fold)
	_fold_buttons[index] = fold
	if not _single:
		head.add_child(_small_button('↑', '上移', _move_block.bind(index, -1), index == 0))
		head.add_child(_small_button('↓', '下移', _move_block.bind(index, 1), index == _blocks.size() - 1))
		head.add_child(_small_button('复', '复制此积木到下方（参数一起复制）', _duplicate_block.bind(index), false))
	if is_asm:
		head.add_child(_small_button('展开', '在大编辑器中编写内联汇编', _open_asm_dialog.bind(index), false))
	head.add_child(_small_button('×', '删除此行为', _delete_block.bind(index), false, true))
	var content := VBoxContainer.new()
	content.add_theme_constant_override('separation', 4)
	content.visible = not bool(_folded[index])
	box.add_child(content)
	fold.pressed.connect(func():
		_folded[index] = not bool(_folded[index])
		content.visible = not bool(_folded[index])
		_refresh_summary(index)
	)
	if is_asm:
		_build_asm_editor(content, index)
	else:
		var args: Array = block.get('args', [])
		var specs: Array = CommandBlocks.COMMANDS[op]['args']
		# 可选参数收进「更多参数」，默认只显示必填项；按钮上的数字 = 已改动的可选参数数。
		var optional_box := VBoxContainer.new()
		optional_box.add_theme_constant_override('separation', 4)
		var optional_count := 0
		for i in specs.size():
			var arg_spec: Dictionary = specs[i]
			var argument: Dictionary = args[i] if i < args.size() else arg_spec['default']
			if bool(arg_spec.get('optional', false)):
				optional_count += 1
				_add_argument_editor(optional_box, index, i, arg_spec, argument)
			else:
				_add_argument_editor(content, index, i, arg_spec, argument)
		if optional_count > 0:
			var toggle := Button.new()
			toggle.tooltip_text = '展开此积木的可选参数（速度、开关、坐标等）'
			toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
			toggle.focus_mode = Control.FOCUS_NONE
			EditorTheme.style_button(toggle, 'ghost')
			toggle.add_theme_font_size_override('font_size', 10)
			toggle.add_theme_color_override('font_color', EditorTheme.C_MUTED)
			optional_box.visible = false
			toggle.pressed.connect(func():
				optional_box.visible = not optional_box.visible
				_refresh_summary(index)
			)
			content.add_child(toggle)
			content.add_child(optional_box)
			_optional_toggles[index] = toggle
			_optional_boxes[index] = optional_box
	_refresh_summary(index)
	return panel

## 块头摘要与「更多参数」计数集中在这里刷新；参数编辑时只更新文本，不重建卡片（避免输入框失焦）。
func _refresh_summary(index: int) -> void:
	if index < 0 or index >= _blocks.size():
		return
	var fold: Button = _fold_buttons.get(index)
	if fold != null:
		fold.text = ('▸ ' if bool(_folded[index]) else '▾ ') + '%02d  %s' % [index + 1, CommandBlocks.summarize_block(_blocks[index])]
	var toggle: Button = _optional_toggles.get(index)
	if toggle == null:
		return
	var op := str(_blocks[index].get('op', ''))
	var specs: Array = CommandBlocks.COMMANDS.get(op, {}).get('args', [])
	var args: Array = _blocks[index].get('args', [])
	var modified := 0
	for i in specs.size():
		var arg_spec: Dictionary = specs[i]
		if not bool(arg_spec.get('optional', false)):
			continue
		var argument: Dictionary = args[i] if i < args.size() else arg_spec['default']
		if not CommandBlocks._optional_empty(arg_spec, argument):
			modified += 1
	var suffix := ' · %d' % modified if modified > 0 else ''
	var expanded: bool = bool(_optional_boxes[index].visible) if _optional_boxes.has(index) else false
	toggle.text = ('收起更多参数' if expanded else '更多参数') + suffix

func _add_argument_editor(parent: VBoxContainer, block_index: int, arg_index: int, arg_spec: Dictionary, argument: Dictionary) -> void:
	var evaluator_spec := arg_spec.duplicate(true)
	evaluator_spec['argument'] = argument.duplicate(true)
	evaluator_spec['profile'] = _profile if str(_blocks[block_index].get('op', '')) in ['var', 'gvar'] and arg_index == 1 else ''
	evaluator_spec.merge(_context, true)
	var script = load('res://editor/components/comp_value_evaluator.gd')
	var evaluator: CompBase = script.new()
	evaluator.setup(evaluator_spec)
	evaluator.value_changed.connect(_on_argument_changed.bind(block_index, arg_index))
	parent.add_child(evaluator)

func _build_asm_editor(parent: VBoxContainer, block_index: int) -> void:
	# 代码编辑器组件自带括号检查与操作码补全；这里只保留内联汇编的业务校验（禁用指令等）。
	var code: CompBase = load('res://editor/components/comp_code_editor.gd').new()
	code.setup({
		'key': '', 'mode': 'inline', 'min_height': 160,
		'source': str(_blocks[block_index].get('source', '')),
		'items': _context.get('items', []),
		'current_item_id': int(_context.get('current_item_id', -1)),
		'placeholder_text': '每行一条普通内核指令，可使用中文别名；禁止事件头、函数、跳转、控制块和 return。行首输入自动补全操作码。',
	})
	parent.add_child(code)
	var error := CompBase.mk_label('', CompBase.ui_font(), 10, EditorTheme.C_DANGER)
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(error)
	code.value_changed.connect(func(_arg_key, text):
		var valid := CommandBlocks.validate_assembly(str(text))
		error.text = str(valid.get('error', ''))
		if not bool(valid.get('ok', false)):
			return
		_blocks[block_index]['source'] = str(text)
		_refresh_summary(block_index)
		_emit_change()
	)

func _open_asm_dialog(index: int) -> void:
	_asm_dialog_index = index
	if _asm_dialog == null:
		_asm_dialog = ConfirmationDialog.new()
		_asm_dialog.min_size = Vector2i(900, 560)
		_asm_dialog.theme = EditorTheme.create_theme()
		EditorTheme.style_dialog(_asm_dialog)
		_asm_dialog.get_ok_button().text = '应用'
		_asm_dialog.get_cancel_button().text = '取消'
		EditorTheme.style_button(_asm_dialog.get_ok_button(), 'accent')
		EditorTheme.style_button(_asm_dialog.get_cancel_button(), 'default')
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(880, 510)
		_asm_dialog.add_child(box)
		_asm_code = load('res://editor/components/comp_code_editor.gd').new()
		_asm_code.setup({'key': '', 'mode': 'inline', 'min_height': 460,
			'items': _context.get('items', []),
			'current_item_id': int(_context.get('current_item_id', -1))})
		_asm_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_asm_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(_asm_code)
		_asm_error = CompBase.mk_label('', CompBase.ui_font(), 12, EditorTheme.C_DANGER)
		_asm_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(_asm_error)
		_asm_code.value_changed.connect(func(_arg_key, _text): _validate_asm_dialog())
		_asm_dialog.confirmed.connect(_apply_asm_dialog)
		add_child(_asm_dialog)
	_asm_dialog.title = '内联汇编 · 大编辑器'
	_asm_code.set_source(str(_blocks[index].get('source', '')))
	_validate_asm_dialog()
	_asm_dialog.popup_centered(EditorTheme.edit_dialog_size(self))
	_asm_code.focus_editor()

func _validate_asm_dialog() -> void:
	var valid := CommandBlocks.validate_assembly(str(_asm_code.value()))
	_asm_error.text = str(valid.get('error', ''))
	_asm_dialog.get_ok_button().disabled = not bool(valid.get('ok', false))

func _apply_asm_dialog() -> void:
	if _asm_dialog_index < 0 or _asm_dialog_index >= _blocks.size():
		return
	var valid := CommandBlocks.validate_assembly(str(_asm_code.value()))
	if not bool(valid.get('ok', false)):
		return
	_blocks[_asm_dialog_index]['source'] = str(_asm_code.value())
	_rebuild_blocks()
	_emit_change()

func _small_button(text: String, tooltip: String, callback: Callable, disabled: bool, danger: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(32 if text == '展开' else 27, 25)
	EditorTheme.style_button(b, 'ghost')
	b.add_theme_font_size_override('font_size', 10 if text == '展开' else 12)
	if danger:
		b.add_theme_color_override('font_color', EditorTheme.C_DANGER)
	b.pressed.connect(callback)
	return b

func _on_argument_changed(_arg_key: String, argument: Variant, block_index: int, arg_index: int) -> void:
	_blocks[block_index]['args'][arg_index] = (argument as Dictionary).duplicate(true)
	_refresh_summary(block_index)
	_emit_change()

func _duplicate_block(index: int) -> void:
	if index < 0 or index >= _blocks.size():
		return
	_blocks.insert(index + 1, (_blocks[index] as Dictionary).duplicate(true))
	_folded.insert(index + 1, false)
	_rebuild_blocks()
	_emit_change()

func _delete_block(index: int) -> void:
	if index < 0 or index >= _blocks.size():
		return
	_blocks.remove_at(index)
	_folded.remove_at(index)
	_rebuild_blocks()
	_emit_change()

func _move_block(index: int, offset: int) -> void:
	var target := index + offset
	if index < 0 or target < 0 or index >= _blocks.size() or target >= _blocks.size():
		return
	var block = _blocks[index]
	_blocks[index] = _blocks[target]
	_blocks[target] = block
	var folded = _folded[index]
	_folded[index] = _folded[target]
	_folded[target] = folded
	_rebuild_blocks()
	_emit_change()

func _emit_change() -> void:
	value_changed.emit(key, value())

func value() -> Variant:
	if _read_only:
		return _source
	return CommandBlocks.serialize({'triggers': _triggers, 'blocks': _blocks})
