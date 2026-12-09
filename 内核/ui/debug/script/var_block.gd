extends PanelContainer

signal set_val(this)

signal expand(this)

var vars: Dictionary = {}

var var_name: String = '':
	set(val):
		var_name = val
		$ScrollContainer/name.text = val

var val = null:
	set(new):
		val = new
		$ScrollContainer/val.text = str(new)

var is_gvar: bool = false:
	set(val):
		is_gvar = val
		$Label.visible = val

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func highlight():
	$highlight.modulate.a = 1.0
	var _tween = create_tween()
	_tween.tween_property($highlight, 'modulate:a', 0.0, 0.3)




func _on_set_pressed() -> void:
	emit_signal("set_val", self)


func _on_expand_pressed() -> void:
	emit_signal("expand", self)
