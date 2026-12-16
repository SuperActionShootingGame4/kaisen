extends SceneTree

const Handler = preload("res://scripts/input_handler.gd")
const Action = Handler.Action


func _init():
	var playing = {"finished": false, "hp": 1}
	var key = InputEventKey.new()
	key.scancode = KEY_L
	key.pressed = true
	assert(Handler.action(key, false, playing, false) == Action.STEP)
	assert(Handler.action(key, true, playing, false) == Action.NONE)
	assert(Handler.action(key, false, playing, true) == Action.NONE)
	key.echo = true
	assert(Handler.action(key, false, playing, false) == Action.NONE)
	key.pressed = false
	assert(Handler.action(key, true, playing, false) == Action.RELEASE_KEY)
	key.pressed = true
	key.echo = false
	key.scancode = KEY_ESCAPE
	assert(Handler.action(key, true, playing, true) == Action.CLOSE_CHAT)
	assert(Handler.action(key, false, playing, true) == Action.EQUIPMENT)
	key.scancode = KEY_F2
	assert(Handler.action(key, true, {}, false) == Action.MONOCHROME)
	key.scancode = KEY_C
	playing.hp = 0
	assert(Handler.action(key, false, playing, false) == Action.OPEN_CHAT)
	playing.finished = true
	assert(Handler.action(key, false, playing, false) == Action.NONE)
	var mouse = InputEventMouseButton.new()
	mouse.button_index = BUTTON_LEFT
	mouse.pressed = true
	assert(Handler.action(mouse, false, {}, false) == Action.PRESS)
	mouse.pressed = false
	assert(Handler.action(mouse, false, {}, false) == Action.RELEASE)
	assert(not Handler.is_tap(0, 100))
	assert(Handler.is_tap(1, 350))
	assert(not Handler.is_tap(1, 351))
	print("Input OK")
	quit()
