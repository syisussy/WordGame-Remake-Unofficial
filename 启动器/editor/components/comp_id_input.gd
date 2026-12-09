class_name CompIdInput
extends CompBase
## 资源 id 单行输入（bgm_input / se_input 共用）。
## spec: {type:'bgm_input'|'se_input', key, text, placeholder_text, label}
## value(): id 字符串

var _edit: LineEdit

func _build() -> void:
	var h := row()
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		h.add_child(field_label(label_text))
	_edit = LineEdit.new()
	_edit.text = str(spec.get('text', ''))
	_edit.placeholder_text = str(spec.get('placeholder_text', ''))
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.custom_minimum_size = Vector2(0, 26)
	_edit.add_theme_font_override('font', CompBase.ui_font())
	_edit.add_theme_font_size_override('font_size', 14)
	_edit.add_theme_color_override('font_color', CompBase.C_WHITE)
	_edit.add_theme_color_override('font_placeholder_color', CompBase.C_GRAY)
	_edit.add_theme_stylebox_override('normal', CompBase.sb(Color(0.14, 0.14, 0.14, 1), CompBase.C_BORDER, 1))
	_edit.add_theme_stylebox_override('focus', CompBase.sb(Color(0.14, 0.14, 0.14, 1), CompBase.C_TEAL, 1))
	_edit.text_changed.connect(_on_changed)
	h.add_child(_edit)

func _on_changed(s: String) -> void:
	value_changed.emit(key, s)

func value() -> Variant:
	return _edit.text
