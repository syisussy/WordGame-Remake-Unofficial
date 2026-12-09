class_name CompIconGrid
extends CompBase
## 地图包图标编辑器：固定 5×5 格，每格一个文字 + 颜色。
## 元数据 icon 数组按行优先存储 {char, color}，正好 25 项。

const SIDE := 5
const CELL_COUNT := SIDE * SIDE

var _cells: Array = []
var _selected := 0
var _buttons: Array[Button] = []
var _char_edit: LineEdit
var _picker: ColorPickerButton
var _syncing := false

func _build() -> void:
	var source: Array = spec.get('icon', [])
	for i in CELL_COUNT:
		var entry: Dictionary = {'char': '', 'color': '#FFFFFFFF'}
		if i < source.size() and source[i] is Dictionary:
			entry['char'] = str((source[i] as Dictionary).get('char', ''))
			entry['color'] = str((source[i] as Dictionary).get('color', '#FFFFFFFF'))
		_cells.append(entry)

	var title := field_label(str(spec.get('label', '关卡图标 · 5×5')))
	title.tooltip_text = '固定 5×5 格；点击格子后可修改文字与颜色'
	add_child(title)

	var grid := GridContainer.new()
	grid.columns = SIDE
	grid.add_theme_constant_override('h_separation', 5)
	grid.add_theme_constant_override('v_separation', 5)
	add_child(grid)
	for i in CELL_COUNT:
		var b := Button.new()
		b.custom_minimum_size = Vector2(38, 38)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = '第 %d 行第 %d 列' % [i / SIDE + 1, i % SIDE + 1]
		b.add_theme_font_override('font', CompBase.zpix_font())
		b.add_theme_font_size_override('font_size', 22)
		b.pressed.connect(_select_cell.bind(i))
		_buttons.append(b)
		grid.add_child(b)

	var edit_row := row()
	var char_label := CompBase.mk_label('文字', CompBase.ui_font(), 12, EditorTheme.C_MUTED)
	edit_row.add_child(char_label)
	_char_edit = LineEdit.new()
	_char_edit.max_length = 1
	_char_edit.custom_minimum_size = Vector2(48, 29)
	_char_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_edit.add_theme_font_override('font', CompBase.zpix_font())
	_char_edit.add_theme_font_size_override('font_size', 18)
	_char_edit.text_changed.connect(_on_char_changed)
	edit_row.add_child(_char_edit)
	var color_label := CompBase.mk_label('颜色', CompBase.ui_font(), 12, EditorTheme.C_MUTED)
	edit_row.add_child(color_label)
	_picker = ColorPickerButton.new()
	_picker.custom_minimum_size = Vector2(38, 29)
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.color_changed.connect(_on_color_changed)
	edit_row.add_child(_picker)
	var clear := Button.new()
	clear.text = '清空格子'
	clear.focus_mode = Control.FOCUS_NONE
	clear.custom_minimum_size = Vector2(0, 29)
	EditorTheme.style_button(clear, 'ghost')
	clear.add_theme_font_size_override('font_size', 11)
	clear.pressed.connect(_clear_cell)
	edit_row.add_child(clear)

	_refresh_buttons()
	_sync_editor()

func _select_cell(i: int) -> void:
	_selected = i
	_refresh_buttons()
	_sync_editor()

func _on_char_changed(value: String) -> void:
	if _syncing:
		return
	_cells[_selected]['char'] = value.substr(0, 1)
	_refresh_buttons()
	_emit()

func _on_color_changed(color: Color) -> void:
	if _syncing:
		return
	_cells[_selected]['color'] = '#' + color.to_html(true).to_upper()
	_refresh_buttons()
	_emit()

func _clear_cell() -> void:
	_cells[_selected]['char'] = ''
	_refresh_buttons()
	_sync_editor()
	_emit()

func _sync_editor() -> void:
	_syncing = true
	var entry: Dictionary = _cells[_selected]
	_char_edit.text = str(entry['char'])
	var html := str(entry['color'])
	_picker.color = Color.html(html) if Color.html_is_valid(html) else Color.WHITE
	_syncing = false

func _refresh_buttons() -> void:
	for i in _buttons.size():
		var entry: Dictionary = _cells[i]
		var b := _buttons[i]
		b.text = str(entry['char'])
		var col := Color.WHITE
		var html := str(entry['color'])
		if Color.html_is_valid(html):
			col = Color.html(html)
		b.add_theme_color_override('font_color', col)
		var bg := EditorTheme.C_INPUT if str(entry['char']) != '' else EditorTheme.C_PANEL
		var border := EditorTheme.C_YELLOW if i == _selected else EditorTheme.C_BORDER
		b.add_theme_stylebox_override('normal', EditorTheme.sb(bg, border, 2 if i == _selected else 1, 4, 2))
		b.add_theme_stylebox_override('hover', EditorTheme.sb(EditorTheme.C_TEAL_HOVER, border, 2 if i == _selected else 1, 4, 2))
		b.add_theme_stylebox_override('pressed', EditorTheme.sb(EditorTheme.C_TEAL_DARK, EditorTheme.C_TEAL, 2, 4, 2))

func _emit() -> void:
	value_changed.emit(key, value())

func value() -> Variant:
	return _cells.duplicate(true)
