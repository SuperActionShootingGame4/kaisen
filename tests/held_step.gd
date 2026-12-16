# Run with godot3 --path . -s tests/held_step.gd
# A short press of a step key walks one tile; only a key held down keeps walking.
extends SceneTree

const Dungeon = preload("res://scripts/dungeon.gd")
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


func run():
	ui = load("res://main.tscn").instance()
	root.add_child(ui)
	yield(wait(0.2), "completed")
	ui.player_count = 1
	for button in ui.actions:
		if button.intent == "solo_start":
			ui.pointer = button.bounds.position + button.bounds.size / 2
			ui._press()
	# A fixed corridor keeps the long press independent of random walls and traps.
	var game = ui.session.match_game
	var player = game.players[0]
	var zone = game._zone(player)
	zone.enemies.clear()
	zone.traps.clear()
	zone.loot.clear()
	player.pos = Vector2(10, 10)
	for i in range(10):
		zone.cells[player.pos + Vector2.RIGHT * i] = true
	ui.session._publish_state(OS.get_ticks_msec())
	# Let the first turn's minimum time pass, so that the first step ends the turn at once.
	yield(wait(1.0), "completed")
	var start = ui.state.pos
	var scancode = KEY_L
	key(scancode, true)
	yield(wait(0.1), "completed")
	key(scancode, false)
	yield(wait(1.5), "completed")
	var walked = Dungeon.distance(start, ui.state.pos)
	print("short press walked ", walked)
	assert(walked == 1)
	start = ui.state.pos
	key(scancode, true)
	yield(wait(1.5), "completed")
	key(scancode, false)
	yield(wait(1.0), "completed")
	walked = Dungeon.distance(start, ui.state.pos)
	print("held press walked ", walked)
	assert(walked >= 2)
	print("Held step OK")
	quit()
