# Run with godot3 --path . -s tests/held_step.gd
# A short press of a step key walks one tile; only a key held down keeps walking.
extends SceneTree

const Dungeon = preload("res://scripts/dungeon.gd")
const KEYS = {KEY_K: Vector2.UP, KEY_J: Vector2.DOWN, KEY_H: Vector2.LEFT, KEY_L: Vector2.RIGHT}

var ui


func _init():
	call_deferred("run")


func wait(seconds):
	yield(create_timer(seconds), "timeout")


func key(scancode, pressed):
	var event = InputEventKey.new()
	event.scancode = scancode
	event.pressed = pressed
	Input.parse_input_event(event)


# A key whose direction stays open for `length` tiles.
func open_key(length = 1):
	for scancode in KEYS:
		var free = true
		for i in range(length):
			var from = ui.state.pos + KEYS[scancode] * i
			var dest = from + KEYS[scancode]
			free = free and Dungeon.can_step(ui.state.cells, from, dest)
			for actor in ui.state.actors:
				free = free and actor.pos != dest
		if free:
			return scancode
	return 0


func run():
	ui = load("res://main.tscn").instance()
	root.add_child(ui)
	yield(wait(0.2), "completed")
	for button in ui.actions:
		if button.intent == "solo_start":
			ui.pointer = button.bounds.position + button.bounds.size / 2
			ui._press()
	# Let the first turn's minimum time pass, so that the first step ends the turn at once.
	yield(wait(1.0), "completed")
	var start = ui.state.pos
	var scancode = open_key()
	assert(scancode != 0)
	key(scancode, true)
	yield(wait(0.1), "completed")
	key(scancode, false)
	yield(wait(1.5), "completed")
	var walked = Dungeon.distance(start, ui.state.pos)
	print("short press walked ", walked)
	assert(walked == 1)
	start = ui.state.pos
	scancode = open_key(3)
	assert(scancode != 0)
	key(scancode, true)
	yield(wait(1.5), "completed")
	key(scancode, false)
	yield(wait(1.0), "completed")
	walked = Dungeon.distance(start, ui.state.pos)
	print("held press walked ", walked)
	assert(walked >= 2)
	print("Held step OK")
	quit()
