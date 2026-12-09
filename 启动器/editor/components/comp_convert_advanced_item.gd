class_name CompConvertAdvancedItem
extends CompBase
## Converts a restricted preset into the full kernel-field inspector.

func _build() -> void:
	var b := Button.new()
	b.text = str(spec.get('text', '转换为高级物件'))
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 34)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	EditorTheme.style_button(b, 'ghost')
	b.add_theme_color_override('font_color', EditorTheme.C_YELLOW)
	b.add_theme_color_override('font_hover_color', EditorTheme.C_YELLOW)
	b.pressed.connect(_on_press)
	add_child(b)

func _on_press() -> void:
	action_triggered.emit('convert_advanced_item', self)
