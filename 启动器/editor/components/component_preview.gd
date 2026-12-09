class_name ComponentPreview
extends Control
## F6 预览：左侧 demo 列表切页，右侧 InspectorPanel 渲染规格数组。
## 纯 UI 组件系统演示，不接数据层。

var _panel: InspectorPanel

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.12, 0.12, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var split := HSplitContainer.new()
	split.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(split)
	var left := ScrollContainer.new()
	left.custom_minimum_size = Vector2(170, 0)
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(left)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override('separation', 6)
	left.add_child(lv)
	lv.add_child(CompBase.mk_label('组件系统预览', CompBase.ui_font(), 16, CompBase.C_WHITE))
	var demos := _demos()
	for i in demos.size():
		var d: Dictionary = demos[i]
		var b := _mk_demo_btn(str(d.get('name', '')))
		b.pressed.connect(_on_demo.bind(i, demos))
		lv.add_child(b)
	_panel = InspectorPanel.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var psb := CompBase.sb(Color(0.25, 0.25, 0.25, 1), CompBase.C_BORDER)
	psb.content_margin_left = 10.0
	psb.content_margin_right = 10.0
	psb.content_margin_top = 10.0
	psb.content_margin_bottom = 10.0
	_panel.add_theme_stylebox_override('panel', psb)
	_panel.action_requested.connect(_on_action)
	split.add_child(_panel)
	_on_demo(0, demos)

func _mk_demo_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.add_theme_font_override('font', CompBase.ui_font())
	b.add_theme_font_size_override('font_size', 13)
	b.add_theme_color_override('font_color', CompBase.C_WHITE)
	b.add_theme_stylebox_override('normal', CompBase.sb(Color(0.20, 0.20, 0.20, 1), CompBase.C_BORDER, 1))
	b.add_theme_stylebox_override('hover', CompBase.sb(Color(0.28, 0.28, 0.28, 1), CompBase.C_BORDER, 1))
	b.add_theme_stylebox_override('pressed', CompBase.sb(Color(0.16, 0.16, 0.16, 1), CompBase.C_TEAL, 1))
	return b

func _on_demo(i: int, demos: Array) -> void:
	var d: Dictionary = demos[i]
	_panel.set_specs(d.get('specs', []))

func _on_action(action: String, source: CompBase) -> void:
	print('[ComponentPreview] action=%s source=%s values=%s' % [action, str(source), str(_panel.values())])

