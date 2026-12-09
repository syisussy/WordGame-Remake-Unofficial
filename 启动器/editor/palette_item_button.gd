class_name PaletteItemButton
extends Button
## 物件栏放置按钮：两种放置方式并存——
##   单击 = 进入放置状态（舞台虚影跟随，左键落格，Shift 连放）
##   按住拖到舞台 = 直接拖拽放置（Godot 原生 drag & drop，落格即建物件）
## 外观/类型数据统一取自 ItemTypes.TOOL_STYLES。

@export var item_type := ''
@export var display_text := '打'
@export var display_color := Color(1, 1, 1, 1)

func _get_drag_data(_at: Vector2) -> Variant:
	if item_type == '':
		return null
	var st: Dictionary = ItemTypes.TOOL_STYLES.get(item_type, {})
	var prev := Label.new()
	prev.text = str(st.get('text', display_text))
	var col: Color = st.get('color', display_color)
	prev.add_theme_color_override('font_color', col)
	prev.add_theme_font_size_override('font_size', 38)
	var f := CompBase.zpix_font()
	if f != null:
		prev.add_theme_font_override('font', f)
	set_drag_preview(prev)
	return {'type': 'wgr_place', 'item_type': item_type}
