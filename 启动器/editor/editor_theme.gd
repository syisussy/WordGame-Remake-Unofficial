class_name EditorTheme
extends RefCounted
## Shared visual language for the editor workspace and inspector components.

const C_BG := Color('10161b')
const C_PANEL := Color('171f26')
const C_PANEL_RAISED := Color('1d2831')
const C_INPUT := Color('0d1318')
const C_BORDER := Color('2b3a44')
const C_BORDER_SOFT := Color('222f38')
const C_TEXT := Color('e6edf0')
const C_MUTED := Color('8d9da7')
const C_FAINT := Color('5e707b')
const C_TEAL := Color('35c8c6')
const C_TEAL_DARK := Color('173b3f')
const C_TEAL_HOVER := Color('245158')
const C_YELLOW := Color('f2d15c')
const C_DANGER := Color('ed7272')
const C_DANGER_DARK := Color('49272b')

static func ui_font() -> Font:
	const P := 'res://resources/fonts/Noto-Sans-SC-Bold-2.ttf'
	if ResourceLoader.exists(P):
		var f := load(P) as Font
		if f != null:
			return f
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(['Microsoft YaHei', 'Noto Sans SC', 'SimHei', 'sans-serif'])
	return sf

static func zpix_font() -> Font:
	const P := 'res://resources/fonts/Zpix-v3.1.6.ttf'
	if ResourceLoader.exists(P):
		var f := load(P) as Font
		if f != null:
			return f
	return ui_font()

static func sb(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 5, margin: int = 7) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if bw > 0:
		s.set_border_width_all(bw)
		s.border_color = border
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = mini(margin, 6)
	s.content_margin_bottom = mini(margin, 6)
	return s

static func create_theme() -> Theme:
	var t := Theme.new()
	t.default_font = ui_font()
	t.default_font_size = 13

	t.set_color('font_color', 'Label', C_TEXT)
	t.set_color('font_shadow_color', 'Label', Color(0, 0, 0, 0))

	for cls in ['Button', 'OptionButton', 'MenuButton']:
		t.set_font('font', cls, ui_font())
		t.set_font_size('font_size', cls, 13)
		t.set_color('font_color', cls, C_TEXT)
		t.set_color('font_hover_color', cls, C_TEXT)
		t.set_color('font_pressed_color', cls, C_TEXT)
		t.set_color('font_focus_color', cls, C_TEXT)
		t.set_color('font_disabled_color', cls, C_FAINT)
		t.set_stylebox('normal', cls, sb(C_PANEL_RAISED, C_BORDER, 1, 5, 9))
		t.set_stylebox('hover', cls, sb(C_TEAL_HOVER, C_TEAL_DARK, 1, 5, 9))
		t.set_stylebox('pressed', cls, sb(C_TEAL_DARK, C_TEAL, 1, 5, 9))
		t.set_stylebox('disabled', cls, sb(C_PANEL, C_BORDER_SOFT, 1, 5, 9))
		t.set_stylebox('focus', cls, sb(Color(0, 0, 0, 0), C_TEAL, 1, 5, 9))

	for cls in ['LineEdit', 'TextEdit']:
		t.set_font('font', cls, ui_font())
		t.set_font_size('font_size', cls, 13)
		t.set_color('font_color', cls, C_TEXT)
		t.set_color('font_selected_color', cls, C_BG)
		t.set_color('font_placeholder_color', cls, C_FAINT)
		t.set_color('caret_color', cls, C_TEAL)
		t.set_color('selection_color', cls, C_TEAL)
		t.set_stylebox('normal', cls, sb(C_INPUT, C_BORDER, 1, 5, 9))
		t.set_stylebox('focus', cls, sb(C_INPUT, C_TEAL, 1, 5, 9))
		t.set_stylebox('read_only', cls, sb(C_PANEL, C_BORDER_SOFT, 1, 5, 9))

	for cls in ['CheckBox', 'CheckButton']:
		t.set_font('font', cls, ui_font())
		t.set_font_size('font_size', cls, 13)
		t.set_color('font_color', cls, C_TEXT)
		t.set_color('font_hover_color', cls, C_TEXT)
		t.set_color('font_pressed_color', cls, C_TEXT)
		t.set_color('font_disabled_color', cls, C_FAINT)
		t.set_stylebox('normal', cls, sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4, 5))
		t.set_stylebox('hover', cls, sb(C_PANEL_RAISED, Color(0, 0, 0, 0), 0, 4, 5))
		t.set_stylebox('pressed', cls, sb(C_TEAL_DARK, Color(0, 0, 0, 0), 0, 4, 5))
		t.set_stylebox('focus', cls, sb(Color(0, 0, 0, 0), C_TEAL, 1, 4, 5))

	t.set_font('font', 'ItemList', ui_font())
	t.set_font_size('font_size', 'ItemList', 12)
	t.set_color('font_color', 'ItemList', C_TEXT)
	t.set_color('font_hovered_color', 'ItemList', C_TEXT)
	t.set_color('font_selected_color', 'ItemList', C_TEXT)
	t.set_color('guide_color', 'ItemList', C_BORDER)
	t.set_stylebox('panel', 'ItemList', sb(C_INPUT, C_BORDER_SOFT, 1, 5, 4))
	t.set_stylebox('focus', 'ItemList', sb(Color(0, 0, 0, 0), C_TEAL, 1, 5, 4))
	t.set_stylebox('hover', 'ItemList', sb(C_PANEL_RAISED, Color(0, 0, 0, 0), 0, 3, 5))
	t.set_stylebox('selected', 'ItemList', sb(C_TEAL_DARK, Color(0, 0, 0, 0), 0, 3, 5))
	t.set_stylebox('selected_focus', 'ItemList', sb(C_TEAL_DARK, C_TEAL, 1, 3, 5))

	t.set_stylebox('slider', 'HSlider', sb(C_BORDER, Color(0, 0, 0, 0), 0, 3, 0))
	t.set_stylebox('grabber_area', 'HSlider', sb(C_YELLOW, Color(0, 0, 0, 0), 0, 3, 0))
	t.set_stylebox('grabber_area_highlight', 'HSlider', sb(C_YELLOW.lightened(0.12), Color(0, 0, 0, 0), 0, 3, 0))

	for cls in ['VScrollBar', 'HScrollBar']:
		t.set_stylebox('scroll', cls, sb(C_INPUT, Color(0, 0, 0, 0), 0, 3, 0))
		t.set_stylebox('scroll_focus', cls, sb(C_INPUT, Color(0, 0, 0, 0), 0, 3, 0))
		t.set_stylebox('grabber', cls, sb(C_BORDER, Color(0, 0, 0, 0), 0, 3, 0))
		t.set_stylebox('grabber_highlight', cls, sb(C_MUTED, Color(0, 0, 0, 0), 0, 3, 0))
		t.set_stylebox('grabber_pressed', cls, sb(C_TEAL, Color(0, 0, 0, 0), 0, 3, 0))

	t.set_stylebox('panel', 'TooltipPanel', sb(C_PANEL_RAISED, C_BORDER, 1, 5, 8))
	t.set_color('font_color', 'TooltipLabel', C_TEXT)
	t.set_font('font', 'TooltipLabel', ui_font())
	t.set_font_size('font_size', 'TooltipLabel', 12)
	return t

