extends PanelContainer

signal copy(this)

signal expand(this)

var pro: Dictionary = {}

var rip: int = -1

var path: String = '':
	set(val):
		path = val
		$path.text = val

var op: String = '':
	set(val):
		op = val
		$op.text = val

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _physics_process(_delta: float) -> void:
	$highlight.visible = pro['pc'] == rip



func _on_copy_pressed() -> void:
	emit_signal("copy", self)


func _on_expand_pressed() -> void:
	emit_signal("expand", self)


func _on_copy_mouse_exited() -> void:
	$op.text = op
