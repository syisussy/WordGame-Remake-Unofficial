extends AnimationPlayer


var done: bool = false

enum mode {
	super_sentence = 0,
	transition
}

var color: Color = GameData.background_color:
	set(val):
		color = val
		$ColorRect.color = val

var m = [
	"super_sentence",
	"transition"
]

func start(mod: mode):
	if mod == mode.super_sentence:
		color = Color.ALICE_BLUE
	play(m[mod])
