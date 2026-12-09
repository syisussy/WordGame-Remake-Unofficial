class_name CompPosInput
extends CompBase
## X/Y 整数坐标输入。
## spec: {type:'pos_input', key, x:int, y:int, label}
## value(): [x:int, y:int]

var _sx: SpinBox
var _sy: SpinBox

func _build() -> void:
	var h := row()
	h.tooltip_text = str(spec.get('tooltip', ''))
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		var title := field_label(label_text)
		title.size_flags_horizontal = Control.SIZE_FILL
		title.custom_minimum_size = Vector2(48, 0)
		h.add_child(title)
	h.add_child(CompBase.mk_label('列', CompBase.ui_font(), 11, CompBase.C_GRAY))
	_sx = _mk_spin(float(spec.get('x', 0)))
	h.add_child(_sx)
	h.add_child(CompBase.mk_label('栏', CompBase.ui_font(), 11, CompBase.C_GRAY))
	_sy = _mk_spin(float(spec.get('y', 0)))
	h.add_child(_sy)

func _mk_spin(v: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = -9999
	s.max_value = 9999
	s.step = 1
	s.value = v
	s.custom_minimum_size = Vector2(68, 30)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_theme_font_override('font', CompBase.ui_font())
	s.add_theme_font_size_override('font_size', 12)
	s.value_changed.connect(_on_changed)
	return s

func _on_changed(_v: float) -> void:
	value_changed.emit(key, value())

func value() -> Variant:
	return [int(_sx.value), int(_sy.value)]
