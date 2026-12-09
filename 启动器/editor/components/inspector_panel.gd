class_name InspectorPanel
extends ScrollContainer
## 数组驱动的检查器面板：set_specs(规格数组) 即整页重建。
## values() 收集所有 key 非空组件的当前值；action_requested 转发子组件动作（source 为按钮自身）。

signal action_requested(action: String, source: CompBase)
signal value_changed(key: String, value: Variant)

var _comps: Array[CompBase] = []
var _col: VBoxContainer

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override('margin_left', 14)
	margin.add_theme_constant_override('margin_top', 13)
	margin.add_theme_constant_override('margin_right', 14)
	margin.add_theme_constant_override('margin_bottom', 16)
	add_child(margin)
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_theme_constant_override('separation', 10)
	margin.add_child(_col)

## 面板重建前补提交「未失焦」的编辑值（改名回档的根因：queue_free 直接
## 销毁输入框，focus_exited 来不及触发）。由 editor_shell 在 _open_inspector
## 开头、_ins_item_id 仍指向被编辑物件时调用。
func flush_pending() -> void:
	for c in _comps:
		c.flush_pending()

func set_specs(specs: Array) -> void:
	for c in _col.get_children():
		_col.remove_child(c)
		c.queue_free()
	_comps.clear()
	for s in specs:
		var comp := ComponentFactory.build(s)
		comp.value_changed.connect(_on_value)
		comp.action_triggered.connect(_on_action)
		_col.add_child(comp)
		_comps.append(comp)

func _on_value(key: String, value: Variant) -> void:
	value_changed.emit(key, value)

func _on_action(action: String, source: CompBase) -> void:
	action_requested.emit(action, source)

func values() -> Dictionary:
	var out := {}
	for c in _comps:
		if c.key != '':
			out[c.key] = c.value()
	return out
