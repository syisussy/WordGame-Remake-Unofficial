extends Node2D


var sin_num: float = 0

func _process(delta: float) -> void:
	sin_num += 1.8 * delta
	queue_redraw()

@export
var text: String = '▽'

@export
var _float: bool = true

func _draw() -> void:
	draw_rect(Rect2(-30, -30, 60, 60), GameData.background_color)
	var pos = Vector2(-20, 17)
	if _float:
		pos.y += cos(sin_num) * 8
	draw_char(GameData.fonts, pos, text, 55)