## 编辑类弹窗占窗口可见区域的比例（宽, 高）。引擎默认的 popup_centered_ratio(0.96)
## 几乎铺满整屏，背后的舞台 / 检查器全被盖住；留出边距更实用。
const EDIT_DIALOG_RATIO := Vector2(0.72, 0.78)

## 按 EDIT_DIALOG_RATIO 算出的弹窗尺寸（内容单位，与 content_scale 无关）
static func edit_dialog_size(host: Control) -> Vector2i:
	var v: Vector2 = host.get_viewport().get_visible_rect().size
	return Vector2i(int(v.x * EDIT_DIALOG_RATIO.x), int(v.y * EDIT_DIALOG_RATIO.y))

## 把内嵌子窗口（AcceptDialog / ConfirmationDialog 等）刷成编辑器的深色面板：
## 默认主题对 ConfirmationDialog 没有独立样式，会回落到 Window 的浅色边框。
static func style_dialog(win: Window) -> void:
	win.add_theme_stylebox_override('panel', sb(C_PANEL, C_BORDER, 1, 6, 10))
	win.add_theme_stylebox_override('embedded_border', sb(C_PANEL, C_BORDER, 1, 8, 0))
	win.add_theme_stylebox_override('embedded_unfocused_border', sb(C_PANEL, C_BORDER_SOFT, 1, 8, 0))
	win.add_theme_color_override('title_color', C_TEXT)

static func style_button(b: Button, kind: String = 'default') -> void:
	var normal := C_PANEL_RAISED
	var hover := C_TEAL_HOVER
	var pressed := C_TEAL_DARK
	var border := C_BORDER
	var font := C_TEXT
	match kind:
		'accent':
			normal = C_TEAL_DARK
			hover = C_TEAL_HOVER
			border = C_TEAL
		'danger':
			normal = C_DANGER_DARK
			hover = Color('633137')
			pressed = Color('3b2024')
			border = Color('81434a')
			font = Color('ffb0b0')
		'ghost':
			normal = Color(0, 0, 0, 0)
			hover = C_PANEL_RAISED
			pressed = C_TEAL_DARK
			border = Color(0, 0, 0, 0)
		'palette':
			normal = C_INPUT
			hover = C_PANEL_RAISED
			pressed = C_TEAL_DARK
			border = C_BORDER_SOFT
	b.add_theme_font_override('font', ui_font())
	b.add_theme_font_size_override('font_size', 13)
	b.add_theme_color_override('font_color', font)
	b.add_theme_color_override('font_hover_color', font)
	b.add_theme_color_override('font_pressed_color', font)
	b.add_theme_stylebox_override('normal', sb(normal, border, 1, 5, 7))
	b.add_theme_stylebox_override('hover', sb(hover, C_TEAL if kind != 'danger' else C_DANGER, 1, 5, 7))
	b.add_theme_stylebox_override('pressed', sb(pressed, border, 1, 5, 7))
	b.add_theme_stylebox_override('focus', sb(Color(0, 0, 0, 0), C_TEAL, 1, 5, 7))
