class_name CompSlider
extends CompBase
## Scalar slider used for kernel opacity fields.
## spec: {type:'slider', key, label, value, min_value, max_value, step, percent, tooltip}

var _slider: HSlider
var _value_label: Label

func _build() -> void:
	var header := row()
	var title := field_label(str(spec.get('label', '数值')))
	title.tooltip_text = str(spec.get('tooltip', ''))
	header.add_child(title)
	_value_label = CompBase.mk_label('', CompBase.ui_font(), 11, EditorTheme.C_MUTED)
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_value_label)

	_slider = HSlider.new()
	_slider.min_value = float(spec.get('min_value', 0.0))
	_slider.max_value = float(spec.get('max_value', 1.0))
	_slider.step = float(spec.get('step', 0.01))
	_slider.value = float(spec.get('value', 1.0))
	_slider.custom_minimum_size = Vector2(0, 22)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.tooltip_text = str(spec.get('tooltip', ''))
	_slider.value_changed.connect(_on_changed)
	add_child(_slider)
	_refresh_value(_slider.value)

func _on_changed(next: float) -> void:
	_refresh_value(next)
	value_changed.emit(key, next)

func _refresh_value(next: float) -> void:
	if bool(spec.get('percent', true)):
		_value_label.text = '%d%%' % roundi(next * 100.0)
	else:
		_value_label.text = '%.2f' % next

func value() -> Variant:
	return float(_slider.value)
