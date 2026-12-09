class_name CompLabel
extends CompBase
## Informational labels, section headings and inspector empty states.
## spec: {type:'label', text, subtext, size, offset, header, section, empty}

func _build() -> void:
	if bool(spec.get('header', false)):
		_build_header()
	elif bool(spec.get('section', false)):
		_build_section()
	elif bool(spec.get('empty', false)):
		_build_empty()
	else:
		_build_plain()

func _build_header() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override('separation', 4)
	add_child(box)
	var title := CompBase.mk_label(str(spec.get('text', '')), CompBase.ui_font(), 18, EditorTheme.C_TEXT)
	box.add_child(title)
	var subtext := str(spec.get('subtext', ''))
	if subtext != '':
		var sub := CompBase.mk_label(subtext, CompBase.ui_font(), 10, EditorTheme.C_MUTED)
		box.add_child(sub)
	var line := HSeparator.new()
	line.add_theme_constant_override('separation', 8)
	box.add_child(line)

func _build_section() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override('margin_top', 8)
	margin.add_theme_constant_override('margin_bottom', 1)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override('separation', 8)
	margin.add_child(row)
	var title := CompBase.mk_label(str(spec.get('text', '')), CompBase.ui_font(), 11, EditorTheme.C_TEAL)
	row.add_child(title)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)

func _build_empty() -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 172)
	panel.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER_SOFT, 1, 6, 14))
	add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override('separation', 12)
	panel.add_child(box)
	var glyph := CompBase.mk_label('字', CompBase.zpix_font(), 38, EditorTheme.C_TEAL_DARK)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(glyph)
	var text := CompBase.mk_label(str(spec.get('text', '')), CompBase.ui_font(), 12, EditorTheme.C_MUTED)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)

func _build_plain() -> void:
	var mc := MarginContainer.new()
	var off: Array = spec.get('offset', [0, 0])
	var ox := int(off[0]) if off.size() > 0 else 0
	var oy := int(off[1]) if off.size() > 1 else 0
	mc.add_theme_constant_override('margin_left', maxi(ox, 0))
	mc.add_theme_constant_override('margin_top', maxi(oy, 0))
	add_child(mc)
	var sz := int(spec.get('size', 12))
	var l := CompBase.mk_label(str(spec.get('text', '')), CompBase.ui_font(), sz, EditorTheme.C_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mc.add_child(l)
