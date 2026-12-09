class_name CompSwitchGroup
extends CompBase
## Boolean kernel fields presented as generous switch rows.
## value() retains the original Array[bool] contract.

var _vals: Array[bool] = []

func _build() -> void:
	var g: Array = spec.get('group', [])
	for i in g.size():
		_vals.append(bool(g[i]))
	var h := row()
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		h.add_child(field_label(label_text))
	var labels: Array = spec.get('labels', [])
	for i in _vals.size():
		var cb := CheckButton.new()
		cb.button_pressed = _vals[i]
		cb.custom_minimum_size = Vector2(0, 29)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.focus_mode = Control.FOCUS_NONE
		cb.tooltip_text = str(spec.get('tooltip', ''))
		if i < labels.size():
			cb.text = str(labels[i])
		cb.toggled.connect(_on_toggle.bind(i))
		h.add_child(cb)

func _on_toggle(pressed: bool, i: int) -> void:
	if i >= 0 and i < _vals.size():
		_vals[i] = pressed
	value_changed.emit(key, value())

func value() -> Variant:
	return _vals
