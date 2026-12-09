extends Node2D



func _ready() -> void:
	var ap := $AnimationPlayer
	ap.play(&"light_up")
	await ap.animation_finished
	queue_free()
