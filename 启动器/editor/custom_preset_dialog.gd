extends AcceptDialog
## 自定义物件预设编辑器：内容编辑复用检查器组件（与高级/汇编物件同一套字段），
## 下方勾选哪些属性放出来的实例可以单独改（默认全部只读）。
##
## 文件落点：地图包/编辑器文件/自定义物件/<预设名>.json
## 数据格式：{"base": "advanced"|"program", "writable": [分组 id...], "macros": [{name, value}], "item": {内核物件字段}}
##
## 对话框只编辑副本，确认后 emit preset_saved 交给 editor_shell 落盘、同步实例、记撤销。

signal preset_saved(old_name: String, new_name: String, data: Dictionary, macro_renames: Dictionary)

const C_TEAL := EditorTheme.C_TEAL
const C_DANGER := EditorTheme.C_DANGER
const C_MUTED := EditorTheme.C_MUTED
const C_FAINT := EditorTheme.C_FAINT

var _item: Dictionary = {}
var _base := 'advanced'
var _old_name := ''
var _existing_names: Array = []
var _resources: Dictionary = {}
var _macros: Array = []
var _macro_original_names: Array = []

var _name_edit: LineEdit
var _base_option: OptionButton
var _panel: InspectorPanel
var _checks: Dictionary = {}
var _macros_box: VBoxContainer
var _scroll: ScrollContainer
var _status: Label

