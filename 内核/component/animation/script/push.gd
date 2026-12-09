extends AnimatedSprite2D


func _ready() -> void:
	z_index = 4002
	await animation_finished
	queue_free()