func _demos() -> Array:
	return [
		{
			'name': '基础物件',
			'specs': [
				{'type': 'text_input', 'key': 'literal', 'label': '物件字面', 'placeholder_text': '输入一个字'},
				{'type': 'pos_input', 'key': 'pos', 'x': 3, 'y': 5},
				{'type': 'event', 'key': 'on_touch', 'title': 'on_touch · 触发事件', 'component': [
					{'type': 'mode_input', 'key': 'event_type', 'label': '类型', 'option': ['type', 'touch', 'check', 'start'], 'selected': 1},
					{'type': 'text_input', 'key': 'text', 'label': '内容', 'text': 'abc'},
					{'type': 'pos_input', 'key': 'pos', 'x': 1, 'y': 2},
					{'type': 'mode_input', 'key': 'layer', 'label': '图层', 'option': ['back', 'mid', 'front'], 'selected': 1},
					{'type': 'short_text', 'key': 'tag', 'label': 'tag', 'text': ''}
				]},
				{'type': 'convert_advanced_item'}
			]
		},
		{
			'name': '民用版物件',
			'specs': [
				{'type': 'item_name_input', 'key': 'name', 'label': '物件名称', 'text': '灯'},
				{'type': 'pos_input', 'key': 'pos', 'x': 0, 'y': 0},
				{'type': 'mode_input', 'key': 'kind', 'label': '玩法', 'option': ['可以推的物件', '可以删的物件', '灯'], 'selected': 2},
				{'type': 'bgm_input', 'key': 'bgm', 'label': 'BGM', 'placeholder_text': 'bgm id'},
				{'type': 'se_input', 'key': 'se', 'label': 'SE', 'placeholder_text': 'se id'},
				{'type': 'switch_group', 'key': 'flags', 'label': '开关', 'group': [true, false, false], 'labels': ['循环', '碰触', '隐藏']},
				{'type': 'button', 'text': '预览运行', 'call_func_name': 'preview_run'}
			]
		},
		{
			'name': '高级物件（物）',
			'specs': [
				{'type': 'label', 'text': '全功能积木拼搭 · 原版风', 'size': 13, 'offset': [0, 0]},
				{'type': 'item_name_input', 'key': 'name', 'label': '物件名称', 'text': '门'},
				{'type': 'text_input', 'key': 'literal', 'label': '物件字面', 'text': '门', 'min_height': 60},
				{'type': 'pos_input', 'key': 'pos', 'x': 4, 'y': 4},
				{'type': 'mode_input', 'key': 'trigger', 'label': '触发模式', 'option': ['玩家触碰', '玩家调查', '自动', '按钮'], 'selected': 0},
				{'type': 'event', 'key': 'on_touch', 'title': 'on_touch', 'component': [
					{'type': 'mode_input', 'key': 'event_type', 'option': ['type', 'touch', 'check', 'start']},
					{'type': 'text_input', 'key': 'text', 'label': '内容'},
					{'type': 'pos_input', 'key': 'pos', 'x': 0, 'y': 0},
					{'type': 'mode_input', 'key': 'layer', 'label': '图层', 'option': ['back', 'mid', 'front'], 'selected': 1},
					{'type': 'short_text', 'key': 'tag', 'label': 'tag'}
				]},
				{'type': 'item_input', 'key': 'item', 'label': '绑定物件'},
				{'type': 'switch_group', 'key': 'flags', 'label': '属性', 'group': [false, true, false, false], 'labels': ['可推', '可删', '有灯', '有音效']}
			]
		},
		{
			'name': '汇编物件（编）',
			'specs': [
				{'type': 'label', 'text': '汇编物件 · 多触发独立代码，直接对应内核 Item', 'size': 13, 'offset': [0, 0]},
				{'type': 'item_name_input', 'key': 'name', 'label': '物件名称'},
				{'type': 'text_input', 'key': 'commands', 'label': '指令', 'min_height': 280, 'placeholder_text': 'on_start:\n    ...'}
			]
		},
		{
			'name': '变量·开关·常量',
			'specs': [
				{'type': 'label', 'text': '本质都是 on_start: var 物件名称, 值', 'size': 13, 'offset': [0, 0]},
				{'type': 'item_name_input', 'key': 'name', 'label': '物件名称', 'text': '开关一'},
				{'type': 'mode_input', 'key': 'value_kind', 'label': '值类型', 'option': ['true', '1', '4'], 'selected': 0},
				{'type': 'short_text', 'key': 'value', 'label': '自定义值', 'text': 'true'},
				{'type': 'pos_input', 'key': 'pos', 'x': 2, 'y': 3}
			]
		},
		{
			'name': '组件清单',
			'specs': [
				{'type': 'label', 'text': 'label 组件 · offset [20, 0]', 'size': 15, 'offset': [20, 0]},
				{'type': 'short_text', 'key': 'short', 'label': 'short_text'},
				{'type': 'text_input', 'key': 'text', 'label': 'text_input', 'placeholder_text': '多行输入'},
				{'type': 'pos_input', 'key': 'pos', 'x': 0, 'y': 0},
				{'type': 'mode_input', 'key': 'mode', 'label': 'mode_input', 'option': ['甲', '乙', '丙'], 'selected': 1},
				{'type': 'switch_group', 'key': 'switch', 'label': 'switch_group', 'group': [true, false]},
				{'type': 'item_input', 'key': 'item', 'label': 'item_input'},
				{'type': 'bgm_input', 'key': 'bgm', 'label': 'bgm_input'},
				{'type': 'se_input', 'key': 'se', 'label': 'se_input'},
				{'type': 'item_name_input', 'key': 'name', 'label': 'item_name_input'},
				{'type': 'event', 'key': 'event', 'title': 'event · 内嵌 component 数组', 'component': [
					{'type': 'short_text', 'key': 'tag', 'label': 'tag'},
					{'type': 'pos_input', 'key': 'pos', 'x': 1, 'y': 1}
				]},
				{'type': 'button', 'text': 'button · call_func_name', 'call_func_name': 'demo_click'},
				{'type': 'convert_advanced_item'},
				{'type': 'unknown_type_demo'}
			]
		}
	]
