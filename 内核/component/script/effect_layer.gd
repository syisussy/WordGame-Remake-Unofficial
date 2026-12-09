extends TextureRect

@onready var view: SubViewport = $"../SubViewport"
var tex_rect: TextureRect

func _ready() -> void:
	_setup_viewport()

	texture = view.get_texture()
	size = Vector2(view.size)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _setup_viewport() -> void:
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.disable_3d = true
