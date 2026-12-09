extends ColorRect



func _ready() -> void:
	var ap: AnimationPlayer = $AnimationPlayer
	ap.play(&"boom")
	await ap.animation_finished
	queue_free()
