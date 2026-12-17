# Run with godot3 --path . -s tests/shared_ui.gd, then repeat with --touch.
extends SceneTree

const Layout = preload("res://scripts/ui_layout.gd")
var ui

func _init():
	call_deferred("run")


func check_screen():
	for i in range(4):
		yield(self,"idle_frame")
	yield(VisualServer,"frame_post_draw")
	var screen = Rect2(Vector2.ZERO,ui.screen).grow(1)
	assert(not ui.actions.empty())
	for button in ui.actions:
		var bounds = button.bounds
		bounds.position += ui.rect_position
		assert(screen.encloses(bounds))


func click(intent):
	for button in ui.actions:
		if button.intent == intent:
			ui.pointer = button.bounds.position + button.bounds.size / 2
			ui._press()
			return
	assert(false)


func run():
	assert(Layout.MENU_LEFT.merge(Layout.MENU_RIGHT) == Rect2(48, 238, 1104, 536))
	assert(Layout.equipment_origin(Vector2(1200, 676), Vector2(10, 20)) == Vector2(424, 51))
	var size = Vector2(720, 720)
	assert(Layout.board_origin(Layout.GAME_SIZE, Vector2.ZERO, size) == Vector2(222, 0))
	for screen in [Layout.GAME_SIZE, Vector2(1280, 720), Vector2(1440, 800)]:
		var origin = Layout.board_origin(screen, Vector2.ZERO, size)
		var left = Layout.status_bounds(origin, Vector2.ZERO, size)
		var right = Layout.controls_bounds(screen, origin, Vector2.ZERO, size)
		assert(left.size == right.size and left.end.x + 12 == origin.x)
		assert(right.position.x == origin.x + size.x + 12)
	assert(Layout.margins(Rect2(40, 0, 1940, 1080), 2000, 0.5) == Vector2(20, 10))
	ui = load("res://main.tscn").instance()
	root.add_child(ui)
	yield(check_screen(),"completed")
	click("characters")
	yield(check_screen(),"completed")
	assert(ui.choosing_character)
	click("characters")
	yield(check_screen(),"completed")
	click("online_tab")
	yield(check_screen(),"completed")
	assert(ui.address_field.visible)
	click("solo_tab")
	yield(check_screen(),"completed")
	click("solo_start")
	yield(check_screen(),"completed")
	assert(ui.view == Vector2(15,15))
	assert(ui.board_view.rect_size == size)
	assert(ui.tilemap.cell_size == Vector2(48, 48) and ui.map_zoom == 1.0)
	assert(ui.board.x >= 220)
	click("step_0")
	assert(ui.held_by_pointer and ui.held_step != Vector2.ZERO)
	var release = InputEventMouseButton.new()
	release.button_index = BUTTON_LEFT
	ui._input(release)
	assert(ui.held_step == Vector2.ZERO)
	yield(check_screen(),"completed")
	click("equipment")
	assert(ui.equip_open)
	yield(check_screen(),"completed")
	# The close button moves with the equipment panel, including its hit area.
	ui.pointer = Layout.equipment_origin(ui.screen, ui.safe) + Vector2(685, 26)
	ui._press()
	assert(not ui.equip_open)
	yield(check_screen(),"completed")
	click("equipment")
	assert(ui.equip_open)
	yield(check_screen(),"completed")
	var key = InputEventKey.new()
	key.scancode = KEY_E
	key.pressed = true
	ui._input(key)
	assert(not ui.equip_open)
	key.scancode = KEY_RIGHT
	ui._input(key)
	assert(ui.held_step == Vector2.ZERO)
	key.scancode = KEY_L
	ui._input(key)
	assert(ui.held_step == Vector2.RIGHT)
	ui._input(release)
	assert(ui.held_step == Vector2.RIGHT)
	key.pressed = false
	ui._input(key)
	assert(ui.held_step == Vector2.ZERO)
	key.scancode = KEY_N
	key.pressed = true
	ui._input(key)
	assert(ui.held_step == Vector2(1, 1))
	key.pressed = false
	ui._input(key)
	assert(ui.held_step == Vector2.ZERO)
	ui.state.finished = true
	ui.state.winner = 0
	ui._sync_board()
	yield(check_screen(),"completed")
	print("Shared layout and controls OK, touch=",ui.touch)
	quit()
