extends AnimatedSprite2D



func start(type) -> void:
	if type == 'open':
		play("open")
	elif type == 'close':
		play_backwards("open")
	elif type == 'lock':
		play("lock")
	elif type == 'unlock':
		play_backwards("lock")
	else:
		return
	await animation_finished
	queue_free()
