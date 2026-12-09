class_name CompMapSize
extends CompBase
## 地图格数输入（列 × 栏）。spec: {type:'map_size', key, label, cols:int, rows:int}
## 下限与内核一致：32 × 18（BaseMap.size 最小 31×17，即一屏）。

const MIN_COLS := 32
const MIN_ROWS := 18
const MAX_COLS := 256
const MAX_ROWS := 256

var _cols: SpinBox
var _rows: SpinBox

func _build() -> void:
	var h := row()
	h.tooltip_text = str(spec.get('tooltip', '地图格数；相机跟随时的出图约束按这个尺寸计算'))
	var label_text := str(spec.get('label', ''))
	if label_text != '':
		var title := field_label(label_text)
		title.size_flags_horizontal = Control.SIZE_FILL
		title.custom_minimum_size = Vector2(64, 0)
		h.add_child(title)
	h.add_child(CompBase.mk_label('列', CompBase.ui_font(), 11, CompBase.C_GRAY))
	_cols = _mk_spin(int(spec.get('cols', MIN_COLS)), MIN_COLS, MAX_COLS)
	h.add_child(_cols)
	h.add_child(CompBase.mk_label('栏', CompBase.ui_font(), 11, CompBase.C_GRAY))
	_rows = _mk_spin(int(spec.get('rows', MIN_ROWS)), MIN_ROWS, MAX_ROWS)
	h.add_child(_rows)
	var unit := CompBase.mk_label('格', CompBase.ui_font(), 11, EditorTheme.C_FAINT)
	unit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(unit)

func _mk_spin(v: int, lo: int, hi: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.value = clampi(v, lo, hi)
	s.custom_minimum_size = Vector2(72, 30)
	s.add_theme_font_override('font', CompBase.ui_font())
	s.add_theme_font_size_override('font_size', 12)
	s.value_changed.connect(_on_changed)
	return s

func _on_changed(_v: float) -> void:
	value_changed.emit(key, value())

func value() -> Variant:
	return [int(_cols.value), int(_rows.value)]
