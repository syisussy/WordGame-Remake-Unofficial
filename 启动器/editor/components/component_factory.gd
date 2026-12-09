class_name ComponentFactory
extends RefCounted
## 规格字典 → 组件节点。页面 = 一张规格数组，工厂按 type 分派。
## 新增组件 = 加一个 CompXxx 类 + match 里加一行。

static func build(s: Dictionary) -> CompBase:
	var t := str(s.get('type', ''))
	match t:
		'text_input':
			return _mk(CompTextInput, s)
		'text_appearance':
			return _mk(CompTextAppearance, s)
		'behavior_blocks':
			return _mk(load('res://editor/components/comp_behavior_blocks.gd'), s)
		'slider':
			return _mk(CompSlider, s)
		'short_text', 'item_name_input':
			return _mk(CompShortText, s)
		'pos_input':
			return _mk(CompPosInput, s)
		'map_size':
			return _mk(load('res://editor/components/comp_map_size.gd'), s)
		'arrange_table':
			return _mk(load('res://editor/components/comp_arrange_table.gd'), s)
		'event':
			return _mk(CompEvent, s)
		'item_input':
			return _mk(CompItemInput, s)
		'convert_advanced_item':
			return _mk(CompConvertAdvancedItem, s)
		'bgm_input', 'se_input':
			return _mk(CompIdInput, s)
		'label':
			return _mk(CompLabel, s)
		'mode_input':
			return _mk(CompModeInput, s)
		'button':
			return _mk(CompButton, s)
		'switch_group':
			return _mk(CompSwitchGroup, s)
		'icon_grid':
			return _mk(load('res://editor/components/comp_icon_grid.gd'), s)
		'scene_manager':
			return _mk(load('res://editor/components/comp_scene_manager.gd'), s)
		'code_editor':
			return _mk(load('res://editor/components/comp_code_editor.gd'), s)
		_:
			push_warning('ComponentFactory: 未知组件类型 ' + t)
			var fallback := CompLabel.new()
			fallback.setup({'type': 'label', 'text': '[未知组件: ' + t + ']', 'size': 13, 'offset': [0, 0]})
			return fallback

static func _mk(cls: Variant, s: Dictionary) -> CompBase:
	var c: CompBase = cls.new()
	c.setup(s)
	return c
