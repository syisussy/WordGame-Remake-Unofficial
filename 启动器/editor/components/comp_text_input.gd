class_name CompTextInput
extends CompBase
## Multiline text editor with quick character insertion.
## spec: {type:'text_input', key, text, placeholder_text, min_height, label, tooltip}

const QUICK_CHARS := ['＿', '「」', '『』', '，', '。']
var _edit: TextEdit
var _expanded_dialog: ConfirmationDialog
var _expanded_edit: TextEdit
var _suspend_changes := false
var _commit_mode := false
var _last_committed := ''

func _build() -> void:
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		var title := field_label(label_text)
		title.tooltip_text = str(spec.get('tooltip', ''))
		add_child(title)
	var chars := row()
	chars.add_theme_constant_override('separation', 5)
	if bool(spec.get('quick_chars', true)):
		for ch in QUICK_CHARS:
			chars.add_child(_mk_quick(str(ch)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chars.add_child(spacer)
	var expand := Button.new()
	expand.text = '展开'
	expand.tooltip_text = '在接近全屏的大编辑器中编写，应用后写回'
	expand.focus_mode = Control.FOCUS_NONE
	expand.custom_minimum_size = Vector2(54, 25)
	EditorTheme.style_button(expand, 'ghost')
	expand.add_theme_font_size_override('font_size', 11)
	expand.add_theme_color_override('font_color', EditorTheme.C_TEAL)
	expand.pressed.connect(_open_expanded)
	chars.add_child(expand)
	_edit = TextEdit.new()
	_edit.text = str(spec.get('text', ''))
	_last_committed = _edit.text
	_commit_mode = bool(spec.get('commit', false))
	_edit.placeholder_text = str(spec.get('placeholder_text', ''))
	_edit.tooltip_text = str(spec.get('tooltip', ''))
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.custom_minimum_size = Vector2(0, float(spec.get('min_height', 96)))
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.add_theme_font_override('font', CompBase.zpix_font())
	_edit.add_theme_font_size_override('font_size', 18)
	_edit.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	_edit.add_theme_color_override('font_placeholder_color', EditorTheme.C_FAINT)
	_edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER, 1, 5, 8))
	_edit.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_TEAL, 1, 5, 8))
	add_child(_edit)
	if _commit_mode:
		_edit.focus_exited.connect(_commit)
	else:
		_edit.text_changed.connect(_on_changed)

func _mk_quick(ch: String) -> Button:
	var b := Button.new()
	b.text = ch
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(31, 25)
	b.add_theme_font_override('font', CompBase.zpix_font())
	b.add_theme_font_size_override('font_size', 14)
	b.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	b.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_PANEL_RAISED, EditorTheme.C_BORDER_SOFT, 1, 4, 5))
	b.add_theme_stylebox_override('hover', EditorTheme.sb(EditorTheme.C_TEAL_HOVER, EditorTheme.C_BORDER, 1, 4, 5))
	b.add_theme_stylebox_override('pressed', EditorTheme.sb(EditorTheme.C_TEAL_DARK, EditorTheme.C_TEAL, 1, 4, 5))
	b.pressed.connect(_on_quick.bind(ch))
	return b

func _on_quick(ch: String) -> void:
	_edit.insert_text_at_caret(ch)
	if ch == '「」' or ch == '『』':
		_edit.set_caret_column(maxi(_edit.get_caret_column() - 1, 0))

func _open_expanded() -> void:
	if _expanded_dialog == null:
		_expanded_dialog = ConfirmationDialog.new()
		_expanded_dialog.set_meta('editor_local_text_history', true)
		_expanded_dialog.min_size = Vector2i(900, 560)
		_expanded_dialog.theme = EditorTheme.create_theme()
		EditorTheme.style_dialog(_expanded_dialog)
		_expanded_dialog.get_ok_button().text = '应用'
		_expanded_dialog.get_cancel_button().text = '取消'
		EditorTheme.style_button(_expanded_dialog.get_ok_button(), 'accent')
		EditorTheme.style_button(_expanded_dialog.get_cancel_button(), 'default')
		_expanded_edit = TextEdit.new()
		_expanded_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_expanded_edit.custom_minimum_size = Vector2(880, 510)
		_expanded_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_expanded_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_expanded_edit.add_theme_font_override('font', CompBase.zpix_font())
		_expanded_edit.add_theme_font_size_override('font_size', 22)
		_expanded_edit.add_theme_color_override('font_color', EditorTheme.C_TEXT)
		_expanded_edit.add_theme_color_override('font_placeholder_color', EditorTheme.C_FAINT)
		_expanded_edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER, 1, 5, 10))
		_expanded_edit.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_TEAL, 1, 5, 10))
		_expanded_dialog.add_child(_expanded_edit)
		_expanded_dialog.confirmed.connect(_apply_expanded)
		add_child(_expanded_dialog)
	_expanded_dialog.title = '展开编辑 · ' + str(spec.get('label', '多行文本'))
	_expanded_edit.text = _edit.text
	_expanded_edit.placeholder_text = str(spec.get('placeholder_text', ''))
	_expanded_dialog.popup_centered(EditorTheme.edit_dialog_size(self))
	_expanded_edit.grab_focus()
	var last_line := maxi(_expanded_edit.get_line_count() - 1, 0)
	_expanded_edit.set_caret_line(last_line)
	_expanded_edit.set_caret_column(_expanded_edit.get_line(last_line).length())

func _apply_expanded() -> void:
	if _expanded_edit == null or _expanded_edit.text == _edit.text:
		return
	_suspend_changes = true
	_edit.text = _expanded_edit.text
	_last_committed = _edit.text
	_suspend_changes = false
	value_changed.emit(key, _edit.text)

func _commit() -> void:
	if _edit == null or _edit.text == _last_committed:
		return
	_last_committed = _edit.text
	value_changed.emit(key, _edit.text)

## 面板重建前补提交（同 CompShortText，防止未失焦的改动被 set_specs 丢弃）
func flush_pending() -> void:
	if _commit_mode:
		_commit()

func _on_changed() -> void:
	if not _suspend_changes:
		value_changed.emit(key, _edit.text)

func value() -> Variant:
	return _edit.text
