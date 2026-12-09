class_name CompItemInput
extends CompBase
## 物件选择器：物字深底方块 + 状态文字 + ▾。
## spec: {type:'item_input', key, item:String, char:String, label}
## 点击方块发 action_triggered('pick_item', self)，数据层接上后弹选择列表。

var _item := ''
var _state: Label

func _build() -> void:
	_item = str(spec.get('item', ''))
	var h := row()
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		h.add_child(field_label(label_text))
	var sq := Button.new()
	sq.text = str(spec.get('char', '？'))
	sq.focus_mode = Control.FOCUS_NONE
	sq.custom_minimum_size = Vector2(46, 46)
	sq.add_theme_font_override('font', CompBase.zpix_font())
	sq.add_theme_font_size_override('font_size', 26)
	sq.add_theme_color_override('font_color', CompBase.C_WHITE)
	sq.add_theme_stylebox_override('normal', CompBase.sb(CompBase.C_DARK, CompBase.C_BORDER, 1, 4))
	sq.add_theme_stylebox_override('hover', CompBase.sb(Color(0.30, 0.30, 0.30, 1), CompBase.C_BORDER, 1, 4))
	sq.add_theme_stylebox_override('pressed', CompBase.sb(CompBase.C_DARK, CompBase.C_TEAL, 2, 4))
	sq.pressed.connect(_on_pick)
	h.add_child(sq)
	_state = CompBase.mk_label('尚未选取', CompBase.ui_font(), 13, CompBase.C_GRAY)
	h.add_child(_state)
	h.add_child(CompBase.mk_label('▾', CompBase.ui_font(), 14, CompBase.C_GRAY))
	_refresh_state()

func _on_pick() -> void:
	action_triggered.emit('pick_item', self)

## 数据层接上后由外部调用，更新选中物件与状态文字
func set_item(s: String) -> void:
	_item = s
	_refresh_state()

func _refresh_state() -> void:
	if _state == null:
		return
	if _item == '':
		_state.text = '尚未选取'
		_state.add_theme_color_override('font_color', CompBase.C_GRAY)
	else:
		_state.text = _item
		_state.add_theme_color_override('font_color', CompBase.C_WHITE)

func value() -> Variant:
	return _item
