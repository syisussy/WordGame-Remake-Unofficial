class_name CompSceneManager
extends CompBase
## 地图控制台的场景管理器：进入、改名、删除、添加场景文件。

func _build() -> void:
	var levels: Array = spec.get('levels', [])
	var current := str(spec.get('current', ''))
	var entry := str(spec.get('entry', ''))
	var title := field_label('场景管理器')
	title.tooltip_text = '每个场景 = 地图组 下的一个 .json 文件'
	add_child(title)
	for id in levels:
		var sid := str(id)
		var line := row()
		var badge := CompBase.mk_label('●' if sid == current else ('入' if sid == entry else '·'), CompBase.ui_font(), 11, CompBase.C_YELLOW if sid == current else CompBase.C_GRAY)
		badge.custom_minimum_size = Vector2(16, 0)
		badge.tooltip_text = '当前场景' if sid == current else ('入口场景' if sid == entry else '')
		line.add_child(badge)
		var name_label := CompBase.mk_label(sid, CompBase.zpix_font(), 15, CompBase.C_TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		line.add_child(name_label)
		line.add_child(_action_button('进入', sid == current, 'scene_enter:' + sid))
		line.add_child(_action_button('改名', false, 'scene_rename:' + sid))
		line.add_child(_action_button('删除', false, 'scene_delete:' + sid))
	var add_line := row()
	add_line.add_child(_action_button('＋ 添加场景文件', false, 'scene_add'))
	var note := CompBase.mk_label('场景文件名即场景 id；入口场景在游戏启动时优先进入。', CompBase.ui_font(), 10, EditorTheme.C_FAINT)
	add_child(note)

func _action_button(text: String, disabled: bool, action: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = disabled
	b.custom_minimum_size = Vector2(42, 26)
	EditorTheme.style_button(b, 'ghost')
	b.add_theme_font_size_override('font_size', 10)
	b.pressed.connect(func():
		action_triggered.emit(action, self)
	)
	return b

func value() -> Variant:
	return null
