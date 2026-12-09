class_name CompModeInput
extends CompBase
## Mutually exclusive mode buttons; values remain the kernel's raw strings.
## spec: {type:'mode_input', key, option, labels, selected, label, tooltip}

var _options: Array = []
var _btns: Array[Button] = []
var _sel := -1

func _build() -> void:
	_options = spec.get('option', [])
	var labels: Array = spec.get('labels', [])
	# wrap=true 时用 HFlowContainer：HBox 会把所有按钮的最小宽度累加进整行 minimum
	# width，入口关卡那种几十个按钮会把检查器一路撑宽。Flow 的 minimum width 只取
	# 单个按钮宽度、装不下自动换行，控制台宽度不再随关卡数增长。默认仍用 HBox，
	# 避免影响图层/玩法等按钮少、需要均分铺满的用法。
	var h: Container
	if bool(spec.get('wrap', false)):
		h = HFlowContainer.new()
	else:
		h = HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override('separation', 6)
	add_child(h)
	h.tooltip_text = str(spec.get('tooltip', ''))
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		var title := field_label(label_text)
		title.size_flags_horizontal = Control.SIZE_FILL
		title.custom_minimum_size = Vector2(42, 0)
		h.add_child(title)
	for i in _options.size():
		var b := Button.new()
		b.text = str(labels[i]) if i < labels.size() else str(_options[i])
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 29)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override('font', CompBase.ui_font())
		b.add_theme_font_size_override('font_size', 12)
		b.add_theme_color_override('font_color', EditorTheme.C_TEXT)
		b.add_theme_color_override('font_hover_color', EditorTheme.C_TEXT)
		b.add_theme_color_override('font_pressed_color', EditorTheme.C_TEXT)
		b.tooltip_text = str(_options[i])
		b.toggled.connect(_on_toggle.bind(i))
		_btns.append(b)
		h.add_child(b)
	var want := int(spec.get('selected', -1))
	if want >= 0 and want < _btns.size():
		_btns[want].set_pressed_no_signal(true)
		_sel = want
	_refresh()

func _on_toggle(pressed: bool, i: int) -> void:
	if pressed:
		_sel = i
		for j in _btns.size():
			_btns[j].set_pressed_no_signal(j == i)
	elif _sel == i:
		_btns[i].set_pressed_no_signal(true)
		return
	_refresh()
	value_changed.emit(key, value())

func _refresh() -> void:
	for i in _btns.size():
		var selected := i == _sel
		var bg := EditorTheme.C_TEAL_DARK if selected else EditorTheme.C_INPUT
		var border := EditorTheme.C_TEAL if selected else EditorTheme.C_BORDER
		_btns[i].add_theme_stylebox_override('normal', EditorTheme.sb(bg, border, 1, 4, 6))
		_btns[i].add_theme_stylebox_override('pressed', EditorTheme.sb(bg, border, 1, 4, 6))
		_btns[i].add_theme_stylebox_override('hover', EditorTheme.sb(EditorTheme.C_TEAL_HOVER, EditorTheme.C_TEAL, 1, 4, 6))
		_btns[i].add_theme_color_override('font_color', EditorTheme.C_YELLOW if selected else EditorTheme.C_MUTED)
		_btns[i].add_theme_color_override('font_pressed_color', EditorTheme.C_YELLOW if selected else EditorTheme.C_MUTED)

func value() -> Variant:
	if _sel >= 0 and _sel < _options.size():
		return str(_options[_sel])
	return ''
