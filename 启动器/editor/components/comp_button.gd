class_name CompButton
extends CompBase
## Action button routed through the inspector's existing action signal.

func _build() -> void:
	var b := Button.new()
	b.text = str(spec.get('text', '按钮'))
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 34)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	EditorTheme.style_button(b, str(spec.get('kind', 'accent')))
	b.pressed.connect(_on_press)
	add_child(b)

func _on_press() -> void:
	action_triggered.emit(str(spec.get('call_func_name', '')), self)
