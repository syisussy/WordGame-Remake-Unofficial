extends AnimatedSprite2D


func start(type) -> void:
	if type == 'wine_move':
		play("wine")
	elif type == 'wine_drink':
		play("wine_drink")
	elif type == 'pouring_wine':
		play_backwards("wine_drink")
	else:
		return
	await animation_finished
	queue_free()
