class_name CompShortText
extends CompBase
## Single-line editor for names, tags and numeric kernel fields.

var _edit: LineEdit
var _commit_mode := false
var _last_committed := ''

func _build() -> void:
	var h := row()
	h.tooltip_text = str(spec.get('tooltip', ''))
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		var title := field_label(label_text)
		title.size_flags_horizontal = Control.SIZE_FILL
		title.custom_minimum_size = Vector2(54, 0)
		h.add_child(title)
	_edit = LineEdit.new()
	_edit.text = str(spec.get('text', ''))
	_last_committed = _edit.text
	_commit_mode = bool(spec.get('commit', false))
	_edit.placeholder_text = str(spec.get('placeholder_text', ''))
	_edit.tooltip_text = str(spec.get('tooltip', ''))
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.custom_minimum_size = Vector2(0, 30)
	_edit.add_theme_font_override('font', CompBase.ui_font())
	_edit.add_theme_font_size_override('font_size', 12)
	_edit.add_theme_color_override('font_color', EditorTheme.C_TEXT)
	_edit.add_theme_color_override('font_placeholder_color', EditorTheme.C_FAINT)
	_edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER, 1, 4, 7))
	_edit.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_TEAL, 1, 4, 7))
	if bool(spec.get('numeric', false)):
		_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	if _commit_mode:
		_edit.text_submitted.connect(_on_commit)
		_edit.focus_exited.connect(_commit)
	else:
		_edit.text_changed.connect(_on_changed)
	h.add_child(_edit)

func _on_changed(s: String) -> void:
	value_changed.emit(key, s)

func _on_commit(_s: String) -> void:
	_commit()

func _commit() -> void:
	if _edit == null or _edit.text == _last_committed:
		return
	_last_committed = _edit.text
	value_changed.emit(key, _last_committed)

## 面板重建前由 InspectorPanel 调用：输入框还没来得及失焦就被销毁时，
## 在这里补提交，避免「改完名字直接走人」被回档。
func flush_pending() -> void:
	if _commit_mode:
		_commit()

func value() -> Variant:
	return _edit.text
