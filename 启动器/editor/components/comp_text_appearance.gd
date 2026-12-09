class_name CompTextAppearance
extends CompBase
## Composite editor for the kernel's text, text_color and animation fields.
## spec: {type:'text_appearance', text, color, animation, placeholder_text, min_height, label}

const QUICK_CHARS := ['＿', '&', '`', '「」', '『』', '，', '。']
const PRESET_COLORS: Array = [
	{'name': '雪白', 'value': '#FFFFFFFF'},
	{'name': '明黄', 'value': '#F2D15CFF'},
	{'name': '青绿', 'value': '#35C8C6FF'},
	{'name': '朱红', 'value': '#ED7272FF'},
	{'name': '草绿', 'value': '#7FCB76FF'},
	{'name': '暖橙', 'value': '#EDA35CFF'},
	{'name': '淡紫', 'value': '#B9A1E3FF'},
	{'name': '石灰', 'value': '#8D9DA7FF'},
]

var _edit: TextEdit
var _picker: ColorPickerButton
var _hex: LineEdit
var _animation: CheckButton
var _preview: Control
var _swatches: Array[Button] = []
var _color := Color.WHITE
var _syncing := false

func _build() -> void:
	var initial := str(spec.get('color', '#FFFFFFFF'))
	if Color.html_is_valid(initial):
		_color = Color.html(initial)
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		add_child(field_label(label_text))

	var chars := row()
	chars.add_theme_constant_override('separation', 5)
	for ch in QUICK_CHARS:
		chars.add_child(_mk_quick(str(ch)))

	_edit = TextEdit.new()
	_edit.text = str(spec.get('text', ''))
	_edit.placeholder_text = str(spec.get('placeholder_text', '输入物件字面…'))
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.custom_minimum_size = Vector2(0, float(spec.get('min_height', 88)))
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.add_theme_font_override('font', CompBase.zpix_font())
	_edit.add_theme_font_size_override('font_size', 21)
	_edit.add_theme_color_override('font_color', _color)
	_edit.add_theme_color_override('font_placeholder_color', EditorTheme.C_FAINT)
	_edit.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_BORDER, 1, 5, 9))
	_edit.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_TEAL, 1, 5, 9))
	add_child(_edit)
	_edit.text_changed.connect(_on_text_changed)
	var preview_title := field_label('字面预览 · & 与真实换行都会换行，＿为空位，` 为实心块')
	preview_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(preview_title)
	# 字面预览是自绘控件（item_text_view.gd）：_refresh_size 按整段字面格数
	# 设 custom_minimum_size，字库那种满屏字面会把它顶到巨大。直接 add_child
	# 会让 min size 一路把整个检查器撑大，而且没有滑动条看不全。
	# 套一个固定高度的 ScrollContainer：预览自己滚，父容器尺寸不再被它决定。
	var preview_scroll := ScrollContainer.new()
	preview_scroll.custom_minimum_size = Vector2(0, 190)
	preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preview_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preview_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(preview_scroll)
	_preview = load('res://editor/item_text_view.gd').new()
	_preview.text = _edit.text
	_preview.text_color = _color
	_preview.backrect_opacity = 1.0
	_preview.add_theme_stylebox_override('panel', EditorTheme.sb(EditorTheme.C_PANEL, EditorTheme.C_BORDER_SOFT, 1, 4, 6))
	preview_scroll.add_child(_preview)

	var color_title := field_label('字色')
	color_title.tooltip_text = '对应内核 text_color 字段，支持 #RRGGBB 或 #RRGGBBAA'
	add_child(color_title)
	var colors := row()
	colors.add_theme_constant_override('separation', 5)
	for entry in PRESET_COLORS:
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(24, 25)
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.tooltip_text = str(entry['name'])
		swatch.pressed.connect(_on_preset.bind(str(entry['value'])))
		_swatches.append(swatch)
		colors.add_child(swatch)

	var custom_color := row()
	custom_color.add_theme_constant_override('separation', 6)
	var custom_label := CompBase.mk_label('自定义', CompBase.ui_font(), 11, EditorTheme.C_MUTED)
	custom_color.add_child(custom_label)
	_picker = ColorPickerButton.new()
	_picker.color = _color
	_picker.custom_minimum_size = Vector2(36, 26)
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.tooltip_text = '自定义字色'
	_picker.color_changed.connect(_on_picker_changed)
	custom_color.add_child(_picker)

	_hex = LineEdit.new()
	_hex.custom_minimum_size = Vector2(92, 27)
	_hex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hex.max_length = 9
	_hex.placeholder_text = '#RRGGBBAA'
	_hex.tooltip_text = '输入 #RRGGBB 或 #RRGGBBAA，回车应用'
	_hex.add_theme_font_override('font', CompBase.ui_font())
	_hex.add_theme_font_size_override('font_size', 11)
	_hex.text_submitted.connect(_on_hex_submitted)
	_hex.focus_exited.connect(_on_hex_focus_exited)
	custom_color.add_child(_hex)

	var animation_row := row()
	var animation_label := CompBase.mk_label('字面动画', CompBase.ui_font(), 12, EditorTheme.C_TEXT)
	animation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	animation_label.tooltip_text = '对应内核 animation 字段'
	animation_row.add_child(animation_label)
	_animation = CheckButton.new()
	_animation.button_pressed = bool(spec.get('animation', false))
	_animation.focus_mode = Control.FOCUS_NONE
	_animation.tooltip_text = '启用或关闭此物件的字面动画'
	_animation.toggled.connect(_on_animation_toggled)
	animation_row.add_child(_animation)
	_syncing = true
	_sync_color_controls()
	_syncing = false

