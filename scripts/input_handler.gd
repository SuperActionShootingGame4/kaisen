extends Reference

# The roguelike keys: hjkl for the straight steps, yubn for the diagonal ones; the keypad as well.
const STEP_KEYS = {KEY_K: Vector2.UP, KEY_J: Vector2.DOWN, KEY_H: Vector2.LEFT, KEY_L: Vector2.RIGHT,
	KEY_Y: Vector2(-1, -1), KEY_U: Vector2(1, -1), KEY_B: Vector2(-1, 1), KEY_N: Vector2(1, 1),
	KEY_KP_8: Vector2.UP, KEY_KP_2: Vector2.DOWN, KEY_KP_4: Vector2.LEFT, KEY_KP_6: Vector2.RIGHT,
	KEY_KP_7: Vector2(-1, -1), KEY_KP_9: Vector2(1, -1), KEY_KP_1: Vector2(-1, 1), KEY_KP_3: Vector2(1, 1)}
const LONG_PRESS_MS = 350
const NOWHERE = Vector2(-9999, -9999)


static func handle(ui, event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed and not ui.held_by_pointer and ui.held_step != Vector2.ZERO \
			and event.scancode == ui.held_key:
		ui.held_step = Vector2.ZERO
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_F2:
		ui.get_tree().set_input_as_handled()
		ui._toggle_monochrome()
		return
	if ui.chat_panel.visible:
		if event is InputEventKey and event.pressed and event.scancode == KEY_ESCAPE:
			ui._close_chat()
			ui.get_tree().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_C:
		if not ui.state.empty() and not ui.state.finished:
			ui.get_tree().set_input_as_handled()
			ui._open_chat()
		return
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		_pointer_button(ui, event.pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(ui, event.scancode)


static func _pointer_button(ui, pressed: bool) -> void:
	ui.pointer = ui.get_local_mouse_position()
	if pressed:
		press(ui)
	elif ui.held_by_pointer or ui.touch:
		if ui.held_by_pointer:
			ui.held_step = Vector2.ZERO
			ui.held_by_pointer = false
		# A short touch acts when the finger leaves; a longer one only showed information.
		if ui.pressed_at > 0 and OS.get_ticks_msec() - ui.pressed_at < LONG_PRESS_MS:
			ui._tap_board()
		ui.pressed_at = 0
		if ui.touch:
			ui.pointer = NOWHERE


static func _key(ui, scancode: int) -> void:
	if ui.state.empty() or ui.state.finished or ui.state.hp <= 0:
		return
	if scancode == KEY_E or (scancode == KEY_ESCAPE and ui.equip_open):
		ui._toggle_equipment()
	elif scancode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
		ui._command(OS.get_scancode_string(scancode).to_upper())
	elif not ui.equip_open and STEP_KEYS.has(scancode):
		ui.held_by_pointer = false
		ui.held_step = STEP_KEYS[scancode]
		ui._start_hold()
		ui.held_key = scancode
		ui._step(ui.held_step)
	elif not ui.equip_open and scancode == KEY_Z:
		ui._attack_forward()
	elif not ui.equip_open and scancode == KEY_X:
		ui._use_skill()


static func press(ui) -> void:
	ui.pressed_at = 0
	ui.target_info = []
	for button in ui.actions:
		if button.bounds.has_point(ui.pointer):
			ui._on_button(button.intent)
			ui.get_tree().set_input_as_handled()
			return
	if not ui.state.empty() and not ui.state.finished and ui.state.hp > 0:
		if not ui.candidates.empty() and ui._candidate_bounds().has_point(ui.pointer):
			return
		ui.candidates.clear()
		if ui.touch:
			ui.pressed_at = OS.get_ticks_msec()
		else:
			ui._tap_board()
