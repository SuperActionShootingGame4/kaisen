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
	# The sliders reach both ends and every step between, and set their value on release.
	for slider in [["depth", "local_depth", 8, 255, 1], ["cpu_level", "cpu_level", 1, 16, 1], ["turn_seconds", "turn_seconds", 5, 255, 5]]:
		var before = ui.get(slider[1])
		for right in [true, false]:
			click("slide_" + slider[0])
			var bounds = ui.menu.sliding.bounds
			ui.pointer = Vector2(bounds.end.x + 500 if right else bounds.position.x - 500, 0)
			ui._move_slide()
			assert(ui.get(slider[1]) == before)
			ui._end_slide()
			before = slider[3] if right else slider[2]
			assert(ui.get(slider[1]) == before and ui.menu.sliding.empty())
			yield(check_screen(),"completed")
		var found = {}
		for x in range(258):
			found[ui.menu.slider_value(slider[0], Rect2(0, 0, 258, 40), x)] = true
		for value in found:
			assert(value % slider[4] == 0 and value >= slider[2] and value <= slider[3])
		assert(slider[0] == "depth" or found.size() == (slider[3] - slider[2]) / slider[4] + 1)
	assert(ui.depth_field.text == "8")
	click("solo_start")
	yield(check_screen(),"completed")
	assert(ui.view == Vector2(15,15))
	assert(ui.board_view.rect_size == size)
	assert(ui.tilemap.cell_size == Vector2(48, 48) and ui.map_zoom == 1.0)
	assert(ui.board.x >= 220)
	# The minimap paints exactly the explored tiles, and leaves the rest of the floor blank.
	assert(Rect2(ui.board, size).encloses(ui.map_renderer.minimap_bounds()))
	assert(ui.map_renderer.minimap_bounds().position.x > ui.board.x + 498)
	# The floor, the time and the turn are under it, and clear of the equipment screen.
	assert(ui._turn_bounds().position.y >= Layout.equipment_origin(ui.screen, ui.safe).y + 574)
	assert(Rect2(ui.board, size).encloses(ui._turn_bounds()))
	var minimap = ui.map_renderer.minimap.get_data()
	assert(minimap.get_size() == Vector2(56, 32))
	minimap.lock()
	for y in range(32):
		for x in range(56):
			assert((minimap.get_pixel(x, y).a > 0) == ui.state.cells.has(Vector2(x, y)))
	minimap.unlock()
	# The D-pad shows the player in the same pose and facing as the map.
	var own = ui._own_actor()
	var views = ui.art.player_sprites[ui.state.characters[ui.state.slot]]
	for facing in [Vector2.LEFT, Vector2(1, -1), ui.player_facing]:
		ui.map_renderer.player_facing = facing
		assert(ui.map_renderer.portrait(own, 0.0).texture in views[facing])
	# Pointing at a stat or at the gear in use explains it; on a touch screen a tap keeps it open.
	var panel = Layout.status_bounds(ui.board, ui.safe, size)
	var chart = panel.position + Vector2(panel.size.x / 2, 186)
	var places = {"": chart + Vector2(0, 300), "weapon": panel.position + Vector2(40, 303), "armor": panel.position + Vector2(40, 328)}
	for i in range(8):
		places[ui.hud.STAT_CHART[i][0]] = chart + Vector2(0, -60).rotated(TAU * i / 8)
	for key in places:
		assert(ui.hud._stat_at(chart, places[key]) == ("" if key in ["", "weapon", "armor"] else key))
		if ui.touch:
			ui.hud.touched = places[key]
			yield(check_screen(),"completed")
			assert(ui.hud.explained == key)
		if key != "":
			for part in ui.hud.explanation(key):
				assert(not part.empty())
	ui.hud.touched = Vector2(-9999, -9999)
	# Every enemy, item and trap has a title, a text and a color for the message area, and fits in it.
	var shown = ui.state.duplicate()
	shown.traps = []
	shown.loot = []
	for kind in ui.Catalog.Book.DATA:
		shown.actors = [{"npc": true, "id": 200, "pos": Vector2(3, 3), "kind": kind, "gate": true, "hp": 999, "max_hp": 999,
			"power": 99, "def": 99, "agi": 99, "xp": 9999}]
		var about = ui.hud.hover_info(shown, Vector2(3, 3))
		var font = ui.art.font(13)
		var lines = 0
		for row in about[1].split("\n"):
			lines += 1
			var width = 0.0
			for letter in row:
				var step = font.get_string_size(letter).x
				if width + step > 200:
					lines += 1
					width = 0.0
				width += step
		assert(about.size() == 3 and lines <= 5 and ui.art.font(12).get_string_size(about[0]).x <= 200)
	shown.actors = []
	shown.loot = [{"id": 1, "pos": Vector2(3, 3), "kind": "gear", "gear": "knife", "amount": 1}]
	shown.traps = [{"pos": Vector2(4, 3), "kind": "mine"}]
	assert(ui.hud.hover_info(shown, Vector2(3, 3)).size() == 3 and ui.hud.hover_info(shown, Vector2(4, 3)).size() == 3)
	assert(ui.hud.hover_info(shown, Vector2(5, 3)).empty())
	# The player stays at the center of the board, even in the corners of the floor.
	var home = ui.state.pos
	for corner in [Vector2.ZERO, Vector2(55, 31), home]:
		ui.state.pos = corner
		ui._scroll_board()
		assert(ui._tile_origin(corner) + Vector2(24, 24) == ui.board + size / 2)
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
