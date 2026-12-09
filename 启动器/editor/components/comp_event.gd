class_name CompEvent
extends CompBase
## 复合事件卡：内部嵌套 component 规格数组，由工厂递归 build 成子组件。
## spec: {type:'event', key, title, component: Array[规格字典]}
## value(): {子组件key: 子组件value}（只收 key 非空的）

var _inner: Array[CompBase] = []

func _build() -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override('panel', CompBase.sb(Color(0.19, 0.19, 0.19, 1), CompBase.C_BORDER, 1, 4))
	add_child(card)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override('separation', 6)
	card.add_child(col)
	var title := str(spec.get('title', ''))
	if title != '':
		col.add_child(CompBase.mk_label(title, CompBase.ui_font(), 13, CompBase.C_TEAL))
	var comps: Array = spec.get('component', [])
	for s in comps:
		var c := ComponentFactory.build(s)
		c.value_changed.connect(_on_inner_changed.bind(c))
		_inner.append(c)
		col.add_child(c)

func _on_inner_changed(ik: String, iv: Variant, c: CompBase) -> void:
	# 转发内部值变化，key 加前缀避免多张事件卡互相覆盖
	var k := ik
	if key != '':
		k = key + '/' + ik
	value_changed.emit(k, iv)

func value() -> Variant:
	var out := {}
	for c in _inner:
		if c.key != '':
			out[c.key] = c.value()
	return out