func _ready() -> void:
	title = '编辑物件预设'
	min_size = Vector2i(800, 120)
	theme = EditorTheme.create_theme()
	EditorTheme.style_dialog(self)
	dialog_hide_on_ok = false
	get_ok_button().text = '保存预设'
	confirmed.connect(_on_confirm)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(760, 380)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override('separation', 10)
	_scroll.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override('separation', 8)
	root.add_child(top)
	top.add_child(CompBase.mk_label('预设名称', CompBase.ui_font(), 11, C_MUTED))
	_name_edit = LineEdit.new()
	_name_edit.custom_minimum_size = Vector2(240, 30)
	_name_edit.placeholder_text = '物件栏显示的名字（同时是文件名）'
	top.add_child(_name_edit)
	top.add_child(CompBase.mk_label('基础物件', CompBase.ui_font(), 11, C_MUTED))
	_base_option = OptionButton.new()
	_base_option.custom_minimum_size = Vector2(130, 30)
	_base_option.focus_mode = Control.FOCUS_NONE
	_base_option.add_item('高级物件', 0)
	_base_option.add_item('汇编物件', 1)
	_base_option.item_selected.connect(_on_base_selected)
	top.add_child(_base_option)

	var hint := CompBase.mk_label(
		'内容与高级/汇编物件一致。放出来的实例默认只读；下方勾选的属性才会出现在实例检查器里，改过后不再跟随预设（可逐项还原）。',
		CompBase.ui_font(), 10, C_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	root.add_child(HSeparator.new())
	root.add_child(CompBase.mk_label('常量宏（实例参数）', CompBase.ui_font(), 12, C_TEAL))
	var macro_hint := CompBase.mk_label(
		'每行是宏名 + 默认源码内容。高级积木选择「常量宏」，汇编写 ${宏名}；实例输入的内容会直接替换进源码。例：20、"文字"、&self、[1, 2]。',
		CompBase.ui_font(), 10, C_FAINT)
	macro_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(macro_hint)
	_macros_box = VBoxContainer.new()
	_macros_box.add_theme_constant_override('separation', 5)
	root.add_child(_macros_box)
	var add_macro := Button.new()
	add_macro.text = '＋ 添加宏'
	add_macro.focus_mode = Control.FOCUS_NONE
	add_macro.custom_minimum_size = Vector2(0, 28)
	EditorTheme.style_button(add_macro, 'ghost')
	add_macro.pressed.connect(_add_macro)
	root.add_child(add_macro)

	root.add_child(HSeparator.new())
	_panel = InspectorPanel.new()
	_panel.custom_minimum_size = Vector2(0, 300)
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.value_changed.connect(_on_value)
	root.add_child(_panel)

	root.add_child(HSeparator.new())
	root.add_child(CompBase.mk_label('可写属性（实例可以单独修改，且不跟随预设同步）', CompBase.ui_font(), 12, C_TEAL))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override('h_separation', 18)
	grid.add_theme_constant_override('v_separation', 2)
	root.add_child(grid)
	for g in ItemTypes.CUSTOM_WRITABLE_GROUPS:
		var cb := CheckBox.new()
		cb.text = str(g['label'])
		cb.focus_mode = Control.FOCUS_NONE
		grid.add_child(cb)
		_checks[str(g['id'])] = cb

	_status = CompBase.mk_label('', CompBase.ui_font(), 11, C_MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 22)
	root.add_child(_status)

func _popup_fit() -> void:
	# 使用根窗口的逻辑尺寸，避免高分屏把物理像素误当编辑器坐标。
	var max_height := maxi(240, int(get_tree().root.get_visible_rect().size.y * 0.75))
	_scroll.custom_minimum_size.y = clampi(max_height - 180, 120, 380)
	popup_centered(Vector2i(850, mini(620, max_height)))

## 新建：从基础物件的默认条目起步
func open_new(existing_names: Array, resources: Dictionary = {}) -> void:
	_old_name = ''
	_base = 'advanced'
	_existing_names = existing_names.duplicate()
	_resources = resources.duplicate(true)
	var adv: Dictionary = ItemTypes.PRESETS.get('advanced', {})
	_item = (adv.get('item', ItemTypes.item_defaults()) as Dictionary).duplicate(true)
	_macros = []
	_macro_original_names = []
	_rebuild_macros()
	_name_edit.text = ''
	_base_option.select(0)
	_apply_writable([])
	_refresh_specs()
	_set_status('新建后保存，就会在物件栏「自定义物件」分组出现。', C_MUTED)
	_popup_fit()
	_name_edit.grab_focus()

## 编辑已有预设（data 是文件内容副本）
func open_edit(name: String, data: Dictionary, existing_names: Array, resources: Dictionary = {}) -> void:
	_old_name = name
	_base = str(data.get('base', 'advanced'))
	if _base != 'program':
		_base = 'advanced'
	_existing_names = existing_names.duplicate()
	_resources = resources.duplicate(true)
	_item = (data.get('item', {}) as Dictionary).duplicate(true)
	if _item.is_empty():
		_item = ItemTypes.item_defaults()
	_macros = (data.get('macros', []) as Array).duplicate(true)
	_macro_original_names.clear()
	for macro in _macros:
		_macro_original_names.append(str(macro.get('name', '')))
	_rebuild_macros()
	_name_edit.text = name
	_base_option.select(1 if _base == 'program' else 0)
	_apply_writable(data.get('writable', []))
	_refresh_specs()
	_set_status('', C_MUTED)
	_popup_fit()
	_name_edit.grab_focus()

func _rebuild_macros() -> void:
	for child in _macros_box.get_children():
		_macros_box.remove_child(child)
		child.queue_free()
	for i in _macros.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override('separation', 6)
		_macros_box.add_child(row)
		var name_edit := LineEdit.new()
		name_edit.custom_minimum_size = Vector2(150, 28)
		name_edit.placeholder_text = '宏名'
		name_edit.text = str(_macros[i].get('name', ''))
		name_edit.text_changed.connect(_on_macro_name_changed.bind(i))
		row.add_child(name_edit)
		var value_edit := LineEdit.new()
		value_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_edit.custom_minimum_size = Vector2(0, 28)
		value_edit.placeholder_text = '默认源码内容，例如 20、"文字"、[1, 2]'
		value_edit.text = str(_macros[i].get('value', ''))
		value_edit.text_changed.connect(_on_macro_value_changed.bind(i))
		row.add_child(value_edit)
		var delete := Button.new()
		delete.text = '删除'
		delete.focus_mode = Control.FOCUS_NONE
		delete.custom_minimum_size = Vector2(54, 28)
		EditorTheme.style_button(delete, 'danger')
		delete.pressed.connect(_delete_macro.bind(i))
		row.add_child(delete)

func _add_macro() -> void:
	var names: Array = []
	for macro in _macros:
		names.append(str(macro.get('name', '')))
	var index := 1
	while names.has('macro_' + str(index)):
		index += 1
	_macros.append({'name': 'macro_' + str(index), 'value': ''})
	_macro_original_names.append('')
	_rebuild_macros()
	_refresh_specs()

func _on_macro_name_changed(text: String, index: int) -> void:
	if index < 0 or index >= _macros.size():
		return
	var old_name := str(_macros[index].get('name', ''))
	var new_name := text.strip_edges()
	if old_name == new_name:
		return
	_macros[index]['name'] = new_name
	# 宏名是引用的一部分，重命名同步改源码，避免高级积木变成不可解析状态。
	_item['command_list'] = str(_item.get('command_list', '')).replace(
			'${' + old_name + '}', '${' + new_name + '}')
	_refresh_specs()

func _on_macro_value_changed(text: String, index: int) -> void:
	if index >= 0 and index < _macros.size():
		_macros[index]['value'] = text

func _delete_macro(index: int) -> void:
	if index < 0 or index >= _macros.size():
		return
	var macro: Dictionary = _macros[index]
	# 删除参数 = 将当前默认值内联，源码仍可独立运行。
	_item['command_list'] = str(_item.get('command_list', '')).replace(
			'${' + str(macro.get('name', '')) + '}', str(macro.get('value', '')))
	_macros.remove_at(index)
	_macro_original_names.remove_at(index)
	_rebuild_macros()
	_refresh_specs()

func _current_macros() -> Array:
	return _macros.duplicate(true)

func _current_macro_renames() -> Dictionary:
	var renames: Dictionary = {}
	for i in mini(_macros.size(), _macro_original_names.size()):
		var old_name := str(_macro_original_names[i])
		var new_name := str(_macros[i].get('name', '')).strip_edges()
		if not old_name.is_empty() and old_name != new_name:
			renames[old_name] = new_name
	return renames

func _apply_writable(list) -> void:
	var wanted: Array = list if list is Array else []
	for gid in _checks:
		(_checks[gid] as CheckBox).set_pressed_no_signal(wanted.has(gid))

func _current_writable() -> Array:
	var out: Array = []
	for g in ItemTypes.CUSTOM_WRITABLE_GROUPS:
		var gid := str(g['id'])
		if (_checks[gid] as CheckBox).button_pressed:
			out.append(gid)
	return out

func _on_base_selected(index: int) -> void:
	_base = 'program' if index == 1 else 'advanced'
	_refresh_specs()

func _refresh_specs() -> void:
	_panel.set_specs(ItemTypes.preset_editor_specs(_item, _base, _resources, _macros))

func _on_value(key: String, value: Variant) -> void:
	ItemTypes.apply_value(_item, key, value)

func _on_confirm() -> void:
	var name := _name_edit.text.strip_edges()
	if name.is_empty():
		_set_status('预设名称不能为空', C_DANGER)
		return
	if name.length() > 24:
		_set_status('预设名称太长（最多 24 个字）', C_DANGER)
		return
	for ch in '/\\:*?"<>|':
		if name.contains(ch):
			_set_status('预设名称不能含文件名非法字符 / \\ : * ? " < > |', C_DANGER)
			return
	if name != _old_name and _existing_names.has(name):
		_set_status('已经有叫「%s」的自定义物件了' % name, C_DANGER)
		return
	var macro_names: Array = []
	for macro in _macros:
		var macro_name := str(macro.get('name', '')).strip_edges()
		if macro_name.is_empty():
			_set_status('宏名不能为空', C_DANGER)
			return
		if macro_names.has(macro_name):
			_set_status('宏名重复：' + macro_name, C_DANGER)
			return
		for ch in [' ', '\t', '\n', '\r', '$', '{', '}', ',']:
			if macro_name.contains(ch):
				_set_status('宏名不能含空白、$、花括号或逗号：' + macro_name, C_DANGER)
				return
		macro_names.append(macro_name)
	# 手写汇编里的 ${...} 也必须有定义，避免把占位符原样交给内核。
	var regex := RegEx.new()
	regex.compile('\\$\\{([^{}]*)\\}')
	for found in regex.search_all(str(_item.get('command_list', ''))):
		if not macro_names.has(found.get_string(1)):
			_set_status('源码引用了未定义宏：' + found.get_string(1), C_DANGER)
			return
	var item := _item.duplicate(true)
	for k in ['id', 'name', 'pos', 'preset', 'custom', 'custom_overrides', 'custom_macros']:
		item.erase(k)
	var data := {
		'base': _base,
		'writable': _current_writable(),
		'macros': _current_macros(),
		'item': item,
	}
	preset_saved.emit(_old_name, name, data, _current_macro_renames())
	hide()

func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override('font_color', color)