func _mk_quick(ch: String) -> Button:
	var b := Button.new()
	b.text = ch
	b.tooltip_text = '插入内核换行控制符 &' if ch == '&' else ('插入实心块字符' if ch == '`' else '插入 ' + ch)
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

func _on_text_changed() -> void:
	if _preview != null:
		_preview.text = _edit.text
	value_changed.emit('text', _edit.text)

func _on_preset(html: String) -> void:
	_set_color(Color.html(html), true)

func _on_picker_changed(color: Color) -> void:
	if not _syncing:
		_set_color(color, true)

func _set_color(color: Color, notify: bool) -> void:
	if _syncing:
		return
	_syncing = true
	_color = color
	_sync_color_controls()
	_syncing = false
	if notify:
		value_changed.emit('text_color', _color_html())

func _sync_color_controls() -> void:
	if _picker != null:
		_picker.color = _color
	if _hex != null:
		_hex.text = _color_html()
		_mark_hex_valid(true)
	if _edit != null:
		_edit.add_theme_color_override('font_color', _color)
	if _preview != null:
		_preview.text_color = _color
	for i in _swatches.size():
		var selected := Color.html(str(PRESET_COLORS[i]['value'])).to_html(true) == _color.to_html(true)
		var bg := Color.html(str(PRESET_COLORS[i]['value']))
		var border := EditorTheme.C_YELLOW if selected else EditorTheme.C_BORDER
		_swatches[i].add_theme_stylebox_override('normal', EditorTheme.sb(bg, border, 2 if selected else 1, 4, 0))
		_swatches[i].add_theme_stylebox_override('hover', EditorTheme.sb(bg.lightened(0.08), EditorTheme.C_TEXT, 1, 4, 0))
		_swatches[i].add_theme_stylebox_override('pressed', EditorTheme.sb(bg.darkened(0.08), EditorTheme.C_YELLOW, 2, 4, 0))

func _color_html() -> String:
	return '#' + _color.to_html(true).to_upper()

func _on_hex_submitted(value: String) -> void:
	_apply_hex(value)

func _on_hex_focus_exited() -> void:
	_apply_hex(_hex.text)

func _apply_hex(value: String) -> void:
	if _syncing:
		return
	var html := value.strip_edges().to_upper()
	if not html.begins_with('#'):
		html = '#' + html
	if Color.html_is_valid(html):
		_set_color(Color.html(html), true)
	else:
		_hex.text = _color_html()
		_mark_hex_valid(false)

func _mark_hex_valid(valid: bool) -> void:
	var border := EditorTheme.C_BORDER if valid else EditorTheme.C_DANGER
	_hex.add_theme_stylebox_override('normal', EditorTheme.sb(EditorTheme.C_INPUT, border, 1, 4, 6))
	_hex.add_theme_stylebox_override('focus', EditorTheme.sb(EditorTheme.C_INPUT, EditorTheme.C_TEAL if valid else EditorTheme.C_DANGER, 1, 4, 6))

func _on_animation_toggled(pressed: bool) -> void:
	value_changed.emit('animation', pressed)

func value() -> Variant:
	return {
		'text': _edit.text,
		'text_color': _color_html(),
		'animation': _animation.button_pressed,
	}
