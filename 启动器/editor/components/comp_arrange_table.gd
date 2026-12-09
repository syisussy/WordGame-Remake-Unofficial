class_name CompArrangeTable
extends CompBase
## 初始成句表（effective_arrange_table）的填空式编辑器。
## spec: {type:'arrange_table', key, rules: Array, items: Array}
## 每条规则一行卡片：字面 / 触发物件 / 动画层级 / 是否播放动画 / 黑名单。
## 未识别的字段（storedata 等）随规则原样带回去。

## 成句演出等级（内核 play_arrange_animation 支持 -5 ~ 5）：决定成句音效，5 级额外全屏闪白
const LEVELS: Array = [-5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5]
const NO_CALL := '（不触发物件）'

var _rules: Array = []
var _names: Array = []
var _rows_ui: Array = []
var _list: VBoxContainer
var _count: Label

func _build() -> void:
	_rules = (spec.get('rules', []) as Array).duplicate(true)
	_names = (spec.get('items', []) as Array).duplicate()

	var head := row()
	var title := field_label('初始成句表')
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_count = CompBase.mk_label('', CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_count)
	var add := Button.new()
	add.text = '添加规则'
	add.focus_mode = Control.FOCUS_NONE
	add.custom_minimum_size = Vector2(0, 24)
	EditorTheme.style_button(add, 'ghost')
	add.add_theme_font_size_override('font_size', 10)
	add.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	add.pressed.connect(_add_rule)
	head.add_child(add)

	var hint := CompBase.mk_label(
		'字面里 * = 任意一格、＿ = 空位、& = 换行；触发物件留空时只播放成句动画。等级决定成句音效，5 级全屏闪白。',
		CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override('separation', 4)
	add_child(_list)
	_rebuild()

# ---------- 渲染 ----------

func _rebuild() -> void:
	for child in _list.get_children():
		child.queue_free()
	_rows_ui.clear()
	if _rules.is_empty():
		var empty := CompBase.mk_label('还没有成句规则，点「添加规则」开始。', CompBase.ui_font(), 11, EditorTheme.C_FAINT)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(empty)
	for i in _rules.size():
		_list.add_child(_make_row(i))
	_count.text = '%d 条' % _rules.size() if not _rules.is_empty() else ''

func _make_row(index: int) -> Control:
	var rule: Dictionary = _rules[index]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override('panel',
		EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_BORDER_SOFT, 1, 4, 5))
	var box := VBoxContainer.new()
	box.add_theme_constant_override('separation', 4)
	card.add_child(box)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override('separation', 5)
	box.add_child(row1)
	var text_edit := _line_edit(str(rule.get('text', '')), '要匹配的字面，如 出去')
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(text_edit)
	var del := _small_button('删除', 'ghost')
	del.add_theme_color_override('font_color', EditorTheme.C_DANGER)
	del.pressed.connect(_remove_rule.bind(index))
	row1.add_child(del)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override('separation', 5)
	box.add_child(row2)
	var call_opt := OptionButton.new()
	call_opt.add_theme_font_override('font', CompBase.ui_font())
	call_opt.add_theme_font_size_override('font_size', 11)
	call_opt.custom_minimum_size = Vector2(0, 26)
	call_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	call_opt.add_item(NO_CALL)
	for name in _names:
		call_opt.add_item(str(name))
	var current := str(rule.get('call', ''))
	if current != '':
		var found := _names.find(current)
		if found < 0:
			call_opt.add_item(current)
			found = call_opt.item_count - 1
		call_opt.select(found + 1)
	else:
		call_opt.select(0)
	row2.add_child(call_opt)
	var level_opt := OptionButton.new()
	level_opt.add_theme_font_override('font', CompBase.ui_font())
	level_opt.add_theme_font_size_override('font_size', 11)
	level_opt.custom_minimum_size = Vector2(78, 26)
	level_opt.tooltip_text = '成句演出等级：决定成句动画的音效 —— -5 错误 / -4~-1 短促提示 / 0~4 进度推进 / 5 完成（全屏闪白）'
	for lv in LEVELS:
		level_opt.add_item('等级 %d' % int(lv))
	level_opt.select(maxi(LEVELS.find(int(rule.get('level', 0))), 0))
	row2.add_child(level_opt)
	var anim := CheckBox.new()
	anim.text = '动画'
	anim.add_theme_font_override('font', CompBase.ui_font())
	anim.add_theme_font_size_override('font_size', 11)
	anim.button_pressed = bool(rule.get('animation', true))  # 内核缺省就是播动画
	row2.add_child(anim)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override('separation', 5)
	box.add_child(row3)
	var black := _line_edit(str(rule.get('blacklist', '')), '黑名单：* 不匹配这些字（可留空）')
	black.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row3.add_child(black)

	_rows_ui.append({'text': text_edit, 'call': call_opt, 'level': level_opt, 'anim': anim, 'black': black})
	text_edit.text_changed.connect(func(_t): _sync(index))
	call_opt.item_selected.connect(func(_i): _sync(index))
	level_opt.item_selected.connect(func(_i): _sync(index))
	anim.toggled.connect(func(_p): _sync(index))
	black.text_changed.connect(func(_t): _sync(index))
	return card

func _line_edit(text: String, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(0, 26)
	edit.add_theme_font_override('font', CompBase.ui_font())
	edit.add_theme_font_size_override('font_size', 11)
	return edit

func _small_button(text: String, style: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 26)
	EditorTheme.style_button(button, style)
	button.add_theme_font_size_override('font_size', 10)
	return button

# ---------- 数据 ----------

func _sync(index: int) -> void:
	if index < 0 or index >= _rows_ui.size() or index >= _rules.size():
		return
	var ui: Dictionary = _rows_ui[index]
	var rule: Dictionary = _rules[index]
	rule['text'] = (ui['text'] as LineEdit).text.strip_edges()
	var call_opt: OptionButton = ui['call']
	var picked := call_opt.get_item_text(call_opt.selected) if call_opt.selected > 0 else ''
	if picked == '' or picked == NO_CALL:
		rule.erase('call')
	else:
		rule['call'] = picked
	rule['level'] = int(LEVELS[(ui['level'] as OptionButton).selected])
	rule['animation'] = (ui['anim'] as CheckBox).button_pressed
	var black := (ui['black'] as LineEdit).text.strip_edges()
	if black == '':
		rule.erase('blacklist')
	else:
		rule['blacklist'] = black
	value_changed.emit(key, _rules.duplicate(true))

func _add_rule() -> void:
	_rules.append({'text': '', 'level': 0, 'animation': true})
	_rebuild()
	value_changed.emit(key, _rules.duplicate(true))

func _remove_rule(index: int) -> void:
	if index < 0 or index >= _rules.size():
		return
	_rules.remove_at(index)
	_rebuild()
	value_changed.emit(key, _rules.duplicate(true))

func value() -> Variant:
	return _rules.duplicate(true)
